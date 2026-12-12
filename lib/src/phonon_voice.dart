import 'phonon_voice_catalog.g.dart';

/// A voice of the Phonon voice catalog.
///
/// A voice is a small speaker embedding (about 250 KB) that gives the model
/// its timbre and accent. A model reads any language it was trained for, but
/// only sounds native in the language of its voice: pair a French text with a
/// voice whose [language] is `fr`.
///
/// The catalog is `gradium/phonon-voices` on Hugging Face (Apache-2.0).
class PhononVoice {
  const PhononVoice({
    required this.id,
    required this.name,
    required this.language,
    required this.locale,
    required this.gender,
    required this.description,
    required this.bytes,
    required this.sha256,
  });

  /// The catalog's ID, and the name of its file (`<id>.safetensors`).
  final String id;

  /// What the runtime lists the voice as once it is installed.
  final String name;

  /// Language code the voice speaks natively (`en`, `fr`, ...).
  final String language;

  /// Locale (`fr-fr`, `en-gb`, ...), or `characters` for the English
  /// character voices.
  final String locale;

  /// `female` or `male`; `null` for character voices.
  final String? gender;

  /// The catalog's description of the voice.
  final String description;

  /// Size of the voice file in bytes.
  final int bytes;

  /// SHA-256 of the voice file.
  final String sha256;

  /// Path of the file inside the catalog repository.
  String get path => 'voices/$id.safetensors';

  /// Every voice of the catalog whose language is [language].
  static List<PhononVoice> inLanguage(String language) => [
        for (final voice in phononVoiceCatalog)
          if (voice.language == language) voice,
      ];

  /// The voice with this catalog [id] (`Tek4tJXiX6_yvXq7`), or `null`.
  static PhononVoice? byId(String id) {
    for (final voice in phononVoiceCatalog) {
      if (voice.id == id) return voice;
    }
    return null;
  }

  /// The voice with this [name], or `null`.
  static PhononVoice? byName(String name) {
    for (final voice in phononVoiceCatalog) {
      if (voice.name == name) return voice;
    }
    return null;
  }

  @override
  bool operator ==(Object other) => other is PhononVoice && other.id == id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() => 'PhononVoice($name, $locale)';
}
