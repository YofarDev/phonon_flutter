/// `dart:ffi` bindings to the Phonon runtime (`ptts.h` of
/// [gradium-ai/xn-ptts](https://github.com/gradium-ai/xn-ptts)), pinned to the
/// v0.8.4 header. Only the text-to-speech half is bound.
library;

import 'dart:convert' show utf8;
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;

/// Compute unit the runtime runs the model on.
enum PhononComputeUnit {
  /// The CPU engine, which loads a checkpoint folder on every platform.
  cpu(0, 'cpu'),

  /// The Apple Neural Engine through Core ML, which loads a Core ML bundle.
  /// Apple platforms only.
  neuralEngine(2, 'neuralEngine');

  const PhononComputeUnit(this.value, this.name);

  /// `PTTS_UNIT_CPU` or `PTTS_UNIT_ANE`.
  final int value;

  final String name;
}

/// `PttsResult` of `ptts.h`.
final class PttsResultStruct extends Struct {
  @Uint32()
  external int frames;

  @IntPtr()
  external int samples;

  @Double()
  external double ttfaMs;

  @Double()
  external double totalMs;
}

typedef PttsFrameFnNative = Bool Function(
  Pointer<Float> pcm,
  IntPtr n,
  Pointer<Void> user,
);

typedef _NewNative = Pointer<Void> Function(
  Pointer<Utf8> dir,
  Uint32 unit,
  Pointer<Utf8> lang,
);
typedef _NewDart = Pointer<Void> Function(
  Pointer<Utf8> dir,
  int unit,
  Pointer<Utf8> lang,
);
typedef _SpeakNative = Bool Function(
  Pointer<Void> h,
  Pointer<Utf8> text,
  Pointer<NativeFunction<PttsFrameFnNative>> cb,
  Pointer<Void> user,
  Pointer<PttsResultStruct> out,
);
typedef _SpeakDart = bool Function(
  Pointer<Void> h,
  Pointer<Utf8> text,
  Pointer<NativeFunction<PttsFrameFnNative>> cb,
  Pointer<Void> user,
  Pointer<PttsResultStruct> out,
);
typedef _StringNative = Pointer<Utf8> Function(Pointer<Void> h);
typedef _StringDart = Pointer<Utf8> Function(Pointer<Void> h);
typedef _SetStringNative = Bool Function(Pointer<Void> h, Pointer<Utf8> value);
typedef _SetStringDart = bool Function(Pointer<Void> h, Pointer<Utf8> value);
typedef _AddVoiceNative = Bool Function(
  Pointer<Void> h,
  Pointer<Utf8> name,
  Pointer<Utf8> path,
);
typedef _AddVoiceDart = bool Function(
  Pointer<Void> h,
  Pointer<Utf8> name,
  Pointer<Utf8> path,
);
typedef _SetTemperatureNative = Bool Function(
    Pointer<Void> h, Float temperature);
typedef _SetTemperatureDart = bool Function(
    Pointer<Void> h, double temperature);
typedef _SetSeedNative = Void Function(Pointer<Void> h, Uint64 seed);
typedef _SetSeedDart = void Function(Pointer<Void> h, int seed);
typedef _SetEnvNative = Int32 Function(
  Pointer<Utf8> name,
  Pointer<Utf8> value,
  Int32 overwrite,
);
typedef _SetEnvDart = int Function(
  Pointer<Utf8> name,
  Pointer<Utf8> value,
  int overwrite,
);

/// The runtime's C functions, looked up once per isolate.
class PttsBindings {
  PttsBindings._(this._lib)
      : _new = _lib.lookupFunction<_NewNative, _NewDart>('ptts_new'),
        _speak = _lib.lookupFunction<_SpeakNative, _SpeakDart>('ptts_speak'),
        _voices =
            _lib.lookupFunction<_StringNative, _StringDart>('ptts_voices'),
        _setVoice = _lib.lookupFunction<_SetStringNative, _SetStringDart>(
          'ptts_set_voice',
        ),
        _setLanguage = _lib.lookupFunction<_SetStringNative, _SetStringDart>(
          'ptts_set_language',
        ),
        _languages = _lib.lookupFunction<_StringNative, _StringDart>(
          'ptts_languages',
        ),
        _setTemperature =
            _lib.lookupFunction<_SetTemperatureNative, _SetTemperatureDart>(
                'ptts_set_temperature'),
        _setSeed = _lib.lookupFunction<_SetSeedNative, _SetSeedDart>(
          'ptts_set_seed',
        ),
        _lastError = _lib.lookupFunction<_StringNative, _StringDart>(
          'ptts_last_error',
        ),
        _free = _lib.lookupFunction<
            Void Function(Pointer<Void>),
            void Function(
              Pointer<Void>,
            )>('ptts_free');

  static PttsBindings? _instance;

  /// The bindings of this isolate, loading the runtime on first use.
  static PttsBindings get instance => _instance ??= PttsBindings._(_open());

  /// A library to use instead of the bundled one, for tests. Must be set
  /// before [instance] is first read in the current isolate.
  @visibleForTesting
  static DynamicLibrary? overrideLibrary;

  static DynamicLibrary _open() {
    final override = overrideLibrary;
    if (override != null) return override;
    if (Platform.isAndroid || Platform.isLinux) {
      return DynamicLibrary.open('libptts_ffi.so');
    }
    // On iOS and macOS the runtime is a dynamic library (PhononCore.framework,
    // libPhononCore.dylib) that the app links and loads at launch: dlsym
    // finds its exported symbols.
    if (Platform.isIOS || Platform.isMacOS) return DynamicLibrary.process();
    throw UnsupportedError(
      'Phonon has no runtime for ${Platform.operatingSystem}',
    );
  }

  final DynamicLibrary _lib;
  final _NewDart _new;
  final _SpeakDart _speak;
  final _StringDart _voices;
  final _SetStringDart _setVoice;
  final _SetStringDart _setLanguage;
  final _StringDart _languages;
  final _SetTemperatureDart _setTemperature;
  final _SetSeedDart _setSeed;
  final _StringDart _lastError;
  final void Function(Pointer<Void>) _free;
  _AddVoiceDart? _addVoice;
  bool _addVoiceLookedUp = false;

  /// `ptts_add_voice`, or `null` when this build of the runtime predates it
  /// (the 0.8.4 release does).
  _AddVoiceDart? get _addVoiceFn {
    if (!_addVoiceLookedUp) {
      _addVoiceLookedUp = true;
      try {
        _addVoice = _lib.lookupFunction<_AddVoiceNative, _AddVoiceDart>(
          'ptts_add_voice',
        );
      } on ArgumentError {
        _addVoice = null;
      }
    }
    return _addVoice;
  }

  /// Sets an environment variable of the native process, with `setenv`.
  void setenv(String name, String value) {
    final setenv = DynamicLibrary.process()
        .lookupFunction<_SetEnvNative, _SetEnvDart>('setenv');
    using(
      (arena) => setenv(
        name.toNativeUtf8(allocator: arena),
        value.toNativeUtf8(allocator: arena),
        1,
      ),
    );
  }

  /// Loads the model in [dir]; `nullptr` on failure, then [lastError] says
  /// why.
  Pointer<Void> newHandle(String dir, PhononComputeUnit unit, String lang) =>
      using(
        (arena) => _new(
          dir.toNativeUtf8(allocator: arena),
          unit.value,
          lang.toNativeUtf8(allocator: arena),
        ),
      );

  bool speak(
    Pointer<Void> h,
    String text,
    Pointer<NativeFunction<PttsFrameFnNative>> cb,
    Pointer<Void> user,
    Pointer<PttsResultStruct> out,
  ) =>
      using(
        (arena) => _speak(
          h,
          text.toNativeUtf8(allocator: arena),
          cb,
          user,
          out,
        ),
      );

  /// The voices, copied out of the NUL-separated list the runtime lends.
  List<String> voices(Pointer<Void> h) => nulListToStrings(_voices(h));

  bool setVoice(Pointer<Void> h, String name) =>
      using((arena) => _setVoice(h, name.toNativeUtf8(allocator: arena)));

  /// Adds a voice file; `false` when unsupported by this build.
  bool addVoice(Pointer<Void> h, String name, String path) {
    final add = _addVoiceFn;
    if (add == null) return false;
    return using(
      (arena) => add(
        h,
        name.toNativeUtf8(allocator: arena),
        path.toNativeUtf8(allocator: arena),
      ),
    );
  }

  bool setLanguage(Pointer<Void> h, String lang) =>
      using((arena) => _setLanguage(h, lang.toNativeUtf8(allocator: arena)));

  List<String> languages(Pointer<Void> h) => nulListToStrings(_languages(h));

  bool setTemperature(Pointer<Void> h, double temperature) =>
      _setTemperature(h, temperature);

  void setSeed(Pointer<Void> h, int seed) => _setSeed(h, seed);

  /// Why the last call on [h] failed; pass `null` after a failed [newHandle].
  String lastError(Pointer<Void>? h) {
    final ptr = _lastError(h ?? nullptr);
    return ptr == nullptr ? 'unknown error' : ptr.toDartString();
  }

  void free(Pointer<Void> h) => _free(h);

  /// Splits a NUL-separated list ending in a second NUL, as `ptts_voices`
  /// and `ptts_languages` return.
  static List<String> nulListToStrings(Pointer<Utf8> ptr) {
    if (ptr == nullptr) return const [];
    final bytes = ptr.cast<Uint8>();
    final list = <String>[];
    var start = 0;
    while (true) {
      var end = start;
      while (bytes[end] != 0) {
        end++;
      }
      if (end == start) break;
      list.add(utf8.decode((bytes + start).asTypedList(end - start)));
      start = end + 1;
    }
    return list;
  }
}
