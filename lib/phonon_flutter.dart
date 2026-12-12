/// On-device text-to-speech with [Phonon](https://github.com/gradium-ai/xn-ptts).
///
/// ```dart
/// final dir = await PhononModelManager.instance.resolveDir(
///   PhononModel.multilingual40m,
///   token: accessToken, // gated model
/// );
/// final tts = PhononTTS();
/// await tts.initialize(modelDir: dir, language: PhononLanguage.french);
/// final result = await tts.synthesize('Bonjour tout le monde !');
/// ```
library;

export 'src/bindings.dart' show PhononComputeUnit;
export 'src/model_manager.dart'
    show
        DownloadProgressCallback,
        PhononCorruptDownloadException,
        PhononModelManager;
export 'src/phonon_engine.dart' show PhononEngine, PhononException;
export 'src/phonon_language.dart' show PhononLanguage;
export 'src/phonon_model.dart' show PhononModel, PhononModelFile;
export 'src/phonon_voice.dart';
export 'src/phonon_voice_catalog.g.dart' show phononVoiceCatalog;
export 'src/phonon_tts.dart' show PhononTTS;
export 'src/tts_audio_player.dart';
export 'src/tts_result.dart' show GenerationStats, TTSResult;
