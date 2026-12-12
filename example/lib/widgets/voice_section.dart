import 'package:material_ui/material_ui.dart';
import 'package:phonon_flutter/phonon_flutter.dart';

import '../demo_controller.dart';

/// Every voice of the selected language, by group: female, male, and the
/// English character voices.
class VoiceSection extends StatelessWidget {
  const VoiceSection({super.key, required this.controller});

  final DemoController controller;

  static const _groups = [
    ('female', 'Female', Icons.female),
    ('male', 'Male', Icons.male),
    (null, 'Characters', Icons.theater_comedy_outlined),
  ];

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final theme = Theme.of(context);
    final voices = c.voices;
    final speakable = voices.where(c.canSpeak).length;
    // Locales matter where a language has several (en-us and en-gb, ...).
    final locales = {
      for (final v in voices)
        if (v.locale != 'characters') v.locale,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Voice', style: theme.textTheme.titleMedium),
        const SizedBox(height: 4),
        Text(
          DemoController.apple
              ? '$speakable of ${voices.length} voices are in this model\'s '
                  'Core ML bundle: the others need a bundle exported with '
                  'them (export_coreml.sh --voices).'
              : 'All ${voices.length} catalog voices. One not installed yet '
                  '(cloud icon) is downloaded on first use, about 250 KB.',
          style: theme.textTheme.bodySmall,
        ),
        for (final (gender, label, icon) in _groups)
          if (voices.any((v) => v.gender == gender)) ...[
            const SizedBox(height: 12),
            Text(
              '$label (${voices.where((v) => v.gender == gender).length})',
              style: theme.textTheme.labelLarge,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final v in voices)
                  if (v.gender == gender)
                    _chip(c, v, icon, showLocale: locales.length > 1),
              ],
            ),
          ],
      ],
    );
  }

  Widget _chip(DemoController c, PhononVoice v, IconData icon,
      {required bool showLocale}) {
    final cloud = !DemoController.apple && c.loaded && !c.isInstalled(v);
    final usable = c.canSpeak(v);
    return Tooltip(
      message: '${v.locale}: ${v.description}',
      child: ChoiceChip(
        key: Key('voice-${v.name}'),
        avatar: Icon(cloud ? Icons.cloud_download_outlined : icon, size: 18),
        label: Text(showLocale && v.locale != 'characters'
            ? '${v.name} · ${v.locale.split('-').last.toUpperCase()}'
            : v.name),
        selected: v.name == c.voice,
        onSelected: c.busy || !usable ? null : (_) => c.selectVoice(v.name),
      ),
    );
  }
}
