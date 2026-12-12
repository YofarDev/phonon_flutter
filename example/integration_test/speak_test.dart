// Drives the example on a device or desktop: speak (which loads the model),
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

    // The first bundled (or downloadable) model is selected; its voices of
    // the selected language show as chips.
    expect(find.byKey(const Key('model')), findsOneWidget);

    // No streaming, so the status settles on the whole utterance.
    await tester.tap(find.byKey(const Key('streaming')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('speak')));
    final spoken = await waitForStatus(
        tester, (s) => s == 'Playing...' || s == 'Error.');
    expect(spoken, 'Playing...', reason: 'synthesis failed');
    final stats =
        tester.widget<Text>(find.byKey(const Key('stats'))).data ?? '';
    expect(stats, contains('First audio'));

    // Let the page dispose (it stops the player) before the test ends.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}
