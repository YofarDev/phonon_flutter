import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:phonon_flutter/phonon_flutter.dart';

/// Runs the plugin the way the demo does, without a user: install the bundled
/// model (or download it on Android), load it, speak, write a report, quit.
/// Each line is written as it happens, so a hang leaves a trail.
///
///   flutter build macos --debug --dart-define=PHONON_SELF_CHECK=true
///   flutter build ios --simulator --debug --dart-define=PHONON_SELF_CHECK=true
Future<void> runSelfCheck() async {
  WidgetsFlutterBinding.ensureInitialized();
  final support = await getApplicationSupportDirectory();
  final report = File('${support.path}/self_check.txt');
  await report.writeAsString('start\n');
  void log(String line) {
    report.writeAsStringSync('$line\n', mode: FileMode.append, flush: true);
    // `print` reaches logcat on Android and the console on desktop.
    // ignore: avoid_print
    print(line);
  }

  // Never leave the process hanging: a stuck step still leaves a trail.
  Timer(const Duration(minutes: 6), () => exit(3));

  try {
    final sw = Stopwatch()..start();
    // The open English model: small, and it needs no access token.
    final manager = PhononModelManager.instance;
    const model = PhononModel.english31m;
    log('resolving model dir...');
    final dir = await manager.resolveDir(
      model,
      onProgress: (done, total, file, p) =>
          log('download $file ${(p * 100).round()}%'),
    );
    log('model dir: $dir (${sw.elapsedMilliseconds} ms)');
    log('files: ${Directory(dir).listSync(recursive: true).whereType<File>().length}');

    final tts = PhononTTS(threads: 2);
    log('loading...');
    await tts.initialize(modelDir: dir, language: PhononLanguage.english);
    log('loaded in ${sw.elapsedMilliseconds} ms, voices ${tts.voices}, languages ${tts.languages}');

    final result = await tts.synthesize('Hello from the example app.');
    log('synthesized ${result.duration.toStringAsFixed(2)} s, ${result.audioData.length} samples, ${tts.lastStats}');
    await File('${support.path}/self_check.wav')
        .writeAsBytes(result.toWavBytes());

    var chunks = 0;
    await for (final _ in tts.synthesizeStream('One. Two. Three sentences.')) {
      chunks++;
    }
    log('streamed $chunks chunks');
    await tts.dispose();
    log('OK');
    exit(0);
  } catch (e, s) {
    log('FAILED: $e\n$s');
    exit(1);
  }
}
