import 'dart:ffi';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import 'bindings.dart';
import 'phonon_language.dart';
import 'tts_result.dart';

/// A failure reported by the Phonon runtime.
class PhononException implements Exception {
  PhononException(this.message);

  /// The runtime's own description of what went wrong.
  final String message;

  @override
  String toString() => 'PhononException: $message';
}

/// Synchronous access to one loaded Phonon model.
///
/// Every call blocks until it is done, and a handle speaks one utterance at a
/// time, so use it from a background isolate (which [PhononTTS] does for
/// you) and from one thread at a time.
///
/// ```dart
/// final engine = await Isolate.run(() => PhononEngine.load(
///   modelDir,
///   language: PhononLanguage.french,
/// ));
/// final audio = engine.speak('Bonjour !').audio;
/// ```
class PhononEngine {
  PhononEngine._(this._h, this._b);

  /// Loads the model folder [modelDir].
  ///
  /// On Android and Linux it is a checkpoint folder (`config.json`,
  /// `tokenizer.json`, `model.q8.gguf`, voices). On iOS and macOS it is a
  /// Core ML bundle, and [computeUnit] picks the Neural Engine or the CPU.
  ///
  /// [threads] sets the CPU thread count, which must be chosen before the
  /// first model is loaded in the process; it has no effect afterwards.
  static PhononEngine load(
    String modelDir, {
    required PhononLanguage language,
    PhononComputeUnit computeUnit = PhononComputeUnit.neuralEngine,
    int? threads,
  }) {
    final b = PttsBindings.instance;
    if (threads != null) b.setenv('RAYON_NUM_THREADS', '$threads');
    final h = b.newHandle(modelDir, computeUnit, language.code);
    if (h == nullptr) throw PhononException(b.lastError(null));
    return PhononEngine._(h, b);
  }

  final Pointer<Void> _h;
  final PttsBindings _b;
  bool _disposed = false;

  bool get isDisposed => _disposed;

  /// Sample rate of the audio in Hz (24000).
  static const int sampleRate = 24000;

  /// The voices the model can speak in.
  List<String> get voices => _checkDisposed(() => _b.voices(_h));

  /// The language codes the model was trained for.
  List<String> get languages => _checkDisposed(() => _b.languages(_h));

  /// The voice spoken in when none is set.
  String get defaultVoice => voices.first;

  /// Speaks in [voice], one of [voices], from the next utterance on.
  void setVoice(String voice) => _checkDisposed(() {
        if (!_b.setVoice(_h, voice)) throw PhononException(_b.lastError(_h));
      });

  /// Adds the voice file at [path] under [name], replacing a voice of that
  /// name. The file can come from the voice catalog or Gradium Studio; one
  /// made for another model is refused. Not supported on Core ML bundles, nor
  /// by the v0.8.4 runtime this plugin ships (it throws [UnsupportedError]).
  void addVoice(String name, String path) => _checkDisposed(() {
        if (!_b.addVoice(_h, name, path)) {
          throw UnsupportedError('This build of the runtime cannot add voices');
        }
      });

  /// Normalizes text as [language] from the next utterance on, with no reload.
  void setLanguage(PhononLanguage language) => _checkDisposed(() {
        if (!_b.setLanguage(_h, language.code)) {
          throw PhononException(_b.lastError(_h));
        }
      });

  /// Samples at [temperature] from the next utterance on: higher varies more,
  /// 0 removes the randomness.
  void setTemperature(double temperature) => _checkDisposed(() {
        if (!_b.setTemperature(_h, temperature)) {
          throw PhononException(_b.lastError(_h));
        }
      });

  /// Seeds the sampling until it is set again: on the same device and model,
  /// the same seed gives the same audio.
  void setSeed(int seed) => _checkDisposed(() => _b.setSeed(_h, seed));

  /// Speaks [text], calling [onAudio] with each chunk of samples as it is
  /// generated, on the calling thread. The whole utterance is over when this
  /// returns; return `false` from [onAudio] to stop early.
  ///
  /// [onAudio] must not call back into this engine.
  GenerationStats speak(
    String text, {
    required bool Function(Float32List chunk) onAudio,
  }) {
    return _checkDisposed(() {
      final callable = NativeCallable<PttsFrameFnNative>.isolateLocal((
        Pointer<Float> pcm,
        int n,
        Pointer<Void> _,
      ) {
        final chunk = Float32List.fromList(pcm.asTypedList(n));
        return onAudio(chunk);
      }, exceptionalReturn: false);
      final out = calloc<PttsResultStruct>();
      try {
        final ok = _b.speak(_h, text, callable.nativeFunction, nullptr, out);
        if (!ok) throw PhononException(_b.lastError(_h));
        return GenerationStats(
          firstAudioMs: out.ref.ttfaMs,
          totalMs: out.ref.totalMs,
          frames: out.ref.frames,
          samples: out.ref.samples,
        );
      } finally {
        callable.close();
        calloc.free(out);
      }
    });
  }

  /// Synthesizes [text] into a whole [TTSResult], with its [GenerationStats].
  ({TTSResult audio, GenerationStats stats}) synthesize(String text) {
    final chunks = <Float32List>[];
    final stats = speak(text, onAudio: (chunk) {
      chunks.add(chunk);
      return true;
    });
    return (audio: _join(chunks), stats: stats);
  }

  /// Frees the model.
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _b.free(_h);
  }

  T _checkDisposed<T>(T Function() call) {
    if (_disposed) throw StateError('PhononEngine has been disposed');
    return call();
  }

  static TTSResult _join(List<Float32List> chunks) {
    final total = chunks.fold(0, (n, c) => n + c.length);
    final audio = Float32List(total);
    var offset = 0;
    for (final chunk in chunks) {
      audio.setRange(offset, offset + chunk.length, chunk);
      offset += chunk.length;
    }
    return TTSResult(audioData: audio, sampleRate: sampleRate);
  }
}
