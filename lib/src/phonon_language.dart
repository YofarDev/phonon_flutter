import 'phonon_model.dart';

/// A language a Phonon model speaks.
///
/// The code selects how the runtime normalizes text before synthesis (numbers,
/// dates, currency, symbols), so pick the language the text is written in.
enum PhononLanguage {
  english('en'),
  french('fr'),
  german('de'),
  spanish('es'),
  portuguese('pt'),

  /// Reads the text as written, with no normalization.
  none('none');

  const PhononLanguage(this.code);

  final String code;

  static PhononLanguage fromCode(String code) => values.firstWhere(
        (l) => l.code == code,
        orElse: () =>
            throw ArgumentError.value(code, 'code', 'Unknown language'),
      );

  /// The languages of [model], from the codes its config lists.
  static List<PhononLanguage> of(PhononModel model) => [
        for (final code in model.languages)
          if (values.any((l) => l.code == code)) fromCode(code),
      ];
}
