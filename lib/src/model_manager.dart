import 'dart:convert' show json, utf8;
import 'dart:io';
import 'dart:typed_data' show Uint8List;

import 'package:crypto/crypto.dart' show sha1, sha256;
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart' show AssetManifest, rootBundle;
import 'package:path_provider/path_provider.dart';

import 'phonon_engine.dart' show PhononException;
import 'phonon_model.dart';
import 'phonon_voice.dart';
import 'phonon_voice_catalog.g.dart'
    show phononVoiceCatalog, phononVoicesRepoId, phononVoicesRevision;

/// Reports download progress: files done, files total, the file being
/// fetched and its progress (0.0 to 1.0).
typedef DownloadProgressCallback = void Function(
    int completed, int total, String file, double progress);

/// A downloaded file did not match the hash pinned for it.
class PhononCorruptDownloadException implements Exception {
  PhononCorruptDownloadException(this.file, this.expected, this.actual);

  final String file;
  final String expected;
  final String actual;

  @override
  String toString() => 'PhononCorruptDownloadException: $file has SHA-256 '
      '$actual, expected $expected';
}

/// Finds, downloads and verifies model folders.
///
/// ```text
/// <application support>/phonon_flutter/
///   phonon-31m-en_<revision>/       checkpoint folder (Android, Linux)
///   coreml/<built>/                 Core ML bundle (iOS, macOS)
/// ```
///
/// Every downloaded file is checked against the SHA-256 in the catalog; a
/// mismatch deletes the file and throws.
///
/// Example:
/// ```dart
/// final dir = await PhononModelManager.instance.checkpointDir(
///   PhononModel.multilingual40m,
///   token: hfToken,
///   onProgress: (done, total, file, p) => print('$file ${(p * 100).round()}%'),
/// );
/// await tts.initialize(modelDir: dir, language: PhononLanguage.french);
/// ```
class PhononModelManager {
  PhononModelManager();

  /// The shared instance.
  static final PhononModelManager instance = PhononModelManager();

  /// Hugging Face base URL files are downloaded from.
  static const String huggingFaceBaseUrl = 'https://huggingface.co';

  /// Hugging Face access token, needed for gated models. Set it here, or pass
  /// it to each call. Do not ship your own token in an app: have users sign in,
  /// or host the files yourself.
  String? accessToken;

  /// Base URL files are downloaded from, for apps that mirror them. A mirror
  /// must serve byte-identical files; they are verified all the same.
  String baseUrl = huggingFaceBaseUrl;

  /// Name of the cache folder inside the application support directory.
  static const String cacheRootDirName = 'phonon_flutter';

  /// Flutter asset folder checked for bundled checkpoints by default.
  static const String defaultCheckpointAssetDir = 'assets/phonon';

  /// Flutter asset folder checked for a bundled Core ML bundle by default.
  static const String defaultCoreMLAssetDir = 'assets/phonon_coreml';

  /// Marker file holding the `built` stamp of an installed Core ML bundle.
  static const String coreMLMarker = '.built';

  static const Duration _connectTimeout = Duration(seconds: 15);
  static const Duration _receiveTimeout = Duration(minutes: 10);

  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: _connectTimeout,
      receiveTimeout: _receiveTimeout,
      followRedirects: false,
      responseType: ResponseType.stream,
      validateStatus: (status) => status != null && status < 400,
    ),
  );

  final Map<String, Future<Object?>> _inflight = {};

  /// The cache root, created if needed.
  Future<Directory> get cacheRoot async {
    final support = await getApplicationSupportDirectory();
    final root = Directory('${support.path}/$cacheRootDirName');
    await root.create(recursive: true);
    return root;
  }

  /// Folder of [model]'s checkpoint, whether or not it is complete.
  Future<Directory> checkpointDir(PhononModel model) async =>
      Directory('${(await cacheRoot).path}/${model.id}_${model.revision}');

  /// Whether every file of [model]'s checkpoint is in the cache, at the
  /// right size.
  Future<bool> isDownloaded(PhononModel model) async {
    final dir = await checkpointDir(model);
    for (final file in model.files) {
      final f = File('${dir.path}/${file.path}');
      if (!await f.exists() || await f.length() != file.bytes) return false;
    }
    return true;
  }

  /// Returns [model]'s checkpoint folder, downloading what is missing.
  ///
  /// [token] overrides [accessToken] for gated models.
  Future<Directory> ensureCheckpoint(
    PhononModel model, {
    String? token,
    DownloadProgressCallback? onProgress,
  }) =>
      runOnce(
        'checkpoint:${model.id}',
        () async {
          if (await isDownloaded(model)) return checkpointDir(model);
          final dir = await checkpointDir(model);
          await dir.create(recursive: true);
          final total = model.files.length;
          for (var i = 0; i < total; i++) {
            final file = model.files[i];
            await _downloadFile(
              model.repoId,
              model.revision,
              file,
              File('${dir.path}/${file.path}'),
              token ?? accessToken,
              (progress) => onProgress?.call(i, total, file.path, progress),
            );
          }
          return dir;
        },
      );

  /// Copies a checkpoint bundled in the app's assets to the cache, when the
  /// asset folder [assetDir] holds every file of [model]. Returns `null` when
  /// it does not.
  Future<Directory?> installBundledCheckpoint(
    PhononModel model, {
    String assetDir = defaultCheckpointAssetDir,
  }) async {
    final keys = await _assetKeys();
    final prefix = _assetPrefixes(assetDir);
    if (model.files.every((f) => keys.contains('$prefix${f.path}'))) {
      final dir = await checkpointDir(model);
      await dir.create(recursive: true);
      for (final file in model.files) {
        final data = await rootBundle.load('$prefix${file.path}');
        await File('${dir.path}/${file.path}').writeAsBytes(
          data.buffer.asUint8List(),
          flush: true,
        );
      }
      return dir;
    }
    return null;
  }

  /// Returns the folder to load on Android and Linux: a bundled checkpoint
  /// when there is one, else the cache, downloading if needed.
  Future<String> checkpointPath(
    PhononModel model, {
    String? token,
    String assetDir = defaultCheckpointAssetDir,
    DownloadProgressCallback? onProgress,
  }) async {
    final bundled = await installBundledCheckpoint(model, assetDir: assetDir);
    if (bundled != null) return bundled.path;
    return (await ensureCheckpoint(
      model,
      token: token,
      onProgress: onProgress,
    ))
        .path;
  }

  /// Copies the Core ML bundle in asset folder [assetDir] to the cache and
  /// returns its path. Core ML compiles the models beside them at first
  /// load, so the bundle has to be in a writable folder.
  ///
  /// The asset folder must contain the exported bundle as is: `bundle.json`
  /// and every file it lists, at the same relative paths.
  Future<String> installCoreMLBundle({
    String assetDir = defaultCoreMLAssetDir,
  }) =>
      runOnce('coreml:$assetDir', () async {
        final prefix = _assetPrefixes(assetDir);
        final raw = await rootBundle.loadString('${prefix}bundle.json');
        final manifest = json.decode(raw) as Map;
        // `built` changes on every export, so an installed copy can tell it is old.
        final built = manifest['built'] ?? 'bundle';
        final dir = Directory('${(await cacheRoot).path}/coreml/$built');
        // bundle.json does not list itself: write it too.
        final entries = [
          for (final file in manifest['files'] as List)
            _BundleFile(file['path'] as String, (file['size'] as num).toInt()),
          _BundleFile('bundle.json', utf8.encode(raw).length),
        ];
        final marker = File('${dir.path}/$coreMLMarker');
        if (await marker.exists() &&
            await marker.readAsString() == 'ok' &&
            await _bundleIsIntact(dir, entries)) {
          return dir.path;
        }
        await dir.create(recursive: true);
        for (final entry in entries) {
          final bytes = entry.path == 'bundle.json'
              ? utf8.encode(raw)
              : (await rootBundle.load('$prefix${entry.path}'))
                  .buffer
                  .asUint8List();
          final target = File('${dir.path}/${entry.path}');
          await target.parent.create(recursive: true);
          await target.writeAsBytes(bytes, flush: true);
        }
        if (!await _bundleIsIntact(dir, entries)) {
          throw PhononException(
            'The Core ML bundle in assets "$assetDir" does not match its bundle.json',
          );
        }
        await marker.writeAsString('ok');
        return dir.path;
      });

  static Future<bool> _bundleIsIntact(
    Directory dir,
    List<_BundleFile> entries,
  ) async {
    for (final entry in entries) {
      final file = File('${dir.path}/${entry.path}');
      if (!await file.exists() || await file.length() != entry.bytes) {
        return false;
      }
    }
    return entries.isNotEmpty;
  }

  /// Returns the folder to load on iOS and macOS: the bundled Core ML
  /// bundle, installed into the cache.
  Future<String> coreMLPath({
    String assetDir = defaultCoreMLAssetDir,
  }) =>
      installCoreMLBundle(assetDir: assetDir);

  /// Returns the folder to load on this platform for [model]: the Core ML
  /// bundle on iOS and macOS, else its checkpoint.
  Future<String> resolveDir(
    PhononModel model, {
    String? token,
    String checkpointAssetDir = defaultCheckpointAssetDir,
    String coreMLAssetDir = defaultCoreMLAssetDir,
    DownloadProgressCallback? onProgress,
  }) {
    if (Platform.isIOS || Platform.isMacOS) {
      return coreMLPath(assetDir: coreMLAssetDir);
    }
    return checkpointPath(
      model,
      token: token,
      assetDir: checkpointAssetDir,
      onProgress: onProgress,
    );
  }

  /// Folder the runtime reads the voices of [model]'s checkpoint from.
  Future<Directory> voicesDir(PhononModel model) async =>
      Directory('${(await checkpointDir(model)).path}/voices');

  /// The catalog voices already installed for [model].
  Future<List<PhononVoice>> installedVoices(PhononModel model) async {
    final dir = await voicesDir(model);
    if (!await dir.exists()) return const [];
    return [
      for (final voice in phononVoiceCatalog)
        if (await File('${dir.path}/${voice.name}.safetensors').exists()) voice,
    ];
  }

  /// Downloads [voice] from the catalog into [model]'s checkpoint, where the
  /// runtime lists it by [PhononVoice.name] the next time the model loads.
  /// Returns `false` if it was already there.
  ///
  /// The catalog is open, so no token is needed. Android and Linux only: on
  /// iOS and macOS the voices are part of the exported Core ML bundle (see
  /// `scripts/export_coreml.sh`).
  Future<bool> installVoice(
    PhononVoice voice,
    PhononModel model, {
    void Function(double progress)? onProgress,
  }) async {
    final dir = await voicesDir(model);
    await dir.create(recursive: true);
    return _downloadFile(
      phononVoicesRepoId,
      phononVoicesRevision,
      PhononModelFile(voice.path, voice.bytes, voice.sha256),
      File('${dir.path}/${voice.name}.safetensors'),
      null,
      onProgress ?? (_) {},
    );
  }

  /// Deletes an installed catalog voice. Returns the bytes freed.
  Future<int> deleteVoice(PhononVoice voice, PhononModel model) async {
    final file =
        File('${(await voicesDir(model)).path}/${voice.name}.safetensors');
    if (!await file.exists()) return 0;
    final bytes = await file.length();
    await file.delete();
    return bytes;
  }

  /// Deletes the cached checkpoint of [model]. Returns the bytes freed.
  Future<int> deleteCheckpoint(PhononModel model) async {
    final dir = await checkpointDir(model);
    final bytes = await _sizeOf(dir);
    if (await dir.exists()) await dir.delete(recursive: true);
    return bytes;
  }

  /// Deletes the installed Core ML bundles. Returns the bytes freed.
  Future<int> deleteCoreMLBundles() async {
    final dir = Directory('${(await cacheRoot).path}/coreml');
    final bytes = await _sizeOf(dir);
    if (await dir.exists()) await dir.delete(recursive: true);
    return bytes;
  }

  /// Bytes the cache uses.
  Future<int> cachedBytes() async => _sizeOf(await cacheRoot);

  /// Runs [task] under [key]; callers that arrive while it runs share its
  /// result.
  @visibleForTesting
  Future<T> runOnce<T>(String key, Future<T> Function() task) async =>
      await (_inflight[key] ??= task().whenComplete(() {
        // A block on purpose: whenComplete awaits a Future its callback
        // returns, and remove() would return this very one.
        _inflight.remove(key);
      })) as T;

  /// Fetches [file] of a Hugging Face repo at [revision] into [target],
  /// checked against its SHA-256. Returns `false` if [target] was already
  /// that file.
  ///
  /// The token only goes to Hugging Face: it answers with a redirect to a
  /// CDN, which is fetched without it.
  Future<bool> _downloadFile(
    String repoId,
    String revision,
    PhononModelFile file,
    File target,
    String? token,
    void Function(double) onProgress,
  ) async {
    if (await target.exists() &&
        await target.length() == file.bytes &&
        await _matches(target, file) == null) {
      onProgress(1);
      return false;
    }
    final part = File('${target.path}.part');
    var url = '$baseUrl/$repoId/resolve/$revision/${file.path}';
    var response = await _dio.get(
      url,
      options: Options(
        headers: {if (token != null) 'Authorization': 'Bearer $token'},
      ),
    );
    final location = response.headers.value('location');
    if (location != null) {
      url = location.startsWith('http')
          ? location
          : Uri.parse(url).resolve(location).toString();
      response = await _dio.get(url);
    }
    final sink = part.openWrite();
    var received = 0;
    try {
      await for (final chunk in response.data.stream as Stream<Uint8List>) {
        sink.add(chunk);
        received += chunk.length;
        // Clamped: a file of another size fails the check below.
        onProgress(file.bytes == 0 ? 0 : (received / file.bytes).clamp(0, 1));
      }
      await sink.flush();
      await sink.close();
    } catch (_) {
      await sink.close();
      if (await part.exists()) await part.delete();
      rethrow;
    }
    final mismatch = await _matches(part, file);
    if (mismatch != null) {
      await part.delete();
      throw PhononCorruptDownloadException(
          file.path, mismatch.expected, mismatch.actual);
    }
    await part.rename(target.path);
    return true;
  }

  /// `null` when [f] is [file] by the hash pinned for it (SHA-256, else the
  /// git blob SHA-1), else what was expected and found.
  static Future<({String expected, String actual})?> _matches(
    File f,
    PhononModelFile file,
  ) async {
    if (file.sha256.isNotEmpty) {
      final actual = await _sha256(f);
      return actual == file.sha256
          ? null
          : (expected: file.sha256, actual: actual);
    }
    if (file.gitBlobSha1.isNotEmpty) {
      final actual = await gitBlobSha1(f);
      return actual == file.gitBlobSha1
          ? null
          : (expected: file.gitBlobSha1, actual: actual);
    }
    return null;
  }

  /// Git's blob id of [file]: SHA-1 of `blob <size>\0` and the content.
  @visibleForTesting
  static Future<String> gitBlobSha1(File file) async {
    final header = utf8.encode('blob ${await file.length()}\u0000');
    Stream<List<int>> bytes() async* {
      yield header;
      yield* file.openRead();
    }

    return (await sha1.bind(bytes()).first).toString();
  }

  static Future<String> _sha256(File file) async {
    final digest = await sha256.bind(file.openRead()).first;
    return digest.toString();
  }

  static Future<int> _sizeOf(Directory dir) async {
    if (!await dir.exists()) return 0;
    var bytes = 0;
    await for (final entity in dir.list(recursive: true)) {
      if (entity is File) bytes += await entity.length();
    }
    return bytes;
  }

  static Future<Set<String>> _assetKeys() async {
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    return manifest.listAssets().toSet();
  }

  static String _assetPrefixes(String assetDir) =>
      assetDir.endsWith('/') ? assetDir : '$assetDir/';
}

/// One file of a Core ML bundle, as `bundle.json` lists it.
class _BundleFile {
  const _BundleFile(this.path, this.bytes);

  final String path;
  final int bytes;
}
