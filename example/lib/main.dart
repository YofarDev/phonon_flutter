import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:material_ui/material_ui.dart';

import 'self_check.dart';
import 'voice_compare_page.dart';
import 'package:phonon_flutter/phonon_flutter.dart';

void main() {
  if (const bool.fromEnvironment('PHONON_SELF_CHECK')) {
    // Debug builds only: loads the bundled model, speaks, writes the outcome
    // next to the app's support folder and exits. See self_check.dart.
    runSelfCheck();
    return;
  }
  runApp(const PhononDemoApp());
}

class PhononDemoApp extends StatelessWidget {
  const PhononDemoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Phonon demo',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: Colors.teal, useMaterial3: true),
      // --dart-define=PHONON_PAGE=voices opens the voice comparison first.
      home: const String.fromEnvironment('PHONON_PAGE') == 'voices'
          ? const VoiceComparePage()
          : const DemoPage(),
    );
  }
}

/// Speaks with a Phonon model: pick one, load it, type, play.
class DemoPage extends StatefulWidget {
  const DemoPage({super.key});

  @override
  State<DemoPage> createState() => _DemoPageState();
}

class _DemoPageState extends State<DemoPage> {
  final _tts = PhononTTS();
  final _player = TTSAudioPlayer();
  final _text = TextEditingController(
    text: 'Speech can start playing right away.',
  );
  final _token = TextEditingController(
    text: const String.fromEnvironment('HF_TOKEN'),
  );

  // iOS and macOS load a Core ML bundle from the app's assets; the token is
  // for downloading a gated checkpoint on Android and Linux.
  static final bool _downloadsCheckpoint =
      defaultTargetPlatform != TargetPlatform.iOS &&
          defaultTargetPlatform != TargetPlatform.macOS;

  PhononModel _model = PhononModel.multilingual40m;
  PhononLanguage _language = PhononLanguage.english;
  String? _voice;
  String _status = 'Load a model to start.';
  bool _busy = false;

  @override
  void dispose() {
    _tts.dispose();
    _player.dispose();
    _text.dispose();
    _token.dispose();
    super.dispose();
  }

  List<PhononModel> get _models => const [
        PhononModel.multilingual40m,
        PhononModel.english31m,
      ];

  void _setStatus(String status) {
    if (mounted) setState(() => _status = status);
  }

  Future<void> _load() async {
    if (_tts.isInitialized) await _tts.dispose();
    setState(() => _busy = true);
    final sw = Stopwatch()..start();
    try {
      final token = _token.text.trim();
      final dir = await PhononModelManager.instance.resolveDir(
        _model,
        token: token.isEmpty ? null : token,
        onProgress: (done, total, file, progress) =>
            _setStatus('Downloading $file: ${(progress * 100).round()}%'),
      );
      _setStatus('Loading ${_model.id}...');
      await _tts.initialize(modelDir: dir, language: _language);
      _setStatus(
        'Loaded in ${(sw.elapsedMilliseconds / 1000).toStringAsFixed(1)} s, '
        '${_tts.voices.length} voices.',
      );
      setState(() => _voice = _tts.voice);
    } catch (e) {
      _setStatus(e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Downloads a catalog voice and switches to it. On iOS and macOS the
  /// voices come with the exported Core ML bundle instead.
  Future<void> _addVoice(PhononVoice voice) async {
    setState(() => _busy = true);
    try {
      _setStatus('Adding ${voice.name}...');
      await _tts.addVoice(
        voice,
        onProgress: (p) =>
            _setStatus('Downloading ${voice.name}: ${(p * 100).round()}%'),
      );
      setState(() => _voice = voice.name);
      _setStatus('Speaking in ${voice.name} (${voice.locale}).');
    } catch (e) {
      _setStatus(e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _speak() async {
    if (!_tts.isInitialized || _busy) return;
    await _player.stop();
    setState(() {
      _busy = true;
      _status = 'Generating...';
    });
    try {
      final result = await _tts.synthesize(_text.text);
      final stats = _tts.lastStats;
      _setStatus(
        '${result.duration.toStringAsFixed(2)} s of audio in '
        '${(stats.totalMs / 1000).toStringAsFixed(2)} s '
        '(first audio ${stats.firstAudioMs.toStringAsFixed(0)} ms)',
      );
      await _player.play(result);
    } catch (e) {
      _setStatus(e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ready = _tts.isInitialized && !_busy;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Phonon TTS'),
        actions: [
          IconButton(
            key: const Key('open-voice-compare'),
            tooltip: 'Compare the French male voices',
            icon: const Icon(Icons.record_voice_over),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const VoiceComparePage()),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          DropdownButtonFormField<PhononModel>(
            key: ValueKey(_model),
            initialValue: _model,
            decoration: const InputDecoration(labelText: 'Model'),
            items: [
              for (final model in _models)
                DropdownMenuItem(
                  value: model,
                  child: Text('${model.id} (${model.license})'),
                ),
            ],
            onChanged: _busy
                ? null
                : (model) => setState(() {
                      _model = model!;
                      _language = PhononLanguage.of(model).first;
                    }),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<PhononLanguage>(
            key: ValueKey(_language),
            initialValue: _language,
            decoration: const InputDecoration(labelText: 'Language'),
            items: [
              for (final language in PhononLanguage.of(_model))
                DropdownMenuItem(value: language, child: Text(language.code)),
            ],
            onChanged: _busy
                ? null
                : (language) async {
                    setState(() => _language = language!);
                    if (_tts.isInitialized) await _tts.setLanguage(_language);
                  },
          ),
          if (_tts.isInitialized) ...[
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              key: const Key('voice'),
              initialValue: _voice,
              decoration: const InputDecoration(labelText: 'Voice'),
              items: [
                for (final voice in _tts.voices)
                  DropdownMenuItem(value: voice, child: Text(voice)),
              ],
              onChanged: _busy
                  ? null
                  : (voice) async {
                      setState(() => _voice = voice);
                      await _tts.setVoice(voice!);
                    },
            ),
            const SizedBox(height: 12),
            if (_downloadsCheckpoint)
              DropdownButtonFormField<String>(
                key: const Key('catalog-voice'),
                initialValue: _busy || !_tts.isInitialized ? null : '',
                decoration: InputDecoration(
                  labelText: 'Add a voice',
                  helperText: 'From the catalog, in a language of the model. '
                      'A voice carries the accent: pick one of the language '
                      'you speak.',
                ),
                items: [
                  const DropdownMenuItem(value: '', child: Text('...')),
                  for (final voice in phononVoiceCatalog)
                    if (_model.languages.contains(voice.language) &&
                        !_tts.voices.contains(voice.name))
                      DropdownMenuItem(
                        value: voice.id,
                        child: Text(
                          '${voice.name} (${voice.locale}${voice.gender == null ? '' : ', ${voice.gender}'})',
                        ),
                      ),
                ],
                onChanged: _busy || !_tts.isInitialized
                    ? null
                    : (id) async {
                        if (id == null || id.isEmpty) return;
                        await _addVoice(
                          phononVoiceCatalog.firstWhere((v) => v.id == id),
                        );
                      },
              )
            else
              Text(
                'Voices come with the exported Core ML bundle: '
                'scripts/fetch_voices.py, then export_coreml.sh --voices.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
          ],
          if (_model.gated && _downloadsCheckpoint) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _token,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Hugging Face token',
                helperText: 'Gated model: pass --dart-define=HF_TOKEN=...',
              ),
            ),
          ],
          const SizedBox(height: 12),
          TextField(
            controller: _text,
            maxLines: 3,
            decoration: const InputDecoration(labelText: 'Text'),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              FilledButton(
                onPressed: _busy ? null : _load,
                child: Text(_tts.isInitialized ? 'Reload' : 'Load'),
              ),
              FilledButton.tonal(
                onPressed: ready ? _speak : null,
                child: const Text('Speak'),
              ),
              OutlinedButton(
                onPressed: _busy
                    ? () {
                        _tts.stop();
                        _player.stop();
                      }
                    : null,
                child: const Text('Stop'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(_status, key: const Key('status')),
        ],
      ),
    );
  }
}
