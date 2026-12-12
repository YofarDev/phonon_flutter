// Speaks the same quiz-host lines in several voices of one model, writes one
// WAV per voice and a timing report. Runs only when pointed at a runtime, a
// model and an output folder:
//
//   PHONON_TEST_DYLIB=$PWD/macos/phonon_flutter/Frameworks/PhononCore.xcframework/macos-arm64_x86_64/libPhononCore.dylib \
//   PHONON_TEST_MODEL_DIR=<Core ML bundle or checkpoint> \
//   PHONON_COMPARE_OUT=<folder> \
//   PHONON_COMPARE_VOICES=Augustin,Arnaud,Jules,Baptiste,Lucien,Marius \
//   flutter test test/voice_compare_live_test.dart
//
// Optional: PHONON_TEST_UNIT=cpu, PHONON_COMPARE_THREADS (default 4).
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:phonon_flutter/phonon_flutter.dart';
import 'package:phonon_flutter/src/bindings.dart';

/// Lines typical of a TV quiz host: a question with a number and a proper
/// noun, an exclamation, and two sarcastic remarks.
const quizLines = [
  'Question numéro 7, pour 500 points : en quelle année Napoléon Bonaparte '
      'a-t-il été sacré empereur ?',
  "Et c'est la bonne réponse ! Incroyable, vous êtes en finale !",
  'Bravo, pour une fois.',
  'Quelle horreur ! Même mon chat aurait trouvé.',
];

void main() {
  final env = Platform.environment;
  final dylib = env['PHONON_TEST_DYLIB'];
  final modelDir = env['PHONON_TEST_MODEL_DIR'];
  final outDir = env['PHONON_COMPARE_OUT'];
  final voices = (env['PHONON_COMPARE_VOICES'] ?? '')
      .split(',')
      .map((v) => v.trim())
      .where((v) => v.isNotEmpty)
      .toList();
  final compute = env['PHONON_TEST_UNIT'] == 'cpu'
      ? PhononComputeUnit.cpu
      : PhononComputeUnit.neuralEngine;
  final threads = int.tryParse(env['PHONON_COMPARE_THREADS'] ?? '') ?? 4;
  final skip = dylib == null || modelDir == null || outDir == null
      ? 'needs a runtime, a model and PHONON_COMPARE_OUT'
      : null;

  test(
    'speaks the quiz lines in each voice',
    () {
      PttsBindings.overrideLibrary = DynamicLibrary.open(dylib!);
      Directory(outDir!).createSync(recursive: true);

      final loadWatch = Stopwatch()..start();
      final engine = PhononEngine.load(
        modelDir!,
        language: PhononLanguage.french,
        computeUnit: compute,
        threads: threads,
      );
      final loadMs = loadWatch.elapsedMilliseconds;
      final names = voices.isEmpty ? engine.voices : voices;
      for (final name in names) {
        expect(engine.voices, contains(name));
      }
      engine.setSeed(42);

      // The first utterance after a load also pays for one-off setup.
      engine.setVoice(names.first);
      final cold = engine.synthesize(quizLines.first);

      final silence = Float32List(PhononEngine.sampleRate * 7 ~/ 10);
      final rows = <Map<String, Object>>[];
      for (var i = 0; i < names.length; i++) {
        final name = names[i];
        engine.setVoice(name);
        final parts = <Float32List>[];
        for (var s = 0; s < quizLines.length; s++) {
          final wall = Stopwatch()..start();
          final out = engine.synthesize(quizLines[s]);
          wall.stop();
          final seconds = out.audio.duration;
          rows.add({
            'voice': name,
            'line': s + 1,
            'ttfa_ms': out.stats.firstAudioMs,
            'total_ms': out.stats.totalMs,
            'wall_ms': wall.elapsedMilliseconds,
            'audio_s': seconds,
            'rtf': out.stats.totalMs / 1000 / seconds,
          });
          parts
            ..add(out.audio.audioData)
            ..add(silence);
        }
        final total = parts.fold(0, (n, p) => n + p.length);
        final pcm = Float32List(total);
        var offset = 0;
        for (final p in parts) {
          pcm.setRange(offset, offset + p.length, p);
          offset += p.length;
        }
        final file = '${(i + 1).toString().padLeft(2, '0')}_$name.wav';
        File('$outDir/$file').writeAsBytesSync(
          TTSResult(
            audioData: pcm,
            sampleRate: PhononEngine.sampleRate,
          ).toWavBytes(),
        );
      }
      engine.dispose();

      final report = {
        'model_dir': modelDir,
        'compute_unit': compute.name,
        'threads': threads,
        'load_ms': loadMs,
        'cold_first_utterance': {
          'ttfa_ms': cold.stats.firstAudioMs,
          'total_ms': cold.stats.totalMs,
          'audio_s': cold.audio.duration,
        },
        'lines': quizLines,
        'rows': rows,
      };
      File(
        '$outDir/timings.json',
      ).writeAsStringSync(const JsonEncoder.withIndent('  ').convert(report));
    },
    skip: skip,
    timeout: const Timeout(Duration(minutes: 20)),
  );
}
