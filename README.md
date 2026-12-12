# Phonon Flutter

On-device text-to-speech for Flutter, powered by [Phonon](https://github.com/gradium-ai/xn-ptts) (gradium-ai/xn-ptts 0.8.4).

> **Note:** this is an unofficial Flutter plugin around the Phonon runtime, and it is not published yet: use it from a Git or path dependency.

## Features

- 🌍 **15 languages**: English, French, German, Spanish, Portuguese, Italian, Dutch, Polish, Swedish, Norwegian, Finnish, Arabic, Hindi, Japanese and Korean, with one 40m model each, plus `phonon-40m-multilingual` for the first five
- 📦 **Small**: a 40M-parameter model, 75 MB quantized
- ⚡ **On-device**: nothing leaves the phone, no network needed once the model is there
- 🌊 **Streaming**: audio arrives chunk by chunk while it is generated
- 🍎 **Neural Engine** on iOS and macOS (through Core ML), CPU on Android and Linux
- 🎭 **160 catalog voices** across 17 locales, downloaded one by one
- 🎛️ **Language, temperature and seed**

## Platform support

| Platform | Status | Minimum | Architectures |
| -------- | ------ | ------- | ------------- |
| Android | ✅ Tested (emulator) | API 24 | arm64-v8a, x86_64 (no 32-bit) |
| iOS | ✅ Tested (simulator) | iOS 18.0 | arm64 device, arm64 and x86_64 simulator |
| macOS | ✅ Tested | macOS 15.0 | arm64, x86_64 |
| Linux | ❌ Not yet | glibc x86_64 | `linux/` is wired up, but no prebuilt library ships, so the platform is not declared |

On Android and Linux the model runs on the CPU from a checkpoint folder. On iOS
and macOS it runs through Core ML from a bundle exported from that checkpoint.

## Quick start

```dart
import 'package:phonon_flutter/phonon_flutter.dart';

final manager = PhononModelManager.instance;
final dir = await manager.resolveDir(
  PhononModel.multilingual40m,
  token: accessToken, // this model is gated, see "Model setup"
);

final tts = PhononTTS();
await tts.initialize(modelDir: dir, language: PhononLanguage.french);

final result = await tts.synthesize('Bonjour tout le monde !');
await TTSAudioPlayer().play(result);

await tts.dispose();
```

The language picks how numbers, dates and symbols are read aloud, so use the
language the text is written in:

```dart
await tts.setLanguage(PhononLanguage.german);
await tts.setVoice(tts.voices.first);
```

### Streaming

```dart
await for (final chunk in tts.synthesizeStream('Un texte un peu long...')) {
  // 80 ms of 24 kHz mono Float32 samples, as they are generated
  await myPlayer.enqueue(chunk.audioData);
}
```

Cancelling the subscription (or calling `tts.stop()`) ends the utterance at
its next chunk. `tts.lastStats` holds the timings of the last utterance.

### Voices: the voice carries the accent

A model reads every language it was trained for, but only sounds native in the
language of its **voice**. A French text in an English voice is French words
with an English accent. The voice each model repo ships as `default` is an
English one, so pick voices from the
[voice catalog](https://huggingface.co/gradium/phonon-voices) (Apache-2.0, 160
voices): 15 French, 13 German, 25 Spanish, 12 Portuguese and 37 English.

`initialize()` does this for you: it speaks in a voice of the language you
pass, and on Android and Linux it downloads one from the catalog when the
checkpoint has none (about 250 KB; pass `downloadVoice: false` to keep the
model's own voice). If that download fails, the model still loads.

```dart
final noemie = PhononVoice.byName('Noémie')!;          // fr-fr
await tts.addVoice(noemie);                             // download, reload, switch
await tts.setLanguage(PhononLanguage.french);

for (final voice in PhononVoice.inLanguage('fr')) {
  print('${voice.name}: ${voice.description}');
}
```

[tts.voices] lists what the model has now. To pick another one:

```dart
await tts.setVoice(tts.voices.first);
```

On Android and Linux `addVoice` downloads the voice (SHA-256 checked, no token
needed) into the checkpoint and reloads the model. On iOS and macOS the
runtime reads voices only at export time, so put them in the Core ML bundle
instead. A bundle exported with `--voices` has no `default` voice: only the
voices of that folder.

```bash
scripts/fetch_voices.py build/voices fr de es pt     # named <Name>.safetensors
scripts/export_coreml.sh path/to/checkpoint path/to/your_app/assets/phonon_coreml \
  --voices build/voices
```

### Deterministic takes

```dart
await tts.setSeed(42);            // same seed, same audio (same device, same model)
await tts.setTemperature(0.8);    // higher varies more, 0 removes the randomness
```

## Models

| Model | Languages | Size | License | Access |
| ----- | --------- | ---- | ------- | ------ |
| `PhononModel.multilingual40m` | en, fr, de, es, pt | 75 MB | CC BY-NC 4.0 | gated |
| `PhononModel.english31m` | en | 65 MB | Apache-2.0 | open |
| `PhononModel.english40m`, `french40m`, `german40m`, `spanish40m`, `portuguese40m`, `italian40m`, `dutch40m`, `polish40m`, `swedish40m`, `norwegian40m`, `finnish40m`, `arabic40m`, `hindi40m`, `japanese40m`, `korean40m` | one each | 75 MB | CC BY-NC 4.0 | gated |

`PhononModel.all` lists them, and `PhononModel.forLanguage('fr')` the ones of
a language. A language's own 40m model reads it better than the multilingual
one (on the French card, Elo 2072 against 2016).

Each model is pinned to a commit and every file is checked after download:
against its SHA-256, or, for the small files of a gated repo whose terms the
catalog's author had not accepted, against the git blob SHA-1 Hugging Face
lists for it. `scripts/gen_model_catalog.py` regenerates the catalog.

### Model setup

#### Android and Linux: download (recommended)

```dart
final dir = await PhononModelManager.instance.checkpointPath(
  PhononModel.multilingual40m,
  token: accessToken,
  onProgress: (done, total, file, progress) => print('$file ${(progress * 100).round()}%'),
);
```

`phonon-40m-multilingual` is a gated model: accept its terms on
[Hugging Face](https://huggingface.co/gradium/phonon-40m-multilingual), then
download with a user's access token. Do not ship your own token in an app: have
users sign in, or host the files yourself and point `baseUrl` at your mirror
(under the model's license). `phonon-31m-en` needs no token.

To free the space later: `await manager.deleteCheckpoint(model)`.

#### Android and Linux: bundle the checkpoint

Put the four files of the model in your app's `assets/phonon/` folder and
declare them in `pubspec.yaml`. They are copied to the cache on first use, and
nothing is downloaded:

```yaml
flutter:
  assets:
    - assets/phonon/config.json
    - assets/phonon/default-voice.safetensors
    - assets/phonon/model.q8.gguf
    - assets/phonon/tokenizer.json
```

#### iOS and macOS: bundle a Core ML bundle

Apple platforms load a Core ML bundle, which has to be exported from the
checkpoint on a Mac with Rust installed. `scripts/export_coreml.sh` does it and
prints the `flutter: assets:` lines to paste into your pubspec:

```bash
# a folder holding config.json, tokenizer.json, model.q8.gguf, default-voice.safetensors
scripts/export_coreml.sh path/to/checkpoint path/to/your_app/assets/phonon_coreml
```

Add the folder to your app and list every directory, subfolders included:

```yaml
flutter:
  assets:
    - assets/phonon_coreml/
    - assets/phonon_coreml/flow-c1200.mlpackage/
    - assets/phonon_coreml/flow-c1200.mlpackage/Data/com.apple.CoreML/
    - assets/phonon_coreml/flow-c1200.mlpackage/Data/com.apple.CoreML/weights/
    # ... the same for the other .mlpackage folders, and voices/
```

Do not bundle the `.mlmodelc` folders the exporter or an earlier run leaves
beside: Core ML compiles them on the device at first load.

```dart
final dir = await PhononModelManager.instance.coreMLPath(); // installs into the cache
await tts.initialize(modelDir: dir, language: PhononLanguage.english);
```

`resolveDir()` picks the right one per platform: the Core ML bundle on iOS and
macOS, the checkpoint elsewhere.

## Platform configuration

### Android

- `minSdk 24`
- To download a model, add `<uses-permission android:name="android.permission.INTERNET"/>` to `AndroidManifest.xml`
- The runtime has no 32-bit build: keep `arm64-v8a` and `x86_64` in `abiFilters`, as this plugin already declares

### iOS

The runtime needs iOS 18 and is compiled for arm64 only.

In `ios/Podfile`:

```ruby
platform :ios, '18.0'

post_install do |installer|
  installer.pods_project.targets.each do |target|
    flutter_additional_ios_build_settings(target)
    target.build_configurations.each do |config|
      config.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = '18.0'
      config.build_settings['EXCLUDED_ARCHS[sdk=iphonesimulator*]'] = 'x86_64'
    end
  end
end
```

Set the Runner target's deployment target to 18.0, and for the simulator build
arm64 only (in Xcode: Build Settings, Archived Architectures, add
`ARCHS[sdk=iphonesimulator*] = arm64`). Intel Macs cannot run it in the
simulator then.

### macOS

The runtime needs macOS 15. Set `platform :osx, '15.0'` in `macos/Podfile`, the
deployment target of the pods and of Runner to 15.0, and add the network client
entitlement (`com.apple.security.network.client`) to download a model or play
audio.

## Demo

<p>
  <img src="https://github.com/YofarDev/phonon_flutter/blob/master/example/screen.png?raw=true" alt="Phonon Flutter demo: language, model and voice selection" width="300"/>
  <img src="https://github.com/YofarDev/phonon_flutter/blob/master/example/screen_options.png?raw=true" alt="Phonon Flutter demo: options and synthesis timings" width="300"/>
</p>

> See `example/` for a demo app with every language, model and catalog voice
> (female, male, characters), temperature, seed, compute unit, streaming
> playback and timings.

## Comparing voices

`test/voice_compare_live_test.dart` speaks the same quiz-host lines in each
voice of a model, and writes one WAV per voice (`01_Augustin.wav`, ...) and a
`timings.json` with the time to first audio and the generation time of each
line:

```bash
PHONON_TEST_DYLIB=$PWD/macos/phonon_flutter/Frameworks/PhononCore.xcframework/macos-arm64_x86_64/libPhononCore.dylib \
PHONON_TEST_MODEL_DIR=path/to/coreml/bundle \
PHONON_COMPARE_OUT=voice_samples/mac \
PHONON_COMPARE_VOICES=Augustin,Arnaud,Jules,Baptiste,Lucien,Marius \
flutter test test/voice_compare_live_test.dart
```

The example app has the same comparison on a device: the compare button in
the app bar, or `--dart-define=PHONON_PAGE=voices` to open it first.

On iOS and macOS the example loads the Core ML bundles in its assets:
`assets/phonon_coreml` (`phonon-40m-multilingual`, the 102 voices of its five
languages) and `assets/phonon_coreml_fr` (`phonon-40m-fr`, the 15 French
voices), both exported with `scripts/export_coreml.sh --voices` and
gitignored. The other languages need a bundle of their own model, added to
`DemoController.coreMLAssetDirs`. On Android every model and voice is
downloaded on first use.

## Testing

```bash
flutter test
```

The live tests load a real runtime and model when pointed at them:

```bash
PHONON_TEST_DYLIB=$PWD/macos/phonon_flutter/Frameworks/PhononCore.xcframework/macos-arm64_x86_64/libPhononCore.dylib \
PHONON_TEST_MODEL_DIR=/path/to/a/coreml/bundle \
flutter test test/phonon_engine_live_test.dart test/phonon_tts_live_test.dart
```

The example app drives the whole flow on a device or desktop, and has a headless
self-check that writes a report and quits:

```bash
cd example
flutter test integration_test/speak_test.dart -d <device>
flutter build macos --debug --dart-define=PHONON_SELF_CHECK=true
```

## Known limitations

- **`TTSAudioPlayer` plays whole results.** It wraps `audioplayers`, which has
  no chunk-by-chunk PCM playback: feed `synthesizeStream` chunks to a player
  that does to play before the utterance is done.
- **Voices cannot be added to a loaded model on iOS and macOS**: the runtime
  only gained `ptts_add_voice` after 0.8.4. They go into the Core ML bundle at
  export time.
- **The model's `default` voice is English.** It reads the other languages
  with a foreign accent; use a voice of the language.
- **First load on Android needs the network** for a voice of the language
  (unless `downloadVoice: false`).
- **Large package.** The runtime binaries weigh about 100 MB (67 MB of it the
  two iOS slices), more than pub.dev's default 100 MB package limit. Part of it
  is the runtime's speech-to-text half, which this plugin does not bind.
- **Linux is untested**, and ships without a binary: build it on Linux from
  the `v0.8.4` tag (`cargo build --release -p ptts-ffi`) and put
  `libptts_ffi.so` in `linux/lib/x64/`.
- **Long text** is split into sentences and spoken one after the other, so
  prosody does not carry across the whole text.
- **One utterance at a time**: a `PhononTTS` speaks one utterance at a time and
  queues the rest.

## Rebuilding the runtime

`scripts/build_native.sh` builds the runtime from the pinned tag with the
pinned Rust toolchain and copies it into the plugin. It runs on macOS and needs
Rust, Xcode, `cargo-ndk` and an Android NDK.

On iOS and macOS the runtime is a dynamic library in an XCFramework:
`PhononCore.framework` in `ios/phonon_flutter/Frameworks`, and
`libPhononCore.dylib` in `macos/phonon_flutter/Frameworks`
(`scripts/package_apple.sh` packages them). The plugin supports both Swift
Package Manager (`ios/phonon_flutter/Package.swift`,
`macos/phonon_flutter/Package.swift`) and CocoaPods (the podspecs), from the
same sources.

- Dynamic on purpose: an App Store archive strips the symbols of the app
  executable, and the Dart side looks the runtime's entry points up by name
  (`DynamicLibrary.process()`).
- A plain dylib on macOS: a macOS framework is made of symlinks, which pub
  turns into copies when it packs the plugin, and codesign then rejects the
  framework.

## License

The plugin code is released under the [Apache License 2.0](LICENSE). It bundles
the Phonon runtime, licensed MIT OR Apache-2.0 (see [`NOTICE`](NOTICE)).

> ⚠️ **Model weights:** `phonon-40m-multilingual` is released under
> **CC BY-NC 4.0**, which does not allow commercial use. Downloading and
> redistributing it are your responsibility; read its
> [model card](https://huggingface.co/gradium/phonon-40m-multilingual).
> Do not use it to impersonate a real person or to clone a voice without the
> speaker's consent, and tell listeners when speech is synthetic.
