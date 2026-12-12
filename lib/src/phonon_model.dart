import 'phonon_model_catalog.g.dart';

/// A file of a model's checkpoint folder on Hugging Face.
class PhononModelFile {
  const PhononModelFile(
    this.path,
    this.bytes,
    this.sha256, {
    this.gitBlobSha1 = '',
  });

  /// Path inside the model folder.
  final String path;

  /// Size in bytes.
  final int bytes;

  /// SHA-256 of the content, that a downloaded file is checked against. An
  /// empty string checks [gitBlobSha1] instead, or nothing if both are empty.
  final String sha256;

  /// Git blob SHA-1 of the content (`sha1("blob <size>\0" + content)`), used
  /// when [sha256] is not known. Hugging Face lists it for every file of a
  /// gated repo, while it serves the small files' content only to accounts
  /// that accepted the terms.
  final String gitBlobSha1;
}

/// A Phonon model, as the CPU engine (Android, Linux) loads it.
///
/// iOS and macOS run the model through Core ML and need a bundle exported
/// from this checkpoint; see the plugin README.
class PhononModel {
  const PhononModel({
    required this.id,
    required this.repoId,
    required this.revision,
    required this.languages,
    required this.license,
    required this.gated,
    required this.weights,
    required this.files,
  });

  /// Short name, also the cache folder's name.
  final String id;

  /// Hugging Face repository the checkpoint is in.
  final String repoId;

  /// Commit the files are downloaded at, so an upstream update cannot change
  /// what an installed app downloads.
  final String revision;

  /// Language codes the model speaks (`en`, `fr`, ...).
  final List<String> languages;

  /// License of the weights and voices.
  final String license;

  /// Whether downloading needs a Hugging Face access token.
  final bool gated;

  /// The weights file, out of [files].
  final String weights;

  /// Every file of the checkpoint folder.
  final List<PhononModelFile> files;

  /// `phonon-40m-multilingual`: English, French, German, Spanish, Portuguese.
  static const PhononModel multilingual40m = phonon_multilingual40m;

  /// `phonon-31m-en`: the smallest model, English only, Apache-2.0 (the only
  /// one that allows commercial use).
  static const PhononModel english31m = phonon_english31m;

  /// `phonon-40m-en`: English.
  static const PhononModel english40m = phonon_english40m;

  /// `phonon-40m-fr`: French. It reads French better than [multilingual40m]
  /// (Elo 2072 against 2016 on the model card).
  static const PhononModel french40m = phonon_french40m;

  /// `phonon-40m-de`: German.
  static const PhononModel german40m = phonon_german40m;

  /// `phonon-40m-es`: Spanish.
  static const PhononModel spanish40m = phonon_spanish40m;

  /// `phonon-40m-pt`: Portuguese.
  static const PhononModel portuguese40m = phonon_portuguese40m;

  /// `phonon-40m-it`: Italian.
  static const PhononModel italian40m = phonon_italian40m;

  /// `phonon-40m-nl`: Dutch.
  static const PhononModel dutch40m = phonon_dutch40m;

  /// `phonon-40m-pl`: Polish.
  static const PhononModel polish40m = phonon_polish40m;

  /// `phonon-40m-sv`: Swedish.
  static const PhononModel swedish40m = phonon_swedish40m;

  /// `phonon-40m-no`: Norwegian.
  static const PhononModel norwegian40m = phonon_norwegian40m;

  /// `phonon-40m-fi`: Finnish.
  static const PhononModel finnish40m = phonon_finnish40m;

  /// `phonon-40m-ar`: Arabic.
  static const PhononModel arabic40m = phonon_arabic40m;

  /// `phonon-40m-hi`: Hindi.
  static const PhononModel hindi40m = phonon_hindi40m;

  /// `phonon-40m-ja`: Japanese.
  static const PhononModel japanese40m = phonon_japanese40m;

  /// `phonon-40m-ko`: Korean.
  static const PhononModel korean40m = phonon_korean40m;

  /// Every model of the catalog (`scripts/gen_model_catalog.py`).
  static const List<PhononModel> all = phononModelCatalog;

  /// The models that speak [language] (a code such as `fr`).
  static List<PhononModel> forLanguage(String language) => [
    for (final m in all)
      if (m.languages.contains(language)) m,
  ];

  /// Download size in bytes.
  int get bytes => files.fold(0, (sum, f) => sum + f.bytes);

  /// The model of [id] in the catalog, or `null`.
  static PhononModel? byId(String id) {
    for (final model in all) {
      if (model.id == id) return model;
    }
    return null;
  }

  @override
  bool operator ==(Object other) => other is PhononModel && other.id == id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() =>
      'PhononModel($id, ${(bytes / 1e6).toStringAsFixed(0)} MB)';
}
