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
      expect(PhononLanguage.of(model), PhononLanguage.values.sublist(0, 5));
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
      expect(
        PhononModel.byId('phonon-40m-multilingual'),
        PhononModel.multilingual40m,
      );
      expect(PhononModel.byId('phonon-40m-fr'), PhononModel.french40m);
      expect(PhononModel.byId('nope'), isNull);
    });

    test('pins every file to a revision and a hash', () {
      for (final model in PhononModel.all) {
        expect(
          model.revision,
          matches(RegExp(r'^[0-9a-f]{40}$')),
          reason: model.id,
        );
        expect(model.files.map((f) => f.path), [
          'config.json',
          'default-voice.safetensors',
          'model.q8.gguf',
          'tokenizer.json',
        ]);
        for (final file in model.files) {
          final pinned =
              RegExp(r'^[0-9a-f]{64}$').hasMatch(file.sha256) ||
              RegExp(r'^[0-9a-f]{40}$').hasMatch(file.gitBlobSha1);
          expect(pinned, isTrue, reason: '${model.id}/${file.path}');
        }
        // The large files always have a SHA-256, even in gated repos.
        expect(model.files[1].sha256, hasLength(64), reason: model.id);
        expect(model.files[2].sha256, hasLength(64), reason: model.id);
      }
    });

    test('has a model for every language', () {
      expect(PhononModel.all, hasLength(17));
      for (final language in PhononLanguage.values) {
        if (language == PhononLanguage.none) continue;
        expect(
          PhononModel.forLanguage(language.code),
          isNotEmpty,
          reason: language.code,
        );
      }
      expect(PhononModel.forLanguage('fr'), [
        PhononModel.multilingual40m,
        PhononModel.french40m,
      ]);
      final ids = PhononModel.all.map((m) => m.id).toSet();
      expect(ids, hasLength(PhononModel.all.length));
      for (final m in PhononModel.all) {
        expect(PhononModel.byId(m.id), m);
      }
    });
  });

  group('PhononLanguage', () {
    test('maps codes both ways', () {
      expect(PhononLanguage.french.code, 'fr');
      expect(PhononLanguage.fromCode('de'), PhononLanguage.german);
      expect(PhononLanguage.none.code, 'none');
      expect(() => PhononLanguage.fromCode('xx'), throwsArgumentError);
      expect(PhononLanguage.fromCode('ja'), PhononLanguage.japanese);
      expect(PhononLanguage.japanese.nativeName, '日本語');
    });

    test('covers every language of the voice catalog', () {
      final codes = PhononLanguage.values.map((l) => l.code).toSet();
      for (final voice in phononVoiceCatalog) {
        expect(codes, contains(voice.language), reason: voice.name);
      }
    });
  });
}
