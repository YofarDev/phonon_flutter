// Downloads a catalog voice into the checkpoint, reloads, and checks that the
// model now speaks in it. Android and Linux: on iOS and macOS the voices come
// with the exported Core ML bundle.
//
//   flutter test integration_test/voice_test.dart -d <android-device>
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:phonon_flutter/phonon_flutter.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a downloaded voice is listed and changes the audio',
      (tester) async {
    const model = PhononModel.english31m;
    final manager = PhononModelManager.instance;
    final tts = PhononTTS(threads: 2);
    await tts.initialize(
      modelDir: await manager.checkpointPath(model),
      language: PhononLanguage.english,
    );

    // initialize() picked, or downloaded, an English voice on its own.
    final auto = PhononVoice.byName(tts.voice!)!;
    expect(auto.language, 'en');
    expect(tts.voices, contains(auto.name));
    await tts.setSeed(42);
    await tts.setTemperature(0.8);
    const text = 'The same words, read by another voice.';
    final before = (await tts.synthesize(text)).audioData;
    final other = auto.name == 'Juniper'
        ? PhononVoice.byName('Zoey')!
        : PhononVoice.byName('Juniper')!;

    // Installing a voice that is already there downloads nothing, and
    // addVoice still reloads and switches.
    expect(await manager.installVoice(auto, model), isFalse);
    await tts.addVoice(auto);
    expect(tts.voice, auto.name);
    expect(tts.language, PhononLanguage.english);

    // A second voice reads the same text differently.
    await tts.addVoice(other);
    expect(tts.voices, containsAll([auto.name, other.name]));
    expect(tts.voice, other.name);
    final after = (await tts.synthesize(text)).audioData;
    expect(after, isNot(equals(before)));

    await manager.deleteVoice(other, model);
    await tts.dispose();
  });
}
