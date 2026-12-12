import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:phonon_flutter/phonon_flutter.dart';

/// Lines typical of a TV quiz host: a question with a number and a proper
/// noun, an exclamation, and two sarcastic remarks.
const quizLines = [
  'Question numéro 7, pour 500 points : en quelle année Napoléon Bonaparte '
      'a-t-il été sacré empereur ?',
  "Et c'est la bonne réponse ! Incroyable, vous êtes en finale !",
  'Bravo, pour une fois.',
  'Quelle horreur ! Même mon chat aurait trouvé.',
];

/// The six French male voices of the catalog, by id.
const frenchMaleVoiceIds = [
  'Tek4tJXiX6_yvXq7', // Augustin
  'aXMVwiUhITMrwPzd', // Arnaud
  'YKeBw3OV1RgpdhLh', // Jules
  'rqqeErpASHVQXHDd', // Baptiste
  'LIv4NaG8ay4Mhqtd', // Lucien
  'biuhvu17TxVKOcyy', // Marius
];

/// A model to compare the voices on, and where its files come from.
class _Source {
  const _Source(this.label, this.model, this.coreMLAssetDir);

  final String label;
  final PhononModel model;

  /// Core ML bundle in the app's assets (iOS, macOS).
  final String coreMLAssetDir;
}

const _sources = [
  _Source('phonon-40m-fr', PhononModel.french40m, 'assets/phonon_coreml_fr'),
  _Source('phonon-40m-multilingual', PhononModel.multilingual40m,
      'assets/phonon_coreml'),
];

/// One timed utterance.
class _Take {
  const _Take(this.firstAudioMs, this.generatedMs, this.untilPlayMs,
      this.audioSeconds);

  /// From the call to the first chunk of audio, as the runtime measures it.
  final double firstAudioMs;

  /// Time to generate the whole utterance.
  final double generatedMs;

  /// From the tap to the start of playback. [TTSAudioPlayer] plays whole
  /// results, so this waits for the whole utterance.
  final int untilPlayMs;
  final double audioSeconds;

  double get realtimeFactor => generatedMs / 1000 / audioSeconds;
}

/// Plays the quiz lines in each of the six French male voices and shows the
/// time to first audio of each take.
class VoiceComparePage extends StatefulWidget {
  const VoiceComparePage({super.key});

  @override
  State<VoiceComparePage> createState() => _VoiceComparePageState();
}

class _VoiceComparePageState extends State<VoiceComparePage> {
  final _player = TTSAudioPlayer();
  final _token = TextEditingController(
    text: const String.fromEnvironment('HF_TOKEN'),
  );
  PhononTTS? _tts;
  _Source _source = _sources.first;
  String _status = 'Charge un modèle pour commencer.';
  bool _busy = false;

  /// Last take per voice name and line index.
  final Map<(String, int), _Take> _takes = {};

  static final bool _apple = Platform.isIOS || Platform.isMacOS;

  List<PhononVoice> get _voices => [
        for (final id in frenchMaleVoiceIds) PhononVoice.byId(id)!,
      ];

  @override
  void dispose() {
    _tts?.dispose();
    _player.dispose();
    _token.dispose();
    super.dispose();
  }

  void _setStatus(String status) {
    if (mounted) setState(() => _status = status);
  }

  Future<void> _load() async {
    setState(() {
      _busy = true;
      _takes.clear();
    });
    await _tts?.dispose();
    _tts = null;
    final watch = Stopwatch()..start();
    try {
      final manager = PhononModelManager.instance;
      final String dir;
      if (_apple) {
        _setStatus('Installation du bundle Core ML...');
        dir = await manager.coreMLPath(assetDir: _source.coreMLAssetDir);
      } else {
        final token = _token.text.trim();
        dir = await manager.checkpointPath(
          _source.model,
          token: token.isEmpty ? null : token,
          onProgress: (done, total, file, p) =>
              _setStatus('Téléchargement de $file : ${(p * 100).round()} %'),
        );
        // On the CPU engine the voices are files of the checkpoint folder.
        for (final voice in _voices) {
          _setStatus('Téléchargement de la voix ${voice.name}...');
          await manager.installVoice(voice, _source.model);
        }
      }
      final installMs = watch.elapsedMilliseconds;
      _setStatus('Chargement du modèle...');
      final tts = PhononTTS();
      await tts.initialize(
        modelDir: dir,
        language: PhononLanguage.french,
        voice: _voices.first.name,
        downloadVoice: false,
      );
      final missing =
          _voices.where((v) => !tts.voices.contains(v.name)).toList();
      _tts = tts;
      _setStatus(
        '${_source.label} prêt en ${watch.elapsedMilliseconds} ms '
        '(dont $installMs ms d\'installation), '
        '${tts.defaultComputeUnit.name}'
        '${missing.isEmpty ? '' : '. Voix absentes : ${missing.map((v) => v.name).join(', ')}'}',
      );
    } catch (e) {
      _setStatus('Erreur : $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _speak(PhononVoice voice, int line) async {
    final tts = _tts;
    if (tts == null || _busy) return;
    setState(() => _busy = true);
    await _player.stop();
    try {
      final watch = Stopwatch()..start();
      await tts.setVoice(voice.name);
      final result = await tts.synthesize(quizLines[line]);
      final untilPlay = watch.elapsedMilliseconds;
      final stats = tts.lastStats;
      setState(() => _takes[(voice.name, line)] = _Take(
            stats.firstAudioMs,
            stats.totalMs,
            untilPlay,
            result.duration,
          ));
      _setStatus('${voice.name}, phrase ${line + 1} : '
          '1er audio ${stats.firstAudioMs.toStringAsFixed(0)} ms, '
          'lecture après $untilPlay ms');
      await _player.play(result);
    } catch (e) {
      _setStatus('Erreur : $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Speaks every line in every voice without playing, to fill the table.
  Future<void> _measureAll() async {
    for (final voice in _voices) {
      for (var line = 0; line < quizLines.length; line++) {
        final tts = _tts;
        if (tts == null || !mounted) return;
        setState(() => _busy = true);
        try {
          final watch = Stopwatch()..start();
          await tts.setVoice(voice.name);
          final result = await tts.synthesize(quizLines[line]);
          final stats = tts.lastStats;
          setState(() => _takes[(voice.name, line)] = _Take(stats.firstAudioMs,
              stats.totalMs, watch.elapsedMilliseconds, result.duration));
        } catch (e) {
          _setStatus('Erreur : $e');
          return;
        } finally {
          if (mounted) setState(() => _busy = false);
        }
      }
    }
    _setStatus('Mesure terminée : ${_takes.length} prises.');
  }

  @override
  Widget build(BuildContext context) {
    final ready = _tts != null && !_busy;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Voix de Gégé')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          DropdownButtonFormField<_Source>(
            key: ValueKey(_source),
            initialValue: _source,
            decoration: const InputDecoration(labelText: 'Modèle'),
            items: [
              for (final source in _sources)
                DropdownMenuItem(
                  value: source,
                  child: Text('${source.label} (${source.model.license})'),
                ),
            ],
            onChanged:
                _busy ? null : (source) => setState(() => _source = source!),
          ),
          if (!_apple) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _token,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Jeton Hugging Face (modèle à accès restreint)',
              ),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              FilledButton(
                key: const Key('compare-load'),
                onPressed: _busy ? null : _load,
                child: Text(_tts == null ? 'Charger' : 'Recharger'),
              ),
              FilledButton.tonal(
                key: const Key('compare-measure'),
                onPressed: ready ? _measureAll : null,
                child: const Text('Mesurer tout'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(_status, key: const Key('compare-status')),
          const SizedBox(height: 16),
          for (var i = 0; i < quizLines.length; i++)
            Text('${i + 1}. ${quizLines[i]}', style: theme.textTheme.bodySmall),
          const SizedBox(height: 8),
          for (final (index, voice) in _voices.indexed)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${index + 1}. ${voice.name}',
                        style: theme.textTheme.titleMedium),
                    Text(voice.id, style: theme.textTheme.bodySmall),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (var line = 0; line < quizLines.length; line++)
                          _LineButton(
                            line: line,
                            take: _takes[(voice.name, line)],
                            onPressed:
                                ready ? () => _speak(voice, line) : null,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _LineButton extends StatelessWidget {
  const _LineButton({required this.line, this.take, this.onPressed});

  final int line;
  final _Take? take;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final take = this.take;
    return OutlinedButton(
      onPressed: onPressed,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('▶ Phrase ${line + 1}'),
          if (take != null)
            Text(
              '1er audio ${take.firstAudioMs.toStringAsFixed(0)} ms\n'
              'lecture ${take.untilPlayMs} ms · '
              'RTF ${take.realtimeFactor.toStringAsFixed(3)}',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelSmall,
            ),
        ],
      ),
    );
  }
}
