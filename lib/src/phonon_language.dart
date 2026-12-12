import 'phonon_model.dart';

/// A language a Phonon model speaks.
///
/// The code selects how the runtime normalizes text before synthesis (numbers,
/// dates, currency, symbols), so pick the language the text is written in.
enum PhononLanguage {
  english('en', 'English'),
  french('fr', 'Français'),
  german('de', 'Deutsch'),
  spanish('es', 'Español'),
  portuguese('pt', 'Português'),
  italian('it', 'Italiano'),
  dutch('nl', 'Nederlands'),
  polish('pl', 'Polski'),
  swedish('sv', 'Svenska'),
  norwegian('no', 'Norsk'),
  finnish('fi', 'Suomi'),
  arabic('ar', 'العربية'),
  hindi('hi', 'हिन्दी'),
  japanese('ja', '日本語'),
  korean('ko', '한국어'),

  /// Reads the text as written, with no normalization.
  none('none', 'None');

  const PhononLanguage(this.code, this.nativeName);

  final String code;

  /// The language's name in that language (`Français`, `Deutsch`, ...).
  final String nativeName;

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
