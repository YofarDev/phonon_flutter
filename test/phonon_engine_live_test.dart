// End-to-end tests against a real model and the real runtime. They run only
// when both are pointed at:
//
//   PHONON_TEST_DYLIB=$PWD/macos/phonon_flutter/Frameworks/PhononCore.xcframework/macos-arm64_x86_64/libPhononCore.dylib \
//   PHONON_TEST_MODEL_DIR=<checkpoint folder or Core ML bundle> \
//   flutter test test/phonon_engine_live_test.dart
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:phonon_flutter/phonon_flutter.dart';
import 'package:phonon_flutter/src/bindings.dart';

void main() {
  final dylib = Platform.environment['PHONON_TEST_DYLIB'];
  final modelDir = Platform.environment['PHONON_TEST_MODEL_DIR'];
  final language = PhononLanguage.fromCode(
    Platform.environment['PHONON_TEST_LANGUAGE'] ?? 'en',
  );
  final compute = Platform.environment['PHONON_TEST_UNIT'] == 'cpu'
      ? PhononComputeUnit.cpu
      : PhononComputeUnit.neuralEngine;
  final skip = dylib == null || modelDir == null
      ? 'needs a runtime and a model'
      : null;

  PttsBindings.overrideLibrary = dylib == null
      ? null
      : DynamicLibrary.open(dylib);

  late PhononEngine engine;

  setUp(() {
    engine = PhononEngine.load(
      modelDir!,
      language: language,
      computeUnit: compute,
      threads: 2,
    );
  });

  tearDown(() => engine.dispose());

  test('loads and lists what the model speaks', () {
    expect(engine.voices, isNotEmpty);
    expect(engine.languages, contains(language.code));
  }, skip: skip);

  test(
    'synthesizes audible-length audio',
    () {
      final ({TTSResult audio, GenerationStats stats}) out = engine.synthesize(
        'Hello from Phonon. This is a Flutter plugin speaking on the device.',
      );
      final pcm = out.audio.audioData;
      expect(pcm.length, out.stats.samples);
      expect(out.audio.duration, greaterThan(1.5));
      expect(pcm.every((s) => s.isFinite), isTrue);
      // Some signal, not silence.
      final peak = pcm.fold<double>(0, (m, s) => s.abs() > m ? s.abs() : m);
      expect(peak, greaterThan(0.1));
      expect(out.stats.firstAudioMs, lessThan(out.stats.totalMs));
    },
    skip: skip,
    timeout: const Timeout(Duration(minutes: 3)),
  );

  test(
    'streams chunks as they are generated',
    () async {
      final chunks = <Float32List>[];
      final stats = engine.speak(
        'One. Two. Three sentences, spoken one after the other.',
        onAudio: (chunk) {
          chunks.add(chunk);
          return true;
        },
      );
      expect(chunks.length, greaterThan(5));
      expect(chunks.fold<int>(0, (n, c) => n + c.length), stats.samples);
    },
    skip: skip,
    timeout: const Timeout(Duration(minutes: 3)),
  );

  test(
    'stops early when the callback says so',
    () {
      var calls = 0;
      engine.speak(
        'A long sentence that will be cut off well before it ends, on purpose.',
        onAudio: (chunk) {
          calls++;
          return calls < 3;
        },
      );
      expect(calls, 3);
    },
    skip: skip,
    timeout: const Timeout(Duration(minutes: 3)),
  );

  test(
    'gives the same audio for the same seed',
    () {
      Float32List run() {
        engine.setTemperature(0.8);
        engine.setSeed(42);
        return engine.synthesize('Sampling can be reproduced.').audio.audioData;
      }

      final a = run();
      final b = run();
      expect(b.length, a.length);
      expect(b, equals(a));
    },
    skip: skip,
    timeout: const Timeout(Duration(minutes: 3)),
  );

  test(
    'each voice gives its own reading of the same text',
    () {
      final voices = engine.voices;
      if (voices.length < 2) {
        markTestSkipped('this model folder has one voice');
      }
      engine.setTemperature(0.8);
      Float32List read(String voice) {
        engine.setVoice(voice);
        engine.setSeed(42);
        return engine
            .synthesize('The same words, read by another voice.')
            .audio
            .audioData;
      }

      final first = read(voices[0]);
      expect(read(voices[0]), equals(first)); // a voice is reproducible
      final second = read(voices[1]);
      expect(second, isNot(equals(first)));
      // Audibly different, not just a different tail of samples.
      var far = 0;
      for (var i = 0; i < first.length && i < second.length; i++) {
        if ((first[i] - second[i]).abs() > 0.05) far++;
      }
      expect(far, greaterThan(first.length ~/ 10));
    },
    skip: skip,
    timeout: const Timeout(Duration(minutes: 3)),
  );

  test('rejects an unknown voice with the runtime message', () {
    expect(
      () => engine.setVoice('no-such-voice'),
      throwsA(isA<PhononException>()),
    );
  }, skip: skip);

  test(
    'writes a WAV of the audio',
    () {
      final wav = engine.synthesize('Wave file.').audio.toWavBytes();
      expect(String.fromCharCodes(wav, 0, 4), 'RIFF');
    },
    skip: skip,
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
