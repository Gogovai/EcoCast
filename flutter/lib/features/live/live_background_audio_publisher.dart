import 'dart:async';
import 'dart:developer' show log;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meta/meta.dart' show immutable;

/// Interface for publishing background audio into a LiveKit room.
abstract class BackgroundAudioPublisher {
  /// Starts publishing [url] into the room.
  /// Returns false if no compatible audio mixer is available.
  Future<bool> startPlaying(
    String url, {
    double volume = 1.0,
    bool loop = true,
  });

  /// Stops playing background audio.
  Future<void> stopPlaying();

  /// Sets the playback volume (0.0 to 1.0).
  Future<void> setVolume(double volume);

  /// Pauses playback.
  Future<void> pause();

  /// Resumes playback.
  Future<void> resume();

  /// Whether the background audio publisher is currently active.
  bool get isPlaying;

  /// Current playback volume.
  double get volume;

  /// Whether playback is currently paused.
  bool get isPaused;

  /// Stream of playback state changes.
  Stream<BackgroundAudioState> get stateStream;

  void dispose();
}

/// Current state of background audio playback.
@immutable
class BackgroundAudioState {
  const BackgroundAudioState({
    this.isPlaying = false,
    this.volume = 1.0,
    this.isPaused = false,
    this.error,
  });

  final bool isPlaying;
  final double volume;
  final bool isPaused;
  final String? error;

  BackgroundAudioState copyWith({
    bool? isPlaying,
    double? volume,
    bool? isPaused,
    String? error,
    bool clearError = false,
  }) {
    return BackgroundAudioState(
      isPlaying: isPlaying ?? this.isPlaying,
      volume: volume ?? this.volume,
      isPaused: isPaused ?? this.isPaused,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

/// Placeholder until a client-side LiveKit audio mixer is available.
class LocalBackgroundAudioPublisher implements BackgroundAudioPublisher {
  LocalBackgroundAudioPublisher();

  final _controller = StreamController<BackgroundAudioState>.broadcast();
  bool _disposed = false;

  double _volume = 1.0;
  bool _isPaused = false;
  bool _isPlaying = false;

  @override
  bool get isPlaying => _isPlaying;

  @override
  double get volume => _volume;

  @override
  bool get isPaused => _isPaused;

  @override
  Stream<BackgroundAudioState> get stateStream => _controller.stream;

  @override
  Future<bool> startPlaying(
    String url, {
    double volume = 1.0,
    bool loop = true,
  }) async {
    _isPlaying = false;
    _isPaused = false;
    _volume = volume.clamp(0.0, 1.0);
    _emitState(error: 'Local background audio publishing is unavailable.');
    log(
      '[bg_audio_publisher] Local publishing is unavailable; no track was started.',
      name: 'bg_audio',
    );
    return false;
  }

  @override
  Future<void> stopPlaying() async {
    _isPlaying = false;
    _emitState();
  }

  @override
  Future<void> setVolume(double volume) async {
    _volume = volume.clamp(0.0, 1.0);
    _emitState();
  }

  @override
  Future<void> pause() async {
    if (_isPlaying && !_isPaused) {
      _isPaused = true;
      _emitState();
    }
  }

  @override
  Future<void> resume() async {
    if (_isPlaying && _isPaused) {
      _isPaused = false;
      _emitState();
    }
  }

  @override
  void dispose() {
    if (!_disposed) {
      _disposed = true;
      unawaited(stopPlaying());
      _controller.close();
    }
  }

  void _emitState({String? error}) {
    if (!_disposed && !_controller.isClosed) {
      _controller.add(
        BackgroundAudioState(
          isPlaying: _isPlaying,
          volume: _volume,
          isPaused: _isPaused,
          error: error,
        ),
      );
    }
  }
}

/// Provider for the background audio publisher.
final backgroundAudioPublisherProvider = Provider<BackgroundAudioPublisher>((
  _,
) {
  // Room-wide background audio is controlled by the server-side publisher.
  // This client stub must not claim local-only state as a published track.
  return LocalBackgroundAudioPublisher();
});
