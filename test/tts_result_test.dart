import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:phonon_flutter/phonon_flutter.dart';

void main() {
  group('TTSResult', () {
    test('computes its duration from the sample count', () {
      final result = TTSResult(
        audioData: Float32List(24000),
        sampleRate: 24000,
      );
      expect(result.duration, 1);
    });

    test('writes a 16-bit mono PCM WAV header', () {
      final result = TTSResult(
        audioData: Float32List.fromList([0, 0.5, -0.5, 1, -1]),
        sampleRate: 24000,
      );
      final wav = result.toWavBytes();
      final header = ByteData.sublistView(wav);

      expect(String.fromCharCodes(wav, 0, 4), 'RIFF');
      expect(header.getUint32(4, Endian.little), 36 + 10);
      expect(String.fromCharCodes(wav, 8, 12), 'WAVE');
      expect(header.getUint16(20, Endian.little), 1); // PCM
      expect(header.getUint16(22, Endian.little), 1); // mono
      expect(header.getUint32(24, Endian.little), 24000);
      expect(header.getUint32(28, Endian.little), 48000); // byte rate
      expect(header.getUint16(34, Endian.little), 16); // bits
      expect(String.fromCharCodes(wav, 36, 40), 'data');
      expect(header.getUint32(40, Endian.little), 10);
      expect(wav, hasLength(54));
      expect(header.getInt16(44, Endian.little), 0);
      expect(header.getInt16(46, Endian.little), 16384);
      expect(header.getInt16(48, Endian.little), -16384);
      expect(header.getInt16(50, Endian.little), 32767);
      expect(header.getInt16(52, Endian.little), -32767);
    });

    test('writes non-finite samples as silence and clamps the rest', () {
      final result = TTSResult(
        audioData: Float32List.fromList([double.nan, double.infinity, 2, -2]),
        sampleRate: 24000,
      );
      final header = ByteData.sublistView(result.toWavBytes());
      expect(header.getInt16(44, Endian.little), 0);
      expect(header.getInt16(46, Endian.little), 0);
      expect(header.getInt16(48, Endian.little), 32767);
      expect(header.getInt16(50, Endian.little), -32767);
    });
  });

  group('GenerationStats', () {
    test('computes the realtime factor', () {
      const stats = GenerationStats(
        firstAudioMs: 40,
        totalMs: 500,
        frames: 30,
        samples: 57600,
      );
      expect(stats.realtimeFactor(2.4), closeTo(4.8, 1e-9));
    });

    test('has no realtime factor with no time spent', () {
      expect(const GenerationStats.empty().realtimeFactor(1), 0);
    });
  });
}
