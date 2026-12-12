// Drives the example on a device or desktop: load the bundled model, speak,
// and check that audio came out of the real runtime.
//
//   flutter test integration_test/speak_test.dart -d macos
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:phonon_flutter_example/main.dart' as app;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  /// Pumps until [status] shows up in the status line, or fails after 3 minutes.
  Future<String> waitForStatus(
      WidgetTester tester, bool Function(String) done) async {
    final deadline = DateTime.now().add(const Duration(minutes: 3));
    while (DateTime.now().isBefore(deadline)) {
      await tester.pump(const Duration(milliseconds: 200));
      final text =
          tester.widget<Text>(find.byKey(const Key('status'))).data ?? '';
      if (done(text)) return text;
    }
    throw TestFailure(
        'status never settled: ${tester.widget<Text>(find.byKey(const Key('status'))).data}');
  }

  testWidgets('loads the model and speaks', (tester) async {
    // A tall window, so every control is on screen for tapping.
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    app.main();
    await tester.pumpAndSettle();

    // The example bundles phonon-40m-multilingual's Core ML bundle; pick it.
    await tester.tap(find.textContaining('phonon-').first);
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('phonon-40m-multilingual').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Load'));
    final loaded = await waitForStatus(
        tester, (s) => s.startsWith('Loaded') || s.contains('Exception'));
    expect(loaded, startsWith('Loaded'), reason: 'the model did not load');
    // On iOS and macOS the voices come with the bundled Core ML bundle, on
    // Android one is downloaded. Either way a voice was picked in the
    // text's language rather than the runtime's first one.
    expect(find.byKey(const Key('voice')), findsOneWidget);

    await tester.tap(find.text('Speak'));
    final spoken =
        await waitForStatus(tester, (s) => s.contains('s of audio in'));
    expect(spoken, contains('first audio'));

    // Let the page dispose (it stops the player) before the test ends.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}
