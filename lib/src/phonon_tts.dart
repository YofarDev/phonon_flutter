import 'dart:async';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import 'bindings.dart';
import 'phonon_engine.dart';
import 'model_manager.dart';
import 'phonon_language.dart';
import 'phonon_model.dart';
import 'phonon_voice.dart';
import 'phonon_voice_catalog.g.dart' show phononVoiceCatalog;
import 'tts_result.dart';

/// Text-to-speech with Phonon, on the device.
///
/// The model is loaded once and kept in a background isolate, so synthesis
/// never blocks the UI. Audio arrives chunk by chunk while it is generated:
///
/// ```dart
/// final tts = PhononTTS();
/// await tts.initialize(
///   modelDir: dir,
///   language: PhononLanguage.french,
/// );
///
/// final result = await tts.synthesize('Bonjour tout le monde !');
/// await TTSAudioPlayer().play(result);
///
/// await for (final chunk in tts.synthesizeStream('Un long texte...')) {
///   // The first chunk arrives well before the utterance is done.
/// }
/// ```
///
/// One instance speaks one utterance at a time; calls are queued in order.
class PhononTTS {
  /// Creates an instance. Pass [threads] to set the CPU thread count; it
  /// takes effect with the first model loaded in the process.
  PhononTTS({this.threads, this.computeUnit});

  /// CPU thread count of the runtime, or `null` for its default (one per core).
  final int? threads;

  /// What the model runs on. The default is the Neural Engine on iOS and
  /// macOS, and the CPU elsewhere.
  final PhononComputeUnit? computeUnit;

  /// Folder the model was loaded from, to reload it after a voice is added.
  String? _modelDir;
  double? _temperature;
  int? _seed;
  _Worker? _worker;
  PhononLanguage _language = PhononLanguage.english;
  String? _voice;
  Future<void> _tail = Future.value();

  /// Timings of the last utterance that finished generating.
  GenerationStats lastStats = const GenerationStats.empty();

  bool get isInitialized => _worker != null;

  /// Sample rate of the generated audio in Hz (24000).
  static const int sampleRate = PhononEngine.sampleRate;

  /// The language text is normalized as before synthesis.
  PhononLanguage get language => _language;

  /// The voice spoken in, or `null` for the model's own default voice.
  String? get voice => _voice;

  /// The voices the loaded model can speak in.
  List<String> get voices => _requireWorker().voices;

  /// The language codes the model was trained for.
  List<String> get languages => _requireWorker().languages;

  /// Loads the model in [modelDir], speaking in [voice].
  ///
  /// Without [voice], it speaks in an installed voice of [language] (the
  /// runtime's first one if there is none). On Android and Linux, when the
  /// checkpoint has no voice of [language], one is downloaded from the
  /// catalog unless [downloadVoice] is `false`; if that fails, the model
  /// still loads, in the voice it has.
  ///
  /// On Android and Linux [modelDir] is a checkpoint folder, on iOS and
  /// macOS a Core ML bundle. [PhononModelManager.resolveDir] finds or downloads one.
  Future<void> initialize({
    required String modelDir,
    PhononLanguage language = PhononLanguage.english,
    String? voice,
    bool downloadVoice = true,
  }) async {
    if (_worker != null) throw StateError('PhononTTS is already initialized');
    await _load(modelDir, language);
    // A checkpoint fresh from Hugging Face has one voice, an English one. Get
    // one of the language instead, so the model does not read it with a
    // foreign accent. Offline, it keeps the voice it has.
    if (voice == null &&
        downloadVoice &&
        !_hasVoiceOf(language) &&
        !Platform.isIOS &&
        !Platform.isMacOS) {
      final native = phononVoiceCatalog.where(
        (v) => v.language == language.code && v.locale != 'characters',
      );
      if (native.isNotEmpty) {
        try {
          await PhononModelManager.instance.installVoice(
            native.first,
            _checkpointModel,
          );
          await _reload();
        } on Exception {
          // Not fatal: the model still speaks, in its own voice.
        }
      }
    }
    // The runtime speaks in its first voice otherwise, whatever its language.
    final voiceOfTheLanguage = phononVoiceCatalog
        .where(
          // Character voices are not a default for anyone's text.
          (v) =>
              v.language == language.code &&
              v.locale != 'characters' &&
              _worker!.voices.contains(v.name),
        )
        .map((v) => v.name);
    await setVoice(
      voice ?? voiceOfTheLanguage.firstOrNull ?? _worker!.voices.first,
    );
  }

  bool _hasVoiceOf(PhononLanguage language) => phononVoiceCatalog.any(
    (v) => v.language == language.code && _worker!.voices.contains(v.name),
  );

  /// Loads the model in the worker. Queues nothing, so it is safe to call
  /// from inside a queued call (see [addVoice]).
  Future<void> _load(String modelDir, PhononLanguage language) async {
    final worker = await _Worker.spawn(threads: threads);
    try {
      final info =
          await worker.request([
                'load',
                modelDir,
                (computeUnit ?? defaultComputeUnit).value,
                language.code,
                threads,
              ])
              as Map;
      worker.voices = List.unmodifiable(info['voices'] as List);
      worker.languages = List.unmodifiable(info['languages'] as List);
    } catch (_) {
      await worker.shutdown();
      rethrow;
    }
    _worker = worker;
    _modelDir = modelDir;
    _language = language;
    _voice = null;
  }

  /// Downloads [voice] from the catalog, adds it to the loaded model and
  /// speaks in it from the next utterance on. The catalog is open, so no
  /// token is needed. The model is reloaded to see the new voice, which takes
  /// a moment; language, temperature and seed are kept.
  ///
  /// Android and Linux only: on iOS and macOS the runtime takes its voices
  /// from the exported Core ML bundle, so add them there with
  /// `scripts/export_coreml.sh --voices`.
  Future<void> addVoice(
    PhononVoice voice, {
    void Function(double progress)? onProgress,
  }) => _enqueue(() async {
    if (_worker == null) throw StateError('PhononTTS is not initialized');
    if (Platform.isIOS || Platform.isMacOS) {
      throw UnsupportedError(
        'On iOS and macOS the voices come with the Core ML bundle: export it '
        'with this voice (scripts/export_coreml.sh --voices)',
      );
    }
    await PhononModelManager.instance.installVoice(
      voice,
      _checkpointModel,
      onProgress: onProgress,
    );
    await _reload();
    await _requireWorker().request(['setVoice', voice.name]);
    _voice = voice.name;
  });

  /// The model a checkpoint folder was downloaded for.
  PhononModel get _checkpointModel {
    final id = _modelDir!.split('/').last.split('_').first;
    return PhononModel.byId(id) ??
        (throw StateError('$_modelDir is not a downloaded checkpoint'));
  }

  /// Loads the model again, keeping the settings.
  Future<void> _reload() async {
    final old = _worker!;
    old.stop();
    await old.shutdown();
    _worker = null;
    // The reload resets the settings, so keep what the user set.
    final temperature = _temperature;
    final seed = _seed;
    await _load(_modelDir!, _language);
    // Straight to the worker: this runs inside a queued call, so the public
    // setters would queue behind it and never run.
    final worker = _worker!;
    if (temperature != null) {
      await worker.request(['setTemperature', temperature]);
    }
    if (seed != null) await worker.request(['setSeed', seed]);
  }

  /// Speaks in [voice], one of [voices], from the next utterance on.
  Future<void> setVoice(String voice) => _enqueue(() async {
    if (_voice == voice) return;
    await _requireWorker().request(['setVoice', voice]);
    _voice = voice;
  });

  /// Normalizes text as [language] from the next utterance on, with no reload.
  /// Pair it with a voice of that language.
  Future<void> setLanguage(PhononLanguage language) => _enqueue(() async {
    if (_language == language) return;
    await _requireWorker().request(['setLanguage', language.code]);
    _language = language;
  });

  /// Samples at [temperature] from the next utterance on: higher varies more,
  /// 0 removes the randomness.
  Future<void> setTemperature(double temperature) => _enqueue(() async {
    await _requireWorker().request(['setTemperature', temperature]);
    _temperature = temperature;
  });

  /// Seeds the sampling until it is set again: on the same device and model,
  /// the same seed gives the same audio.
  Future<void> setSeed(int seed) => _enqueue(() async {
    await _requireWorker().request(['setSeed', seed]);
    _seed = seed;
  });

  /// Synthesizes [text] and returns the whole utterance.
  ///
  /// Long text is split into sentences and spoken one after the other, so
  /// prosody does not carry across the whole text. Cancelling the returned
  /// future stops the generation.
  Future<TTSResult> synthesize(String text) async {
    final chunks = <Float32List>[];
    var total = 0;
    await for (final chunk in synthesizeStream(text)) {
      chunks.add(chunk.audioData);
      total += chunk.audioData.length;
    }
    final audio = Float32List(total);
    var offset = 0;
    for (final chunk in chunks) {
      audio.setRange(offset, offset + chunk.length, chunk);
      offset += chunk.length;
    }
    return TTSResult(audioData: audio, sampleRate: sampleRate);
  }

  /// Synthesizes [text], yielding audio chunk by chunk as it is generated.
  ///
  /// Cancelling the subscription (or [stop]) ends the utterance early;
  /// [lastStats] then describes the audio generated until then.
  Stream<TTSResult> synthesizeStream(String text) {
    late final StreamController<TTSResult> controller;
    late StreamSubscription<Object?> subscription;
    var finished = false;
    _Worker? worker;

    Future<void> finish() async {
      if (finished) return;
      finished = true;
      subscription.cancel();
      await controller.close();
    }

    controller = StreamController<TTSResult>(
      onListen: () {
        _enqueue(() async {
          final chunks = ReceivePort();
          subscription = chunks.listen((chunk) {
            if (!finished) {
              controller.add(
                TTSResult(
                  audioData: chunk as Float32List,
                  sampleRate: sampleRate,
                ),
              );
            }
          });
          try {
            final w = _requireWorker();
            worker = w;
            lastStats =
                await w.request(['speak', text, chunks.sendPort])
                    as GenerationStats;
            await finish();
          } catch (e, s) {
            finished = true;
            subscription.cancel();
            controller.addError(e, s);
            await controller.close();
          } finally {
            chunks.close();
          }
        });
      },
      // Cancelling mid-generation stops the runtime at its next chunk.
      onCancel: () {
        if (!finished) worker?.stop();
      },
    );
    return controller.stream;
  }

  /// Stops the utterance being generated, if any. Queued calls still run.
  void stop() => _worker?.stop();

  /// Stops any utterance and frees the model.
  Future<void> dispose() async {
    final worker = _worker;
    _worker = null;
    if (worker == null) return;
    worker.stop();
    await _tail;
    await worker.shutdown();
  }

  /// [computeUnit], or the Neural Engine on iOS and macOS and the CPU elsewhere.
  PhononComputeUnit get defaultComputeUnit {
    final chosen = computeUnit;
    if (chosen != null) return chosen;
    return (Platform.isIOS || Platform.isMacOS)
        ? PhononComputeUnit.neuralEngine
        : PhononComputeUnit.cpu;
  }

  /// Runs [action] after every call queued before it.
  Future<T> _enqueue<T>(Future<T> Function() action) {
    final result = _tail.then((_) => action());
    _tail = result.then((_) {}, onError: (_) {});
    return result;
  }

  _Worker _requireWorker() {
    final worker = _worker;
    if (worker == null) throw StateError('PhononTTS is not initialized');
    return worker;
  }
}

/// One background isolate holding one loaded model.
class _Worker {
  _Worker._(this._isolate, this._toWorker, this._stopAddress);

  final Isolate _isolate;
  final SendPort _toWorker;

  /// Native address of an int32 the main isolate writes 1 to, to stop.
  final int _stopAddress;

  List<String> voices = const [];
  List<String> languages = const [];

  static Future<_Worker> spawn({int? threads}) async {
    final ready = ReceivePort();
    final isolate = await Isolate.spawn(
      _phononWorker,
      ready.sendPort,
      debugName: 'phonon.tts',
    );
    final hello = await ready.first as Map;
    ready.close();
    return _Worker._(isolate, hello['port'] as SendPort, hello['stop'] as int);
  }

  /// Flags the current utterance to stop at its next chunk.
  void stop() => Pointer<Int32>.fromAddress(_stopAddress).value = 1;

  /// Sends [message] and returns the worker's answer.
  Future<Object?> request(List<Object?> message) async {
    final reply = ReceivePort();
    _toWorker.send([...message, reply.sendPort]);
    final answer = await reply.first as List<Object?>;
    reply.close();
    if (answer[0] == 'error') {
      var message = answer[1] as String;
      if (message.startsWith('PhononException: ')) {
        message = message.substring('PhononException: '.length);
      }
      throw PhononException(message);
    }
    return answer[1];
  }

  Future<void> shutdown() async {
    await request(['dispose']);
    _isolate.kill(priority: Isolate.immediate);
  }
}

/// Entry point of the background isolate.
void _phononWorker(SendPort toMain) {
  final fromMain = ReceivePort();

  // Shared with the main isolate, which writes 1 to stop the utterance.
  final stopFlag = calloc<Int32>();
  toMain.send({'stop': stopFlag.address, 'port': fromMain.sendPort});
  PhononEngine? engine;

  fromMain.listen((raw) {
    final message = raw as List<Object?>;
    final reply = message.last as SendPort;
    try {
      switch (message[0]) {
        case 'load':
          engine = PhononEngine.load(
            message[1] as String,
            computeUnit: PhononComputeUnit.values.firstWhere(
              (u) => u.value == message[2],
            ),
            language: PhononLanguage.fromCode(message[3] as String),
            threads: message[4] as int?,
          );
          reply.send([
            'ok',
            {'voices': engine!.voices, 'languages': engine!.languages},
          ]);
        case 'setVoice':
          engine!.setVoice(message[1] as String);
          reply.send(['ok', null]);
        case 'setLanguage':
          engine!.setLanguage(PhononLanguage.fromCode(message[1] as String));
          reply.send(['ok', null]);
        case 'setTemperature':
          engine!.setTemperature(message[1] as double);
          reply.send(['ok', null]);
        case 'setSeed':
          engine!.setSeed(message[1] as int);
          reply.send(['ok', null]);
        case 'dispose':
          engine?.dispose();
          engine = null;
          reply.send(['ok', null]);
        case 'speak':
          final chunks = message[2] as SendPort;
          stopFlag.value = 0;
          final stats = engine!.speak(
            message[1] as String,
            onAudio: (chunk) {
              if (stopFlag.value != 0) return false;
              chunks.send(chunk);
              return true;
            },
          );
          reply.send([
            'ok',
            GenerationStats(
              firstAudioMs: stats.firstAudioMs,
              totalMs: stats.totalMs,
              frames: stats.frames,
              samples: stats.samples,
            ),
          ]);
        default:
          throw StateError('Unknown message ${message[0]}');
      }
    } catch (e) {
      reply.send(['error', e.toString()]);
    }
  });
}
