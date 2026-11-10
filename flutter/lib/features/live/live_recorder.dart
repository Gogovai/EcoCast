import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:livekit_client/livekit_client.dart';

import '_live_recorder_native.dart'
    if (dart.library.js) '_live_recorder_web.dart'
    as platform;

/// A moment the host flagged during the session (chapter / edit marker).
@immutable
class RecordingMarker {
  const RecordingMarker({required this.offset, required this.label});

  final Duration offset;
  final String label;

  Map<String, dynamic> toJson() => {
    'offset_seconds': offset.inSeconds,
    'label': label,
  };
}

enum LiveRecordingEventKind { warning, maxDurationReached }

@immutable
class LiveRecordingEvent {
  const LiveRecordingEvent(this.kind, {this.remaining});
  final LiveRecordingEventKind kind;
  final Duration? remaining;
}

/// Client-side capture lifecycle for a live room.
///
/// The displayed duration is derived from a real Stopwatch rather than a
/// timer that increments a counter. Paused time is excluded because the
/// stopwatch itself is stopped while capture is paused.
class LiveRecorder {
  LiveRecorder._()
    : _startCapture = platform.startRecording,
      _stopCapture = platform.stopRecording,
      _pauseCapture = platform.pauseRecording,
      _resumeCapture = platform.resumeRecording;

  @visibleForTesting
  LiveRecorder.testing({
    required Future<bool> Function(Room) startCapture,
    required Future<Map<String, dynamic>?> Function() stopCapture,
    Future<bool> Function()? pauseCapture,
    Future<bool> Function()? resumeCapture,
  }) : // Keep the public testing callback names compatible with callers.
       // ignore: prefer_initializing_formals
       _startCapture = startCapture,
       // ignore: prefer_initializing_formals
       _stopCapture = stopCapture,
       _pauseCapture = pauseCapture ?? (() async => true),
       _resumeCapture = resumeCapture ?? (() async => true);

  final Future<bool> Function(Room) _startCapture;
  final Future<Map<String, dynamic>?> Function() _stopCapture;
  final Future<bool> Function() _pauseCapture;
  final Future<bool> Function() _resumeCapture;
  Future<void> _operations = Future<void>.value();
  Room? _recordingRoom;
  int _generation = 0;
  bool _starting = false;
  bool _captureActive = false;
  Future<({List<int> bytes, int durationSeconds, String mimeType})?>? _stopping;

  /// Capture belongs to a specific LiveKit connection, including while an
  /// OS permission prompt is pending. Old rooms may only stop their capture.
  Room? get recordingRoom => _recordingRoom;
  bool get isStarting => _starting;

  Future<T> _serialize<T>(Future<T> Function() operation) {
    final result = _operations.then((_) => operation());
    _operations = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return result;
  }

  static final LiveRecorder instance = LiveRecorder._();

  static const Duration maxDuration = Duration(hours: 2);
  static const Duration warningWindow = Duration(minutes: 5);

  bool _recording = false;
  bool _paused = false;
  Timer? _capTimer;
  Stopwatch? _stopwatch;
  final List<RecordingMarker> _markers = <RecordingMarker>[];
  final StreamController<LiveRecordingEvent> _events =
      StreamController<LiveRecordingEvent>.broadcast();
  bool _warned = false;
  bool _capped = false;

  bool get isRecording => _recording;
  bool get isPaused => _paused;

  int get durationSeconds =>
      (_stopwatch?.elapsed.inSeconds ?? 0).clamp(0, maxDuration.inSeconds);
  Duration get elapsed => Duration(seconds: durationSeconds);
  Duration get remaining {
    final left = maxDuration - elapsed;
    return left.isNegative ? Duration.zero : left;
  }

  List<RecordingMarker> get markers => List.unmodifiable(_markers);
  Stream<LiveRecordingEvent> get events => _events.stream;

  RecordingMarker addMarker([String label = 'Moment']) {
    final marker = RecordingMarker(offset: elapsed, label: label);
    _markers.add(marker);
    return marker;
  }

  Future<bool> start(Room room) {
    // Admission is synchronous: repeat taps cannot queue a second OS start.
    if (_recordingRoom != null) return Future.value(false);
    final generation = ++_generation;
    _recordingRoom = room;
    _starting = true;
    return _serialize(() async {
      try {
        // stop() may have cancelled before the queued start even ran.
        if (generation != _generation) return false;
        final ok = await _startCapture(room);
        _captureActive = ok;
        if (generation != _generation) return false;
        if (!ok) {
          _recordingRoom = null;
          return false;
        }
        _recording = true;
        _paused = false;
        _warned = false;
        _capped = false;
        _markers.clear();
        _stopwatch = Stopwatch()..start();
        _capTimer?.cancel();
        _capTimer = Timer.periodic(
          const Duration(seconds: 1),
          (_) => _checkCap(),
        );
        debugPrint('[live_recorder] Recording started');
        return true;
      } catch (e) {
        debugPrint('[live_recorder] start failed: $e');
        if (generation == _generation) _recordingRoom = null;
        return false;
      } finally {
        _starting = false;
      }
    });
  }

  void _checkCap() {
    if (!_recording || _paused) return;
    final left = remaining;
    if (!_warned && left <= warningWindow) {
      _warned = true;
      _emit(
        LiveRecordingEvent(LiveRecordingEventKind.warning, remaining: left),
      );
    }
    if (!_capped && left == Duration.zero) {
      _capped = true;
      _emit(
        const LiveRecordingEvent(LiveRecordingEventKind.maxDurationReached),
      );
    }
  }

  void _emit(LiveRecordingEvent event) {
    if (!_events.isClosed) _events.add(event);
  }

  Future<bool> pause() {
    final generation = _generation;
    return _serialize(() async {
      if (generation != _generation || !_recording || _paused) return false;
      final ok = await _pauseCapture();
      if (!ok || generation != _generation) return false;
      _stopwatch?.stop();
      _paused = true;
      return true;
    });
  }

  Future<bool> resume() {
    final generation = _generation;
    return _serialize(() async {
      if (generation != _generation || !_recording || !_paused) return false;
      final ok = await _resumeCapture();
      if (!ok || generation != _generation) return false;
      _stopwatch?.start();
      _paused = false;
      return true;
    });
  }

  Future<({List<int> bytes, int durationSeconds, String mimeType})?> stop({
    Room? expectedRoom,
  }) {
    if (expectedRoom != null && !identical(expectedRoom, _recordingRoom)) {
      return Future.value(null);
    }
    final pending = _stopping;
    if (pending != null) return pending;
    if (_recordingRoom == null) return Future.value(null);
    // Invalidate a pending start/pause immediately, then wait for its platform
    // call before stopping. A new room cannot start until this cleanup finishes.
    ++_generation;
    _capTimer?.cancel();
    _capTimer = null;
    final duration = durationSeconds;
    final hadRecording = _recording;
    _stopwatch?.stop();
    _recording = false;
    _paused = false;
    final future =
        _serialize<({List<int> bytes, int durationSeconds, String mimeType})?>(
          () async {
            try {
              if (!_captureActive) return null;
              final result = await _stopCapture();
              // A cancelled permission/start request must still release the
              // platform capture, without offering its bytes as a recording.
              if (!hadRecording || result == null) return null;
              final bytes = result['bytes'] as List<int>?;
              final mime = result['mimeType'] as String? ?? 'audio/webm';
              if (bytes == null || bytes.isEmpty) return null;
              return (bytes: bytes, durationSeconds: duration, mimeType: mime);
            } catch (e) {
              debugPrint('[live_recorder] stop failed: $e');
              return null;
            } finally {
              _captureActive = false;
              _starting = false;
              _recordingRoom = null;
              _stopwatch = null;
              _stopping = null;
            }
          },
        );
    _stopping = future;
    return future;
  }
}
