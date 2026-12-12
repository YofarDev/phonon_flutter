import 'dart:typed_data';

/// A chunk of synthesized speech, or a whole utterance.
///
/// The samples are mono, at [sampleRate] (24 kHz for Phonon), in the range
/// -1.0 to 1.0.
class TTSResult {
  const TTSResult({required this.audioData, required this.sampleRate});

  /// The audio samples.
  final Float32List audioData;

  /// Samples per second.
  final int sampleRate;

  /// Length of the audio in seconds.
  double get duration => audioData.length / sampleRate;

  /// Converts the audio to 16-bit PCM WAV bytes, to save or play elsewhere.
  Uint8List toWavBytes() {
    const channels = 1;
    const bytesPerSample = 2;
    final dataSize = audioData.length * bytesPerSample;

    final buffer = ByteData(44 + dataSize);
    var offset = 0;

    void tag(String ascii) {
      for (final byte in ascii.codeUnits) {
        buffer.setUint8(offset++, byte);
      }
    }

    // RIFF header
    tag('RIFF');
    buffer.setUint32(offset, 36 + dataSize, Endian.little);
    offset += 4;
    tag('WAVE');

    // fmt chunk
    tag('fmt ');
    buffer.setUint32(offset, 16, Endian.little);
    offset += 4;
    buffer.setUint16(offset, 1, Endian.little); // PCM
    offset += 2;
    buffer.setUint16(offset, channels, Endian.little);
    offset += 2;
    buffer.setUint32(offset, sampleRate, Endian.little);
    offset += 4;
    buffer.setUint32(
      offset,
      sampleRate * channels * bytesPerSample,
      Endian.little,
    );
    offset += 4;
    buffer.setUint16(offset, channels * bytesPerSample, Endian.little);
    offset += 2;
    buffer.setUint16(offset, bytesPerSample * 8, Endian.little);
    offset += 2;

    // data chunk
    tag('data');
    buffer.setUint32(offset, dataSize, Endian.little);
    offset += 4;

    // NaN / infinite samples are written as silence.
    for (var i = 0; i < audioData.length; i++) {
      final value = audioData[i];
      final sample = value.isFinite
          ? (value.clamp(-1.0, 1.0) * 32767).round()
          : 0;
      buffer.setInt16(offset + i * 2, sample, Endian.little);
    }

    return buffer.buffer.asUint8List();
  }

  @override
  String toString() =>
      'TTSResult(duration: ${duration.toStringAsFixed(2)}s, '
      'sampleRate: ${sampleRate}Hz, samples: ${audioData.length})';
}

/// How long an utterance took to generate.
class GenerationStats {
  const GenerationStats({
    required this.firstAudioMs,
    required this.totalMs,
    required this.frames,
    required this.samples,
  });

  const GenerationStats.empty()
    : firstAudioMs = 0,
      totalMs = 0,
      frames = 0,
      samples = 0;

  /// Milliseconds from the call to the first audio.
  final double firstAudioMs;

  /// Milliseconds from the call to the last audio.
  final double totalMs;

  /// 80 ms audio frames generated.
  final int frames;

  /// Samples delivered.
  final int samples;

  /// Seconds of audio generated per second spent generating, for audio of
  /// [audioDuration] seconds. Higher is faster than real time.
  double realtimeFactor(double audioDuration) =>
      totalMs > 0 ? audioDuration / (totalMs / 1000) : 0;

  @override
  String toString() =>
      'GenerationStats(firstAudio: ${firstAudioMs.toStringAsFixed(0)} ms, '
      'total: ${totalMs.toStringAsFixed(0)} ms, frames: $frames)';
}
