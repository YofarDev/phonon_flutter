import 'package:material_ui/material_ui.dart';
import 'package:phonon_flutter/phonon_flutter.dart';

import '../demo_controller.dart';

/// Language chips, then the models of that language, their license and the
/// access token.
class ModelSection extends StatelessWidget {
  const ModelSection({super.key, required this.controller});

  final DemoController controller;

  static String _short(PhononModel m) => m.id.replaceFirst('phonon-', '');

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final theme = Theme.of(context);
    final heading = theme.textTheme.titleMedium;
    final models = c.modelsForLanguage;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Language', style: heading),
        const SizedBox(height: 4),
        Text(
          'Also how numbers, dates and symbols are read: pick the language '
          'of the text.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final lang in PhononLanguage.values)
              if (lang != PhononLanguage.none)
                ChoiceChip(
                  key: Key('lang-${lang.code}'),
                  avatar: PhononModel.forLanguage(lang.code).any(c.isAvailable)
                      ? null
                      : const Icon(Icons.block, size: 16),
                  label: Text(lang.nativeName),
                  tooltip: '${lang.name} (${lang.code}), '
                      '${PhononVoice.inLanguage(lang.code).length} voices',
                  selected: lang == c.language,
                  onSelected: c.busy ? null : (_) => c.selectLanguage(lang),
                ),
          ],
        ),
        const SizedBox(height: 16),
        Text('Model', style: heading),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SegmentedButton<PhononModel>(
            key: const Key('model'),
            showSelectedIcon: false,
            segments: [
              for (final m in models)
                ButtonSegment(
                  value: m,
                  label: Text(_short(m)),
                  enabled: c.isAvailable(m),
                  icon: c.downloaded.contains(m.id)
                      ? const Icon(Icons.check_circle, size: 18)
                      : null,
                ),
            ],
            selected: {c.model},
            onSelectionChanged:
                c.busy ? null : (s) => c.selectModel(s.first),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          c.isAvailable(c.model)
              ? '${c.model.languages.length == 1 ? 'One language' : '${c.model.languages.length} languages'}, '
                  '${DemoController.apple ? 'Core ML bundle from the app assets' : '${(c.model.bytes / 1e6).toStringAsFixed(0)} MB download'}. '
                  'License ${c.model.license}'
                  '${c.model.license.contains('NC') ? ': no commercial use' : ''}.'
              : 'No Core ML bundle of ${c.model.id} in this app. iOS and '
                  'macOS need one per model: export it with '
                  'scripts/export_coreml.sh and add it to the assets.',
          key: const Key('model-info'),
        ),
        if (c.needsToken && !c.downloaded.contains(c.model.id)) ...[
          const SizedBox(height: 12),
          TextField(
            key: const Key('token'),
            controller: c.tokenController,
            obscureText: true,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              labelText: 'Hugging Face token',
              helperText: 'Gated model: accept its terms on Hugging Face, '
                  'or pass --dart-define=HF_TOKEN=...',
            ),
          ),
        ],
      ],
    );
  }
}
