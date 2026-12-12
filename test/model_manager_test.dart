import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:phonon_flutter/phonon_flutter.dart';

void main() {
  group('PhononModelManager.gitBlobSha1', () {
    test('matches git hash-object', () async {
      final dir = await Directory.systemTemp.createTemp('phonon');
      addTearDown(() => dir.delete(recursive: true));
      final empty = File('${dir.path}/empty')..writeAsStringSync('');
      final hello = File('${dir.path}/hello')..writeAsStringSync('hello\n');
      expect(
        await PhononModelManager.gitBlobSha1(empty),
        'e69de29bb2d1d6434b8b29ae775ad8c2e48c5391',
      );
      expect(
        await PhononModelManager.gitBlobSha1(hello),
        'ce013625030ba8dba906f756967f9e9ca394464a',
      );
    });
  });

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
