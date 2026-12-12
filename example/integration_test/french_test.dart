// The gated multilingual model, downloaded for real, speaking French in a
// French catalog voice. Android and Linux. Pass the token:
//
//   flutter test integration_test/french_test.dart -d <device> \
//     --dart-define=HF_TOKEN=hf_...
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:phonon_flutter/phonon_flutter.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the multilingual model speaks French in a French voice',
      (tester) async {
    const token = String.fromEnvironment('HF_TOKEN');
    expect(token, isNotEmpty, reason: 'pass --dart-define=HF_TOKEN=');
    const model = PhononModel.multilingual40m;
    final manager = PhononModelManager.instance;
    final tts = PhononTTS(threads: 2);

    // SHA-256 checked against the catalog: a wrong file throws here.
    final dir = await manager.checkpointPath(model, token: token);
    await tts.initialize(modelDir: dir, language: PhononLanguage.french);
    expect(tts.languages, containsAll(['en', 'fr', 'de', 'es', 'pt']));
    // A fresh checkpoint has only `default`, an English voice: a French one
    // was downloaded and selected on its own.
    expect(tts.voices, contains('default'));
    expect(tts.voice, isNot('default'));
    expect(PhononVoice.byName(tts.voice!)!.language, 'fr');

    await tts.setSeed(42);
    await tts.setTemperature(0.8);
    const text = 'Bonjour tout le monde !';
    final firstFrenchVoice = (await tts.synthesize(text)).audioData;

    final noemie = PhononVoice.byName('Noémie')!;
    await tts.addVoice(noemie);
    expect(tts.voices, containsAll(['default', 'Noémie']));
    expect(tts.voice, 'Noémie');
    expect(tts.language, PhononLanguage.french);

    final secondFrenchVoice = (await tts.synthesize(text)).audioData;
    expect(secondFrenchVoice, isNot(equals(firstFrenchVoice)));

    // A language without an installed voice gets one on its own.
    await tts.dispose();
    final german = PhononTTS(threads: 2);
    await german.initialize(modelDir: dir, language: PhononLanguage.german);
    expect(german.voice, isNotNull);
    expect(PhononVoice.byName(german.voice!)!.language, 'de');
    expect((await german.synthesize('Guten Tag!')).audioData, isNotEmpty);
    await german.dispose();
    await tts.dispose();
  });
}
