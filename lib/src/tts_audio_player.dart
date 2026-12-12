import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path_provider/path_provider.dart';

import 'tts_result.dart';

/// Plays [TTSResult]s with the `audioplayers` package.
///
/// ```dart
/// final player = TTSAudioPlayer();
/// final result = await tts.synthesize('Hello!');
/// await player.play(result);
/// // ...
/// await player.dispose();
/// ```
class TTSAudioPlayer {
  final AudioPlayer _player = AudioPlayer();
  bool _isDisposed = false;

  /// Plays a result. Replaces any audio already playing.
  Future<void> play(TTSResult result) async {
    _checkDisposed();
    // audioplayers writes in-memory bytes to the temporary directory, which
    // may not exist yet (a fresh macOS sandbox).
    if (!kIsWeb) await (await getTemporaryDirectory()).create(recursive: true);
    await _player.play(BytesSource(result.toWavBytes(), mimeType: 'audio/wav'));
  }

  /// Stops playback and returns to the beginning.
  Future<void> stop() async {
    if (_isDisposed) return;
    await _player.stop();
  }

  Future<void> pause() async {
    if (_isDisposed) return;
    await _player.pause();
  }

  Future<void> resume() async {
    if (_isDisposed) return;
    await _player.resume();
  }

  PlayerState get playerState => _player.state;

  bool get isPlaying => _player.state == PlayerState.playing;

  /// Emits the player state whenever it changes.
  Stream<PlayerState> get playerStateStream => _player.onPlayerStateChanged;

  /// Releases the player. Safe to call more than once.
  void dispose() {
    if (_isDisposed) return;
    _isDisposed = true;
    _player.dispose();
  }

  void _checkDisposed() {
    if (_isDisposed) throw StateError('TTSAudioPlayer has been disposed');
  }
}
