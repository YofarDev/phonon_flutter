import 'package:flutter_test/flutter_test.dart';
import 'package:phonon_flutter/phonon_flutter.dart';

void main() {
  group('PhononModel', () {
    test('the multilingual model speaks the five languages of its card', () {
      final model = PhononModel.multilingual40m;
      expect(model.repoId, 'gradium/phonon-40m-multilingual');
      expect(model.languages, ['en', 'fr', 'de', 'es', 'pt']);
      expect(model.gated, isTrue);
      expect(model.license, 'CC BY-NC 4.0');
      expect(PhononLanguage.of(model),
          PhononLanguage.values.toList()..removeLast());
    });

    test('the English model is open and smaller', () {
      final model = PhononModel.english31m;
      expect(model.gated, isFalse);
      expect(PhononLanguage.of(model), [PhononLanguage.english]);
      expect(model.bytes, lessThan(PhononModel.multilingual40m.bytes));
    });

    test('the French model speaks French only', () {
      final model = PhononModel.french40m;
      expect(model.repoId, 'gradium/phonon-40m-fr');
      expect(model.gated, isTrue);
      expect(model.license, 'CC BY-NC 4.0');
      expect(PhononLanguage.of(model), [PhononLanguage.french]);
    });

    test('sums its file sizes', () {
      expect(
        PhononModel.english31m.bytes,
        PhononModel.english31m.files.fold(0, (sum, f) => sum + f.bytes),
      );
      expect(PhononModel.english31m.bytes, 65051089);
    });

    test('is found by id', () {
      expect(PhononModel.byId('phonon-31m-en'), PhononModel.english31m);
      expect(PhononModel.byId('phonon-40m-multilingual'),
          PhononModel.multilingual40m);
      expect(PhononModel.byId('phonon-40m-fr'), PhononModel.french40m);
      expect(PhononModel.byId('nope'), isNull);
    });

    test('pins every file to a revision and a SHA-256', () {
      for (final model in PhononModel.all) {
        expect(model.revision, matches(RegExp(r'^[0-9a-f]{40}$')));
        for (final file in model.files) {
          expect(file.sha256, matches(RegExp(r'^[0-9a-f]{64}$')),
              reason: file.path);
        }
      }
      expect(PhononModel.english31m.files.map((f) => f.path), [
        'config.json',
        'default-voice.safetensors',
        'model.q8.gguf',
        'tokenizer.json',
      ]);
    });
  });

  group('PhononLanguage', () {
    test('maps codes both ways', () {
      expect(PhononLanguage.french.code, 'fr');
      expect(PhononLanguage.fromCode('de'), PhononLanguage.german);
      expect(PhononLanguage.none.code, 'none');
      expect(() => PhononLanguage.fromCode('xx'), throwsArgumentError);
    });
  });
}
