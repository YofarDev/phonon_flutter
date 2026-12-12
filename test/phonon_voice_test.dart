import 'package:flutter_test/flutter_test.dart';
import 'package:phonon_flutter/phonon_flutter.dart';

void main() {
  group('PhononVoice catalog', () {
    test('lists the voices of each language of the multilingual model', () {
      expect(phononVoiceCatalog, hasLength(160));
      for (final code in PhononModel.multilingual40m.languages) {
        expect(PhononVoice.inLanguage(code), isNotEmpty, reason: code);
      }
      expect(PhononVoice.inLanguage('fr'), hasLength(15));
      // Male and female voices in every language of the catalog.
      for (final code in phononVoiceCatalog.map((v) => v.language).toSet()) {
        final genders = PhononVoice.inLanguage(code).map((v) => v.gender);
        expect(genders, containsAll(['male', 'female']), reason: code);
      }
      expect(PhononVoice.inLanguage('fr').map((v) => v.locale).toSet(), {
        'fr-fr',
      });
    });

    test('pins every voice to a hash and a file name', () {
      final names = <String>{};
      for (final voice in phononVoiceCatalog) {
        expect(
          voice.sha256,
          matches(RegExp(r'^[0-9a-f]{64}$')),
          reason: voice.name,
        );
        expect(voice.bytes, greaterThan(0));
        expect(voice.path, 'voices/${voice.id}.safetensors');
        expect(
          names.add(voice.name),
          isTrue,
          reason: 'duplicate name ${voice.name}',
        );
      }
    });

    test('finds a voice by name and compares by id', () {
      final zoey = PhononVoice.byName('Zoey')!;
      expect(zoey.locale, 'en-us');
      expect(zoey.language, 'en');
      expect(zoey, isNot(PhononVoice.byName('Easton')));
      expect(PhononVoice.byName('Noémie'), isNotNull);
      expect(PhononVoice.byName('nope'), isNull);
      // The six French male voices, by catalog id.
      const frenchMen = {
        'Tek4tJXiX6_yvXq7': 'Augustin',
        'aXMVwiUhITMrwPzd': 'Arnaud',
        'YKeBw3OV1RgpdhLh': 'Jules',
        'rqqeErpASHVQXHDd': 'Baptiste',
        'LIv4NaG8ay4Mhqtd': 'Lucien',
        'biuhvu17TxVKOcyy': 'Marius',
      };
      frenchMen.forEach((id, name) {
        final voice = PhononVoice.byId(id)!;
        expect(voice.name, name);
        expect(voice.gender, 'male');
        expect(voice.locale, 'fr-fr');
      });
      expect(PhononVoice.byId('nope'), isNull);
    });
  });
}
