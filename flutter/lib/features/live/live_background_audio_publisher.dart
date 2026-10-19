import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meta/meta.dart' show immutable;

/// Interface for background audio playback state.
/// Room music must use the host's server-side LiveKit publisher.
abstract class BackgroundAudioPublisher {
  /// Starts room audio at [url], returning true only after playback starts.
  Future<bool> startPlaying(String url, {double volume = 1.0, bool loop = true});

  /// Stops playing background audio.
  Future<void> stopPlaying();

  /// Sets the playback volume (0.0 to 1.0).
  Future<void> setVolume(double volume);

  /// Pauses playback.
  Future<void> pause();

  /// Resumes playback.
  Future<void> resume();

  /// Whether background audio is currently playing.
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

/// Unavailable fallback: this client-side interface cannot publish room audio.
class UnavailableBackgroundAudioPublisher implements BackgroundAudioPublisher {
  UnavailableBackgroundAudioPublisher();

  final _controller = StreamController<BackgroundAudioState>.broadcast();
  bool _disposed = false;
  BackgroundAudioState _state = const BackgroundAudioState();

  @override
  bool get isPlaying => _state.isPlaying;

  @override
  double get volume => _state.volume;

  @override
  bool get isPaused => _state.isPaused;

  @override
  Stream<BackgroundAudioState> get stateStream => _controller.stream;

  @override
  Future<bool> startPlaying(
    String url, {
    double volume = 1.0,
    bool loop = true,
  }) async {
    _emitState(
      _state.copyWith(
        isPlaying: false,
        isPaused: false,
        error: 'Room music must be started through the host audio controls.',
      ),
    );
    return false;
  }

  @override
  Future<void> stopPlaying() async {
    _emitState(_state.copyWith(isPlaying: false, isPaused: false));
  }

  @override
  Future<void> setVolume(double volume) async {
    _emitState(_state.copyWith(volume: volume.clamp(0.0, 1.0)));
  }

  @override
  Future<void> pause() async {
    _emitState(_state.copyWith(isPlaying: false, isPaused: false));
  }

  @override
  Future<void> resume() async {
    _emitState(
      _state.copyWith(
        isPlaying: false,
        isPaused: false,
        error: 'Room music must be started through the host audio controls.',
      ),
    );
  }

  @override
  void dispose() {
    if (!_disposed) {
      _disposed = true;
      _controller.close();
    }
  }

  void _emitState(BackgroundAudioState next) {
    if (!_disposed && !_controller.isClosed) {
      _state = next;
      _controller.add(_state);
    }
  }
}

/// Provider for the background audio publisher.
final backgroundAudioPublisherProvider = Provider<BackgroundAudioPublisher>((_) {
  return UnavailableBackgroundAudioPublisher();
});
