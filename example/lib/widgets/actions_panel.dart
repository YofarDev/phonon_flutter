import 'package:material_ui/material_ui.dart';

import '../demo_controller.dart';

/// Cache button, progress, status, stats and errors.
class ActionsPanel extends StatelessWidget {
  const ActionsPanel({super.key, required this.controller});

  final DemoController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              key: const Key('delete-cache'),
              onPressed: c.busy ? null : c.deleteCache,
              icon: const Icon(Icons.delete_outline),
              label: Text(DemoController.apple
                  ? 'Delete installed bundles'
                  : 'Delete ${c.model.id} cache'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (c.busy) LinearProgressIndicator(value: c.progress),
        const SizedBox(height: 8),
        Text(c.status, key: const Key('status')),
        if (c.stats != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(c.stats.toString(), key: const Key('stats')),
          ),
        if (c.error != null)
          Card(
            color: theme.colorScheme.errorContainer,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: SelectableText(c.error!, key: const Key('error')),
            ),
          ),
      ],
    );
  }
}
