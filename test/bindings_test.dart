import 'dart:ffi';

import 'package:ffi/ffi.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phonon_flutter/src/bindings.dart';

void main() {
  group('PttsBindings.nulListToStrings', () {
    test('splits a NUL-separated list ending in a double NUL', () {
      final ptr = 'Easton\x00Alba\x00'.toNativeUtf8();
      try {
        expect(PttsBindings.nulListToStrings(ptr), ['Easton', 'Alba']);
      } finally {
        malloc.free(ptr);
      }
    });

    test('keeps multi-byte names whole', () {
      const names = 'Renée\x00Zoë\x00Ünal\x00';
      final ptr = names.toNativeUtf8();
      try {
        expect(PttsBindings.nulListToStrings(ptr), ['Renée', 'Zoë', 'Ünal']);
      } finally {
        malloc.free(ptr);
      }
    });

    test('reads an empty list and a null pointer', () {
      final ptr = '\x00'.toNativeUtf8();
      try {
        expect(PttsBindings.nulListToStrings(ptr), isEmpty);
      } finally {
        malloc.free(ptr);
      }
      expect(PttsBindings.nulListToStrings(nullptr), isEmpty);
    });
  });

  group('PhononComputeUnit', () {
    test('matches the PTTS_UNIT_ constants', () {
      expect(PhononComputeUnit.cpu.value, 0);
      expect(PhononComputeUnit.neuralEngine.value, 2);
    });
  });
}
