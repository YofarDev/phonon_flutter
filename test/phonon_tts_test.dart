import 'package:flutter_test/flutter_test.dart';
import 'package:phonon_flutter/phonon_flutter.dart';

void main() {
  group('PhononTTS before initialization', () {
    test('reports its default state', () {
      final tts = PhononTTS();
      expect(tts.isInitialized, isFalse);
      expect(tts.language, PhononLanguage.english);
      expect(tts.voice, isNull);
      expect(PhononTTS.sampleRate, 24000);
    });

    test('refuses to list voices or synthesize', () async {
      final tts = PhononTTS();
      expect(() => tts.voices, throwsStateError);
      expect(() => tts.languages, throwsStateError);
      expect(tts.synthesizeStream('hi'), emitsError(isA<StateError>()));
      await expectLater(tts.setVoice('x'), throwsStateError);
    });

    test('fails to load a missing model folder', () async {
      final tts = PhononTTS();
      await expectLater(
        tts.initialize(modelDir: '/no/such/phonon/model'),
        throwsA(isA<PhononException>()),
      );
      expect(tts.isInitialized, isFalse);
      await tts.dispose();
    });

    test('stop and dispose are safe', () async {
      final tts = PhononTTS();
      tts.stop();
      await tts.dispose();
      await tts.dispose();
    });
  });
}
