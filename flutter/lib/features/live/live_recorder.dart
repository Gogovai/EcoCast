import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:livekit_client/livekit_client.dart';

import '_live_recorder_native.dart'
    if (dart.library.js) '_live_recorder_web.dart' as platform;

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
  LiveRecorder._();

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

  int get durationSeconds => (_stopwatch?.elapsed.inSeconds ?? 0).clamp(0, maxDuration.inSeconds);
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

  Future<bool> start(Room room) async {
    if (_recording) return false;
    try {
      final ok = await platform.startRecording(room);
      if (!ok) {
        debugPrint('[live_recorder] start returned false');
        return false;
      }

      _recording = true;
      _paused = false;
      _warned = false;
      _capped = false;
      _markers.clear();
      _stopwatch = Stopwatch()..start();
      _capTimer?.cancel();
      _capTimer = Timer.periodic(const Duration(seconds: 1), (_) => _checkCap());
      debugPrint('[live_recorder] Recording started');
      return true;
    } catch (e) {
      debugPrint('[live_recorder] start failed: $e');
      return false;
    }
  }

  void _checkCap() {
    if (!_recording || _paused) return;
    final left = remaining;
    if (!_warned && left <= warningWindow) {
      _warned = true;
      _emit(LiveRecordingEvent(LiveRecordingEventKind.warning, remaining: left));
    }
    if (!_capped && left == Duration.zero) {
      _capped = true;
      _emit(const LiveRecordingEvent(LiveRecordingEventKind.maxDurationReached));
    }
  }

  void _emit(LiveRecordingEvent event) {
    if (!_events.isClosed) _events.add(event);
  }

  Future<bool> pause() async {
    if (!_recording || _paused) return false;
    final ok = await platform.pauseRecording();
    if (!ok) return false;
    _stopwatch?.stop();
    _paused = true;
    debugPrint('[live_recorder] Paused at ${elapsed.inSeconds}s');
    return true;
  }

  Future<bool> resume() async {
    if (!_recording || !_paused) return false;
    final ok = await platform.resumeRecording();
    if (!ok) return false;
    _stopwatch?.start();
    _paused = false;
    debugPrint('[live_recorder] Resumed at ${elapsed.inSeconds}s');
    return true;
  }

  Future<({List<int> bytes, int durationSeconds, String mimeType})?> stop() async {
    if (!_recording) return null;

    _capTimer?.cancel();
    _capTimer = null;
    final duration = durationSeconds;
    _stopwatch?.stop();
    _recording = false;
    _paused = false;

    try {
      final result = await platform.stopRecording();
      if (result == null) return null;
      final bytes = result['bytes'] as List<int>?;
      final mime = result['mimeType'] as String? ?? 'audio/webm';
      if (bytes == null || bytes.isEmpty) return null;
      debugPrint('[live_recorder] Recording stopped: ${bytes.length} bytes, ${duration}s');
      return (bytes: bytes, durationSeconds: duration, mimeType: mime);
    } catch (e) {
      debugPrint('[live_recorder] stop failed: $e');
      return null;
    } finally {
      _stopwatch = null;
    }
  }
}
