import 'package:material_ui/material_ui.dart';
import 'package:phonon_flutter/phonon_flutter.dart';

import '../demo_controller.dart';

/// Temperature, seed, streaming, and the "Advanced" expansion.
class SettingsSection extends StatelessWidget {
  const SettingsSection({super.key, required this.controller});

  final DemoController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final temperature = c.temperature;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: _LabeledSlider(
                label: temperature == null
                    ? 'Temperature: model default'
                    : 'Temperature ${temperature.toStringAsFixed(2)}',
                value: temperature ?? 0.3,
                min: 0,
                max: 1.5,
                divisions: 30,
                onChanged: c.setTemperature,
              ),
            ),
            IconButton(
              tooltip: "Back to the model's temperature",
              icon: const Icon(Icons.restart_alt),
              onPressed:
                  temperature == null ? null : () => c.setTemperature(null),
            ),
          ],
        ),
        SwitchListTile(
          key: const Key('streaming'),
          contentPadding: EdgeInsets.zero,
          title: const Text('Streaming playback'),
          subtitle: const Text(
            'Starts playing once the first second is generated. The player '
            'is not gapless: a short gap can be heard where pieces join.',
          ),
          value: c.streaming,
          onChanged: c.setStreaming,
        ),
        Card(
          margin: EdgeInsets.zero,
          child: ExpansionTile(
            key: const Key('advanced'),
            title: const Text('Advanced'),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Fixed seed'),
                subtitle: const Text(
                  'Same seed, same audio. Off: a new take every time.',
                ),
                value: c.fixedSeed,
                onChanged: c.setFixedSeed,
              ),
              if (c.fixedSeed)
                TextFormField(
                  key: const Key('seed'),
                  initialValue: '${c.seed}',
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Seed'),
                  onChanged: c.setSeed,
                ),
              if (DemoController.apple) ...[
                const SizedBox(height: 12),
                Text('Core ML (reloads the model)',
                    style: Theme.of(context).textTheme.labelLarge),
                const SizedBox(height: 8),
                SegmentedButton<PhononComputeUnit>(
                  key: const Key('compute-unit'),
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(
                      value: PhononComputeUnit.neuralEngine,
                      label: Text('Neural Engine'),
                    ),
                    ButtonSegment(
                      value: PhononComputeUnit.cpu,
                      label: Text('CPU'),
                    ),
                  ],
                  selected: {c.computeUnit},
                  onSelectionChanged:
                      c.busy ? null : (s) => c.setComputeUnit(s.first),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _LabeledSlider extends StatelessWidget {
  const _LabeledSlider({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.onChanged,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final ValueChanged<double>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(label),
        ),
        Slider(
          value: value,
          min: min,
          max: max,
          divisions: divisions,
          onChanged: onChanged,
        ),
      ],
    );
  }
}
