import 'package:flutter_test/flutter_test.dart';
import 'package:phonon_flutter/phonon_flutter.dart';

void main() {
  group('PhononModelManager.runOnce', () {
    test('completes and drops the key afterwards', () async {
      final manager = PhononModelManager();
      expect(await manager.runOnce('k', () async => 'a'), 'a');
      expect(await manager.runOnce('k', () async => 'b'), 'b');
    });

    test('shares one run between concurrent callers', () async {
      final manager = PhononModelManager();
      var runs = 0;
      Future<int> task() async {
        runs++;
        await Future<void>.delayed(const Duration(milliseconds: 20));
        return runs;
      }

      final results = await Future.wait([
        manager.runOnce('k', task),
        manager.runOnce('k', task),
        manager.runOnce('k', task),
      ]);
      expect(runs, 1);
      expect(results, [1, 1, 1]);
    });

    test('does not poison the key after a failure', () async {
      final manager = PhononModelManager();
      await expectLater(
        manager.runOnce('k', () async => throw StateError('boom')),
        throwsStateError,
      );
      expect(await manager.runOnce('k', () async => 'fine'), 'fine');
    });
  });
}
