// End-to-end tests of PhononTTS and its background isolate. Skipped unless
// PHONON_TEST_DYLIB and PHONON_TEST_MODEL_DIR are set; see
// phonon_engine_live_test.dart.
import 'dart:async';
import 'dart:ffi';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:phonon_flutter/phonon_flutter.dart';
import 'package:phonon_flutter/src/bindings.dart';

void main() {
  final dylib = Platform.environment['PHONON_TEST_DYLIB'];
  final modelDir = Platform.environment['PHONON_TEST_MODEL_DIR'];
  final skip = dylib == null || modelDir == null
      ? 'needs a runtime and a model'
      : null;

  PttsBindings.overrideLibrary = dylib == null
      ? null
      : DynamicLibrary.open(dylib);

  test(
    'synthesizes off the main isolate and reports timings',
    () async {
      final tts = PhononTTS(threads: 2);
      await tts.initialize(
        modelDir: modelDir!,
        language: PhononLanguage.english,
      );
      expect(tts.isInitialized, isTrue);
      expect(tts.voices, isNotEmpty);

      final result = await tts.synthesize('Hello from a background isolate.');
      expect(result.duration, greaterThan(0.5));
      expect(result.audioData, hasLength(tts.lastStats.samples));
      expect(tts.lastStats.firstAudioMs, greaterThan(0));
      await tts.dispose();
      expect(tts.isInitialized, isFalse);
    },
    skip: skip,
    timeout: const Timeout(Duration(minutes: 3)),
  );

  test(
    'streams chunks before the utterance is done',
    () async {
      final tts = PhononTTS(threads: 2);
      await tts.initialize(
        modelDir: modelDir!,
        language: PhononLanguage.english,
      );
      var received = 0;
      final firstChunkAt = <Duration>[];
      final sw = Stopwatch()..start();
      await for (final chunk in tts.synthesizeStream(
        'One. Two. Three. Four. Five sentences here.',
      )) {
        received += chunk.audioData.length;
        firstChunkAt.add(sw.elapsed);
      }
      expect(firstChunkAt.length, greaterThan(5));
      expect(received, tts.lastStats.samples);
      expect(firstChunkAt.first, lessThan(sw.elapsed));
      await tts.dispose();
    },
    skip: skip,
    timeout: const Timeout(Duration(minutes: 3)),
  );

  test(
    'stop ends the utterance early',
    () async {
      final tts = PhononTTS(threads: 2);
      await tts.initialize(
        modelDir: modelDir!,
        language: PhononLanguage.english,
      );
      final long = List.filled(
        30,
        'This sentence goes on for a while.',
      ).join(' ');
      final full = await tts.synthesize(long);

      var got = 0;
      var chunks = 0;
      final done = Completer<void>();
      final sub = tts
          .synthesizeStream(long)
          .listen(
            (chunk) {
              got += chunk.audioData.length;
              if (++chunks == 2) tts.stop();
            },
            onDone: done.complete,
            onError: done.completeError,
          );
      await done.future;
      await sub.cancel();

      expect(chunks, 2);
      expect(got, lessThan(full.audioData.length));
      // Still usable afterwards.
      expect((await tts.synthesize('After a stop.')).audioData, isNotEmpty);
      await tts.dispose();
    },
    skip: skip,
    timeout: const Timeout(Duration(minutes: 3)),
  );

  test(
    'cancelling the subscription stops the generation',
    () async {
      final tts = PhononTTS(threads: 2);
      await tts.initialize(
        modelDir: modelDir!,
        language: PhononLanguage.english,
      );
      final long = List.filled(
        30,
        'This sentence goes on for a while.',
      ).join(' ');
      final sub = tts.synthesizeStream(long).listen(null);
      await Future<void>.delayed(const Duration(milliseconds: 600));
      await sub.cancel();
      // The next call runs once the stopped one has returned.
      expect((await tts.synthesize('Next.')).audioData, isNotEmpty);
      await tts.dispose();
    },
    skip: skip,
    timeout: const Timeout(Duration(minutes: 3)),
  );

  test(
    'switches voice, language and temperature through the isolate',
    () async {
      final tts = PhononTTS(threads: 2);
      await tts.initialize(
        modelDir: modelDir!,
        language: PhononLanguage.english,
      );
      await tts.setVoice(tts.voices.first);
      expect(tts.voice, tts.voices.first);
      await tts.setLanguage(PhononLanguage.none);
      expect(tts.language, PhononLanguage.none);
      await tts.setTemperature(0);
      await tts.setSeed(7);
      final result = await tts.synthesize('Deterministic.');
      expect(result.audioData, isNotEmpty);
      await expectLater(tts.setVoice('nope'), throwsA(isA<PhononException>()));
      // Still usable after the error.
      expect((await tts.synthesize('Still here.')).audioData, isNotEmpty);
      await tts.dispose();
    },
    skip: skip,
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
