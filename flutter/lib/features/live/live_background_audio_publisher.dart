import 'dart:async';
import 'dart:developer' show log;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meta/meta.dart' show immutable;

/// Interface for background audio playback state.
/// On web, this could be extended to publish to LiveKit.
/// On native, this tracks local playback intent which is synced via database.
abstract class BackgroundAudioPublisher {
  /// Starts playing the audio at [url] locally.
  /// On web with proper implementation, this could also publish to LiveKit.
  /// Returns true if playback started successfully.
  Future<bool> startPlaying(String url, {double volume = 1.0, bool loop = true});

  /// Stops playing background audio.
  Future<void> stopPlaying();

  /// Sets the playback volume (0.0 to 1.0).
  Future<void> setVolume(double volume);

  /// Pauses playback.
  Future<void> pause();

  /// Resumes playback.
  Future<void> resume();

  /// Whether background audio is currently playing locally.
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

/// Base implementation using just_audio for local playback.
/// This is used on all platforms for local background music.
class LocalBackgroundAudioPublisher implements BackgroundAudioPublisher {
  LocalBackgroundAudioPublisher();

  final _controller = StreamController<BackgroundAudioState>.broadcast();
  bool _disposed = false;

  // Uses the existing LiveRoomBackgroundAudio widget for actual playback
  // This class just tracks state for the control panel

  String? _currentUrl;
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
  Future<bool> startPlaying(String url, {double volume = 1.0, bool loop = true}) async {
    if (_isPlaying && _currentUrl == url) {
      await setVolume(volume);
      return true;
    }

    try {
      _volume = volume.clamp(0.0, 1.0);
      _currentUrl = url;
      _isPaused = false;
      _isPlaying = true;
      _emitState();
      log('[bg_audio_publisher] Local playback started: $url', name: 'bg_audio');
      return true;
    } catch (e, stack) {
      log('[bg_audio_publisher] Failed to start local playback: $e\n$stack', name: 'bg_audio');
      _isPlaying = false;
      _emitState(error: 'Failed to start playback: $e');
      return false;
    }
  }

  @override
  Future<void> stopPlaying() async {
    _isPlaying = false;
    _currentUrl = null;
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
      _controller.add(BackgroundAudioState(
        isPlaying: _isPlaying,
        volume: _volume,
        isPaused: _isPaused,
        error: error,
      ));
    }
  }
}

/// Provider for the background audio publisher.
final backgroundAudioPublisherProvider = Provider<BackgroundAudioPublisher>((_) {
  // TODO: On web with LiveKit SDK support, return a publishing implementation
  // For now, use local playback on all platforms
  return LocalBackgroundAudioPublisher();
});