import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:livekit_client/livekit_client.dart';

import '_live_recorder_native.dart'
  if (dart.library.js) '_live_recorder_web.dart' as platform;

/// A moment the host flagged during the session (chapter / edit marker).
@immutable
class RecordingMarker {
  const RecordingMarker({required this.offset, required this.label});

  /// Seconds into the recording when the marker was dropped.
  final Duration offset;
  final String label;

  Map<String, dynamic> toJson() => {
        'offset_seconds': offset.inSeconds,
        'label': label,
      };
}

/// Lifecycle events the room reacts to (cap reached, final warning).
enum LiveRecordingEventKind { warning, maxDurationReached }

@immutable
class LiveRecordingEvent {
  const LiveRecordingEvent(this.kind, {this.remaining});

  final LiveRecordingEventKind kind;

  /// Time left before the hard cap (only on [LiveRecordingEventKind.warning]).
  final Duration? remaining;
}

/// Client-side audio recorder for live rooms.
///
/// The local microphone is captured on the recording device (web uses
/// MediaRecorder through the helper in `index.html`; native uses the platform
/// recorder). Both paths return the same bytes to the recording finalizer, so
/// the episode keeps the highest available quality even when the network
/// degrades.
///
/// Sessions are hard-capped at [maxDuration] — a warning event fires
/// [warningWindow] before the cap so the room can tell the host, and a
/// [LiveRecordingEventKind.maxDurationReached] event fires exactly once when
/// the cap is hit so the room can stop and publish what it has.
class LiveRecorder {
  LiveRecorder._();

  static final LiveRecorder instance = LiveRecorder._();

  /// Hard cap on a single session, mirroring the platform limit.
  static const Duration maxDuration = Duration(hours: 2);

  /// How long before [maxDuration] the host is warned.
  static const Duration warningWindow = Duration(minutes: 5);

  bool _recording = false;
  bool _paused = false;
  int _durationSeconds = 0;
  Timer? _durationTimer;
  final List<RecordingMarker> _markers = <RecordingMarker>[];
  final StreamController<LiveRecordingEvent> _events =
      StreamController<LiveRecordingEvent>.broadcast();
  bool _warned = false;
  bool _capped = false;

  /// True while the local microphone is being captured.
  bool get isRecording => _recording;

  /// True while capture is paused (audio is not being written).
  bool get isPaused => _paused;

  /// Seconds of *recorded* audio (paused time excluded).
  int get durationSeconds => _durationSeconds;

  /// Recorded audio length.
  Duration get elapsed => Duration(seconds: _durationSeconds);

  /// Time left before the hard cap (zero once reached).
  Duration get remaining {
    final left = maxDuration - elapsed;
    return left.isNegative ? Duration.zero : left;
  }

  /// Flagged moments, in capture order.
  List<RecordingMarker> get markers => List.unmodifiable(_markers);

  /// Lifecycle events for the room (warning / cap reached).
  Stream<LiveRecordingEvent> get events => _events.stream;

  /// Flags the current position as a moment worth finding later.
  RecordingMarker addMarker([String label = 'Moment']) {
    final marker = RecordingMarker(offset: elapsed, label: label);
    _markers.add(marker);
    return marker;
  }

  /// Start recording the local microphone from a LiveKit [Room].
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
      _durationSeconds = 0;
      _warned = false;
      _capped = false;
      _markers.clear();
      _durationTimer = Timer.periodic(const Duration(seconds: 1), _tick);

      debugPrint('[live_recorder] Recording started');
      return true;
    } catch (e) {
      debugPrint('[live_recorder] start failed: $e');
      return false;
    }
  }

  /// Advances the clock and raises the cap events exactly once each.
  void _tick(Timer _) {
    if (_paused) return;
    _durationSeconds++;

    if (!_warned && remaining <= warningWindow) {
      _warned = true;
      _emit(LiveRecordingEvent(
        LiveRecordingEventKind.warning,
        remaining: remaining,
      ));
    }
    if (!_capped && remaining == Duration.zero) {
      _capped = true;
      _emit(const LiveRecordingEvent(LiveRecordingEventKind.maxDurationReached));
    }
  }

  void _emit(LiveRecordingEvent event) {
    if (!_events.isClosed) _events.add(event);
  }

  /// Pauses capture. Audio recorded while paused is not written, and paused
  /// time does not count toward the duration.
  Future<bool> pause() async {
    if (!_recording || _paused) return false;
    final ok = await platform.pauseRecording();
    if (!ok) return false;
    _paused = true;
    debugPrint('[live_recorder] Paused at ${elapsed.inSeconds}s');
    return true;
  }

  /// Resumes a paused capture.
  Future<bool> resume() async {
    if (!_recording || !_paused) return false;
    final ok = await platform.resumeRecording();
    if (!ok) return false;
    _paused = false;
    debugPrint('[live_recorder] Resumed at ${elapsed.inSeconds}s');
    return true;
  }

  /// Stop recording and return the audio bytes + duration.
  Future<({List<int> bytes, int durationSeconds, String mimeType})?>
      stop() async {
    if (!_recording) return null;

    _durationTimer?.cancel();
    _durationTimer = null;
    _recording = false;
    _paused = false;

    try {
      final result = await platform.stopRecording();
      if (result == null) return null;

      final bytes = result['bytes'] as List<int>?;
      // Use the client-side timer duration, not the platform-reported one
      // (which is always 0 on native).
      final duration = _durationSeconds;
      final mime = result['mimeType'] as String? ?? 'audio/webm';

      if (bytes == null || bytes.isEmpty) return null;

      debugPrint(
        '[live_recorder] Recording stopped: ${bytes.length} bytes, '
        '${duration}s, ${_markers.length} marked moments',
      );
      return (bytes: bytes, durationSeconds: duration, mimeType: mime);
    } catch (e) {
      debugPrint('[live_recorder] stop failed: $e');
      return null;
    }
  }
}
