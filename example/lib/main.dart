import 'package:material_ui/material_ui.dart';

import 'demo_page.dart';
import 'self_check.dart';
import 'voice_compare_page.dart';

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
      title: 'Phonon TTS Demo',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: Colors.teal, useMaterial3: true),
      // --dart-define=PHONON_PAGE=voices opens the voice comparison first.
      home: const String.fromEnvironment('PHONON_PAGE') == 'voices'
          ? const VoiceComparePage()
          : const DemoPage(),
    );
  }
}
