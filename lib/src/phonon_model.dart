/// A file of a model's checkpoint folder on Hugging Face.
class PhononModelFile {
  const PhononModelFile(this.path, this.bytes, this.sha256);

  /// Path inside the model folder.
  final String path;

  /// Size in bytes.
  final int bytes;

  /// SHA-256 of the content, that a downloaded file is checked against. An
  /// empty string skips the check (only while a model is being added).
  final String sha256;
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
  static const PhononModel multilingual40m = PhononModel(
    id: 'phonon-40m-multilingual',
    repoId: 'gradium/phonon-40m-multilingual',
    revision: '6cd789ef4d045ecaaf164e8c49483f90f7346c48',
    languages: ['en', 'fr', 'de', 'es', 'pt'],
    license: 'CC BY-NC 4.0',
    gated: true,
    weights: 'model.q8.gguf',
    files: [
      PhononModelFile('config.json', 4674,
          'e312ab694d5ec1f79ccea520a2eeec989969ce07e9b4189ae7e9ad8e035ef82e'),
      PhononModelFile('default-voice.safetensors', 256136,
          'dc537478eaadc1a5257fcda2e3501ab81e14c111a5d95a5838f350db2afd0f1a'),
      PhononModelFile('model.q8.gguf', 74553568,
          '96fa067813244e0c6c5997b98ec2596b65ec8574b14916b48e97db056ff97e27'),
      PhononModelFile('tokenizer.json', 277749,
          'a5e8c6060bf927ed367314f21355148fdf4acff6fadb94e49c86bc7182449433'),
    ],
  );

  /// `phonon-40m-fr`: French only. It reads French better than
  /// [multilingual40m] (Elo 2072 against 2016 on the model card).
  static const PhononModel french40m = PhononModel(
    id: 'phonon-40m-fr',
    repoId: 'gradium/phonon-40m-fr',
    revision: '313e09abe39ebe470160d58b6e9adfd59a0f3e6a',
    languages: ['fr'],
    license: 'CC BY-NC 4.0',
    gated: true,
    weights: 'model.q8.gguf',
    files: [
      PhononModelFile('config.json', 4241,
          '5915619c48c42faac1c5cb3d1526d1d90a18d21422addfd10db1c811a1466bb5'),
      PhononModelFile('default-voice.safetensors', 256136,
          'a8c97074fdb4044fc8da2873bdccd8b2a64beeedab859d241d5fc11c0c400aad'),
      PhononModelFile('model.q8.gguf', 74553568,
          '5582f05aae9bd8fffcdf19782e5ca4c14a9c15c2233d9be6bd98e656762f5c97'),
      PhononModelFile('tokenizer.json', 277749,
          'a5e8c6060bf927ed367314f21355148fdf4acff6fadb94e49c86bc7182449433'),
    ],
  );

  /// `phonon-31m-en`: the smallest model, English only, Apache-2.0.
  static const PhononModel english31m = PhononModel(
    id: 'phonon-31m-en',
    repoId: 'gradium/phonon-31m-en',
    revision: '0a1604157a6c659480e779361a61f809451d0d49',
    languages: ['en'],
    license: 'Apache-2.0',
    gated: false,
    weights: 'model.q8.gguf',
    files: [
      PhononModelFile('config.json', 4634,
          'b5d0f88353638370d94035b7d73d7d6577c0554d78f8d7ecfd40490aae39ae85'),
      PhononModelFile('default-voice.safetensors', 256136,
          'dc537478eaadc1a5257fcda2e3501ab81e14c111a5d95a5838f350db2afd0f1a'),
      PhononModelFile('model.q8.gguf', 64512352,
          'a7d9aad2cd6dc66473f24a08bc6d2939030ef4d751ef82349361fbef3272dbae'),
      PhononModelFile('tokenizer.json', 277967,
          '691a00068fa7b989f2f3e5ae5daa2d1a5bb319f2d5360deafcfb19a8bb6e7936'),
    ],
  );

  /// Every model of the catalog.
  static const List<PhononModel> all = [
    multilingual40m,
    french40m,
    english31m,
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
