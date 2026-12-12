## Unreleased

* `PhononModel.french40m` (`gradium/phonon-40m-fr`, pinned and hashed) and
  `PhononModel.all`.
* `PhononVoice.byId`, to pick a voice by its catalog id.
* `scripts/export_coreml.sh`: works with a local checkpoint on macOS's bash
  3.2, resolves relative paths (checkpoint, output, `--voices`) against the
  caller's folder, and prints asset paths relative to the app.
* Example: a voice comparison page with time to first audio per line, and
  `test/voice_compare_live_test.dart` to write one WAV per voice.

## 0.1.0

Initial release. Unpublished.

* On-device text-to-speech with the Phonon runtime 0.8.4, through `dart:ffi`.
* `PhononTTS`: model in a background isolate, `synthesize`, `synthesizeStream`,
  `stop`, voices, language, temperature and seed.
* `PhononEngine`: the synchronous layer, for use in your own isolate.
* `PhononModelManager`: pinned, SHA-256-checked downloads from Hugging Face
  (with an access token for gated models), bundled checkpoints, and installation
  of a bundled Core ML bundle on iOS and macOS.
* `TTSAudioPlayer` on top of `audioplayers`.
* Android (arm64-v8a, x86_64), iOS and macOS (arm64). Linux is wired up but
  ships no binary.
* Voice catalog (`gradium/phonon-voices`, pinned and hashed): `PhononVoice`,
  `PhononTTS.addVoice`, `PhononModelManager.installVoice`, `deleteVoice`,
  `installedVoices`.
* `initialize()` speaks in a voice of its language, and downloads one from the
  catalog on Android and Linux when the checkpoint has none.
* `phonon-40m-multilingual` is pinned to its files' SHA-256.
