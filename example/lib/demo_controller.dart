import 'dart:async';
import 'dart:convert' show json;
import 'dart:io' show Platform;
import 'dart:math';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart' show PlayerState;
import 'package:flutter/services.dart' show AssetManifest, rootBundle;
import 'package:logger/logger.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phonon_flutter/phonon_flutter.dart';

final Logger _log = Logger(printer: SimplePrinter());

/// Result line of the last synthesis.
class SynthesisStats {
  const SynthesisStats({
    required this.firstAudioMs,
    required this.generatedMs,
    required this.untilSoundMs,
    required this.audioSeconds,
    required this.model,
    required this.voice,
  });

  /// From the call to the first chunk of audio, as the runtime measures it.
  final double firstAudioMs;

  /// Time to generate the whole utterance.
  final double generatedMs;

  /// From the tap on Speak to the start of playback.
  final int untilSoundMs;

  final double audioSeconds;
  final PhononModel model;
  final String voice;

  double get realTimeFactor =>
      audioSeconds == 0 ? 0 : (generatedMs / 1000) / audioSeconds;

  @override
  String toString() =>
      'First audio ${firstAudioMs.toStringAsFixed(0)} ms | '
      'sound after $untilSoundMs ms | '
      'generated ${generatedMs.toStringAsFixed(0)} ms | '
      'audio ${audioSeconds.toStringAsFixed(2)} s | '
      'RTF ${realTimeFactor.toStringAsFixed(3)} | ${model.id}, $voice';
}

/// State and actions of the demo. One loaded model at a time: changing the
/// model or the compute unit frees it, and the next Speak loads the new one.
class DemoController extends ChangeNotifier {
  DemoController() {
    _playerSub = _player.playerStateStream.listen((state) {
      _playing = state == PlayerState.playing;
      notifyListeners();
    });
    _applyLanguageDefaults();
    unawaited(refreshAvailable());
  }

  /// iOS and macOS load a Core ML bundle from the app's assets; the other
  /// platforms download a checkpoint.
  static final bool apple = Platform.isIOS || Platform.isMacOS;

  /// Asset folder of each model's Core ML bundle, on iOS and macOS.
  static const Map<String, String> coreMLAssetDirs = {
    'phonon-40m-multilingual': 'assets/phonon_coreml',
    'phonon-40m-fr': 'assets/phonon_coreml_fr',
  };

  // Selection.
  PhononModel _model = PhononModel.french40m;
  PhononLanguage _language = PhononLanguage.french;
  String? _voice;

  // Settings.
  double? _temperature; // null: the model's own
  bool fixedSeed = false;
  int seed = 42;
  bool streaming = true;
  PhononComputeUnit _computeUnit =
      apple ? PhononComputeUnit.neuralEngine : PhononComputeUnit.cpu;

  final TextEditingController textController = TextEditingController();
  final TextEditingController tokenController = TextEditingController(
    text: const String.fromEnvironment('HF_TOKEN'),
  );

  PhononTTS? _tts;

  /// What [_tts] was loaded with, to know when to load again.
  (PhononModel, PhononComputeUnit)? _loadedWith;
  final TTSAudioPlayer _player = TTSAudioPlayer();
  StreamSubscription<PlayerState>? _playerSub;
  bool _disposed = false;
  bool _cancelRequested = false;

  /// Models this platform can load: bundled on iOS and macOS, all elsewhere.
  Set<String> _available = {};

  /// Voice names of each bundled Core ML bundle, from its bundle.json.
  Map<String, List<String>> _bundleVoices = {};
  Set<String> _downloaded = {};
  bool _busy = false;
  bool _playing = false;
  String _status = 'Pick a model and press Speak.';
  double? _progress;
  String? _error;
  SynthesisStats? _stats;

  PhononModel get model => _model;
  PhononLanguage get language => _language;
  String? get voice => _voice;
  double? get temperature => _temperature;
  PhononComputeUnit get computeUnit => _computeUnit;
  Set<String> get available => _available;
  Set<String> get downloaded => _downloaded;
  bool get busy => _busy;
  bool get playing => _playing;
  String get status => _status;
  double? get progress => _progress;
  String? get error => _error;
  SynthesisStats? get stats => _stats;
  bool get loaded => _tts != null;

  /// Whether the next download needs an access token.
  bool get needsToken => !apple && _model.gated;

  /// Every catalog voice of the language, female and male (and, for
  /// English, the character voices).
  List<PhononVoice> get voices => PhononVoice.inLanguage(_language.code);

  /// Whether [voice] can speak with the selected model: on iOS and macOS only
  /// the voices exported into its Core ML bundle; elsewhere any catalog
  /// voice, downloaded on first use.
  bool canSpeak(PhononVoice voice) =>
      !apple || (_bundleVoices[_model.id]?.contains(voice.name) ?? false);

  /// Whether [voice] is in the loaded model, or must be downloaded first.
  bool isInstalled(PhononVoice voice) =>
      _tts?.voices.contains(voice.name) ?? false;

  /// The models that speak the selected language.
  List<PhononModel> get modelsForLanguage =>
      PhononModel.forLanguage(_language.code);

  /// Whether [model] can load here: always on Android, on iOS and macOS when
  /// its Core ML bundle is in the app's assets.
  bool isAvailable(PhononModel model) => _available.contains(model.id);

  void _applyLanguageDefaults() {
    textController.text = sampleFor(_language);
    final speakable = voices.where(canSpeak).map((v) => v.name).toList();
    if (!speakable.contains(_voice)) _voice = speakable.firstOrNull;
  }

  /// The model to use for [language]: its own 40m model when it can load
  /// here, else any model of the language that can.
  PhononModel _preferredModel(PhononLanguage language) {
    final models = PhononModel.forLanguage(language.code);
    final usable = models.where(isAvailable).toList();
    final own = usable.where((m) => m.languages.length == 1 && m.id.contains('40m'));
    return own.firstOrNull ?? usable.firstOrNull ?? models.last;
  }

  /// A few lines of a TV quiz host: a number, a proper noun, an exclamation
  /// and some sarcasm.
  static String sampleFor(PhononLanguage language) => switch (language) {
        PhononLanguage.french =>
          'Question numéro 7, pour 500 points : en quelle année Napoléon '
              'Bonaparte a-t-il été sacré empereur ?\n'
              "Et c'est la bonne réponse ! Bravo, pour une fois.",
        PhononLanguage.german =>
          'Frage Nummer 7, für 500 Punkte: In welchem Jahr wurde Napoleon '
              'Bonaparte zum Kaiser gekrönt?\n'
              'Und das ist die richtige Antwort! Bravo, ausnahmsweise.',
        PhononLanguage.spanish =>
          'Pregunta número 7, por 500 puntos: ¿en qué año fue coronado '
              'emperador Napoleón Bonaparte?\n'
              '¡Y es la respuesta correcta! Bravo, por una vez.',
        PhononLanguage.portuguese =>
          'Pergunta número 7, valendo 500 pontos: em que ano Napoleão '
              'Bonaparte foi coroado imperador?\n'
              'E essa é a resposta certa! Parabéns, pelo menos uma vez.',
        PhononLanguage.italian =>
          'Domanda numero 7, per 500 punti: in che anno Napoleone Bonaparte '
              'fu incoronato imperatore?\n'
              'Ed è la risposta giusta! Bravo, per una volta.',
        PhononLanguage.dutch =>
          'Vraag nummer 7, voor 500 punten: in welk jaar werd Napoleon '
              'Bonaparte tot keizer gekroond?\n'
              'En dat is het goede antwoord! Bravo, voor één keer.',
        PhononLanguage.polish =>
          'Pytanie numer 7, za 500 punktów: w którym roku Napoleon Bonaparte '
              'został koronowany na cesarza?\n'
              'I to jest dobra odpowiedź! Brawo, choć raz.',
        PhononLanguage.swedish =>
          'Fråga nummer 7, för 500 poäng: vilket år kröntes Napoleon '
              'Bonaparte till kejsare?\n'
              'Och det är rätt svar! Bravo, för en gångs skull.',
        PhononLanguage.norwegian =>
          'Spørsmål nummer 7, for 500 poeng: hvilket år ble Napoleon '
              'Bonaparte kronet til keiser?\n'
              'Og det er riktig svar! Bravo, for en gangs skyld.',
        PhononLanguage.finnish =>
          'Kysymys numero 7, 500 pisteestä: minä vuonna Napoleon Bonaparte '
              'kruunattiin keisariksi?\n'
              'Ja se on oikea vastaus! Bravo, kerrankin.',
        PhononLanguage.arabic =>
          'السؤال رقم 7، مقابل 500 نقطة: في أي عام تُوِّج نابليون بونابرت '
              'إمبراطورًا؟\n'
              'وهذه هي الإجابة الصحيحة! أحسنت، ولو لمرة واحدة.',
        PhononLanguage.hindi =>
          'सवाल नंबर 7, 500 अंकों के लिए: नेपोलियन बोनापार्ट को किस साल सम्राट '
              'का ताज पहनाया गया?\n'
              'और यह सही जवाब है! शाबाश, कम से कम एक बार।',
        PhononLanguage.japanese =>
          '第7問、500ポイント：ナポレオン・ボナパルトが皇帝に即位したのは何年でしょう？\n'
              '正解です！今回だけは、お見事。',
        PhononLanguage.korean =>
          '7번 문제, 500점: 나폴레옹 보나파르트가 황제로 즉위한 해는 언제일까요?\n'
              '정답입니다! 이번만큼은 잘했어요.',
        _ => 'Question number 7, for 500 points: in what year was Napoleon '
            'Bonaparte crowned emperor?\nAnd that is the right answer! '
            'Well done, for once.',
      };

  void _set(void Function() change) {
    if (_disposed) return;
    change();
    notifyListeners();
  }

  // Selection changes.

  Future<void> selectModel(PhononModel model) async {
    if (_busy || model == _model || !isAvailable(model)) return;
    _model = model;
    final languages = PhononLanguage.of(model);
    if (!languages.contains(_language)) _language = languages.first;
    await _unload();
    _applyLanguageDefaults();
    _set(() {
      _stats = null;
      _error = null;
      _status = '${model.id} selected (${model.license}).';
    });
  }

  Future<void> selectLanguage(PhononLanguage language) async {
    if (_busy || language == _language) return;
    _language = language;
    if (!_model.languages.contains(language.code)) {
      // This model does not speak it: switch to one that does.
      _model = _preferredModel(language);
      await _unload();
      _stats = null;
    } else {
      await _tts?.setLanguage(language);
    }
    _applyLanguageDefaults();
    _set(() {
      _error = null;
      _status = isAvailable(_model)
          ? '${language.nativeName}: ${_model.id} (${_model.license}).'
          : '${language.nativeName}: no Core ML bundle of ${_model.id} in '
              'this app (scripts/export_coreml.sh).';
    });
  }

  void selectVoice(String name) => _set(() => _voice = name);
  void setFixedSeed(bool v) => _set(() => fixedSeed = v);
  void setStreaming(bool v) => _set(() => streaming = v);

  void setTemperature(double? v) => _set(() => _temperature = v);

  void setSeed(String text) {
    final value = int.tryParse(text);
    if (value != null) _set(() => seed = value);
  }

  Future<void> setComputeUnit(PhononComputeUnit unit) async {
    if (_busy || unit == _computeUnit) return;
    _computeUnit = unit;
    await _unload();
    _set(() => _status = 'Runs on ${unit.name} from the next Speak.');
  }

  void resetText() => _set(() => textController.text = sampleFor(_language));

  // Cache state.

  /// Which models can load here, and which are already in the cache.
  Future<void> refreshAvailable() async {
    final manager = PhononModelManager.instance;
    final available = <String>{};
    final downloaded = <String>{};
    final bundleVoices = <String, List<String>>{};
    try {
      if (apple) {
        final assets =
            (await AssetManifest.loadFromAssetBundle(rootBundle)).listAssets();
        for (final entry in coreMLAssetDirs.entries) {
          if (assets.contains('${entry.value}/bundle.json')) {
            available.add(entry.key);
            downloaded.add(entry.key);
            final manifest = json.decode(await rootBundle
                .loadString('${entry.value}/bundle.json')) as Map;
            bundleVoices[entry.key] =
                List<String>.from(manifest['voices'] as List);
          }
        }
      } else {
        for (final m in PhononModel.all) {
          available.add(m.id);
          if (await manager.isDownloaded(m)) downloaded.add(m.id);
        }
      }
    } catch (e, st) {
      _log.w('Cache check failed', error: e, stackTrace: st);
    }
    _set(() {
      _available = available;
      _downloaded = downloaded;
      _bundleVoices = bundleVoices;
      if (!available.contains(_model.id) && available.isNotEmpty) {
        _model = _preferredModel(_language);
      }
      if (_voice == null || !voices.any((v) => v.name == _voice && canSpeak(v))) {
        _applyLanguageDefaults();
      }
    });
  }

  // Actions.

  Future<void> _unload() async {
    final tts = _tts;
    _tts = null;
    _loadedWith = null;
    await tts?.dispose();
  }

  Future<PhononTTS> _ensureLoaded() async {
    final current = _tts;
    if (current != null && _loadedWith == (_model, _computeUnit)) {
      return current;
    }
    await _unload();
    if (!isAvailable(_model)) {
      throw StateError('${_model.id} has no Core ML bundle in this app: '
          'export one with scripts/export_coreml.sh into '
          'assets/ and list it in coreMLAssetDirs.');
    }
    final manager = PhononModelManager.instance;
    final watch = Stopwatch()..start();
    final String dir;
    if (apple) {
      _set(() => _status = 'Installing the Core ML bundle...');
      dir = await manager.coreMLPath(assetDir: coreMLAssetDirs[_model.id]!);
    } else {
      final token = tokenController.text.trim();
      dir = await manager.checkpointPath(
        _model,
        token: token.isEmpty ? null : token,
        onProgress: (completed, total, file, fileProgress) => _set(() {
          _progress = fileProgress;
          _status = 'Downloading (${completed + 1}/$total) $file '
              '${(fileProgress * 100).round()}%';
        }),
      );
    }
    _set(() {
      _progress = null;
      _status = 'Loading ${_model.id} (the first load on a device compiles '
          'it, which takes a few seconds)...';
    });
    final tts = PhononTTS(computeUnit: _computeUnit);
    await tts.initialize(modelDir: dir, language: _language);
    _tts = tts;
    _loadedWith = (_model, _computeUnit);
    _log.i('Loaded ${_model.id} in ${watch.elapsedMilliseconds} ms');
    _set(() {
      final names = voices.map((v) => v.name).toList();
      if (!names.contains(_voice)) _voice = tts.voice ?? names.firstOrNull;
      _status = 'Loaded ${_model.id} in ${watch.elapsedMilliseconds} ms.';
    });
    return tts;
  }

  /// Runs [action] with the busy flag, shows errors in the UI.
  Future<void> _run(String label, Future<void> Function() action) async {
    if (_busy) return;
    _set(() {
      _busy = true;
      _error = null;
      _progress = null;
    });
    try {
      await action();
    } catch (e, st) {
      _log.e('$label failed', error: e, stackTrace: st);
      _set(() {
        _error = '$label failed: $e';
        _status = 'Error.';
      });
    } finally {
      _set(() {
        _busy = false;
        _progress = null;
      });
      unawaited(refreshAvailable());
    }
  }

  /// Loads the model if needed, applies the settings and speaks the text.
  Future<void> speak() => _run('Synthesis', () async {
        final text = textController.text.trim();
        if (text.isEmpty) return;
        final tapped = Stopwatch()..start();
        await _player.stop();
        final tts = await _ensureLoaded();
        await _applySettings(tts);
        // Count from here: loading is a one-off, not part of the wait.
        tapped.reset();
        _set(() => _status = 'Synthesizing...');
        _cancelRequested = false;
        if (streaming) {
          await _speakStreaming(tts, text, tapped);
        } else {
          final result = await tts.synthesize(text);
          _finish(tts, result.duration, tapped.elapsedMilliseconds);
          await _player.play(result);
        }
      });

  Future<void> _applySettings(PhononTTS tts) async {
    final voice = _voice;
    if (voice != null) {
      final entry = PhononVoice.byName(voice);
      if (!tts.voices.contains(voice) && entry != null && !apple) {
        _set(() => _status = 'Downloading the voice $voice...');
        await tts.addVoice(entry,
            onProgress: (p) => _set(() => _progress = p));
        _set(() => _progress = null);
      } else {
        await tts.setVoice(voice);
      }
    }
    if (tts.language != _language) await tts.setLanguage(_language);
    final temperature = _temperature;
    if (temperature != null) await tts.setTemperature(temperature);
    await tts.setSeed(fixedSeed ? seed : Random().nextInt(1 << 31));
  }

  /// Plays the audio while it is generated. [TTSAudioPlayer] plays whole
  /// buffers, so the first second plays as soon as it exists, and each time
  /// a piece ends whatever was generated meanwhile plays next.
  Future<void> _speakStreaming(
      PhononTTS tts, String text, Stopwatch tapped) async {
    final pending = <Float32List>[];
    var pendingSamples = 0;
    var total = 0.0;
    int? untilSound;
    var generating = true;
    final firstPiece = PhononTTS.sampleRate; // one second
    var playback = Future<void>.value();
    var playingNow = false;

    void playPending() {
      if (playingNow || pending.isEmpty || _cancelRequested) return;
      if (generating && untilSound == null && pendingSamples < firstPiece) {
        return;
      }
      final piece = Float32List(pendingSamples);
      var offset = 0;
      for (final c in pending) {
        piece.setRange(offset, offset + c.length, c);
        offset += c.length;
      }
      pending.clear();
      pendingSamples = 0;
      untilSound ??= tapped.elapsedMilliseconds;
      playingNow = true;
      playback = playback.then((_) async {
        await _playAndWait(
            TTSResult(audioData: piece, sampleRate: PhononTTS.sampleRate));
        playingNow = false;
        playPending();
      });
    }

    await for (final chunk in tts.synthesizeStream(text)) {
      if (_cancelRequested) break;
      pending.add(chunk.audioData);
      pendingSamples += chunk.audioData.length;
      total += chunk.duration;
      playPending();
    }
    generating = false;
    playPending();
    _finish(tts, total, untilSound ?? tapped.elapsedMilliseconds);
    // Wait until every piece has played, the last ones queued on the way.
    while (!_cancelRequested && (playingNow || pending.isNotEmpty)) {
      await playback;
    }
  }

  Future<void> _playAndWait(TTSResult piece) async {
    final done = Completer<void>();
    final sub = _player.playerStateStream.listen((s) {
      if ((s == PlayerState.completed || s == PlayerState.stopped) &&
          !done.isCompleted) {
        done.complete();
      }
    });
    try {
      await _player.play(piece);
      await done.future.timeout(
        Duration(milliseconds: (piece.duration * 1000).round() + 5000),
        onTimeout: () {},
      );
    } finally {
      await sub.cancel();
    }
  }

  void _finish(PhononTTS tts, double audioSeconds, int untilSoundMs) {
    final s = tts.lastStats;
    _log.i('Synthesized ${audioSeconds.toStringAsFixed(2)} s, $s');
    _set(() {
      _stats = SynthesisStats(
        firstAudioMs: s.firstAudioMs,
        generatedMs: s.totalMs,
        untilSoundMs: untilSoundMs,
        audioSeconds: audioSeconds,
        model: _model,
        voice: tts.voice ?? '-',
      );
      _status = 'Playing...';
    });
  }

  Future<void> stop() async {
    _cancelRequested = true;
    _tts?.stop();
    await _player.stop();
  }

  Future<void> deleteCache() => _run('Delete cache', () async {
        final model = _model;
        await _unload(); // free the model before deleting its files
        final manager = PhononModelManager.instance;
        final freed = apple
            ? await manager.deleteCoreMLBundles()
            : await manager.deleteCheckpoint(model);
        _set(() => _status = apple
            ? 'Deleted the installed Core ML bundles: '
                '${(freed / 1e6).toStringAsFixed(1)} MB freed.'
            : 'Deleted the ${model.id} cache: '
                '${(freed / 1e6).toStringAsFixed(1)} MB freed.');
      });

  @override
  void dispose() {
    _disposed = true;
    _playerSub?.cancel();
    textController.dispose();
    tokenController.dispose();
    _player.dispose();
    _tts?.dispose();
    super.dispose();
  }
}
