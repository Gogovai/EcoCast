import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:livekit_client/livekit_client.dart';

import '_live_recorder_native.dart'
  if (dart.library.js) '_live_recorder_web.dart' as platform;

/// Client-side audio recorder for live rooms.
///
/// Web uses the JavaScript MediaRecorder helper loaded in `index.html`.
/// Native platforms record the host microphone through the platform recorder.
/// Both paths return the same bytes to the live-recording finalizer.
class LiveRecorder {
  LiveRecorder._();

  static final LiveRecorder instance = LiveRecorder._();

  bool _recording = false;
  int _durationSeconds = 0;
  Timer? _durationTimer;

  bool get isRecording => _recording;
  int get durationSeconds => _durationSeconds;

  /// Start recording the host's local microphone from a LiveKit [Room].
  Future<bool> start(Room room) async {
    if (_recording) return false;

    try {
      final ok = await platform.startRecording(room);
      if (!ok) {
        debugPrint('[live_recorder] JS start returned false');
        return false;
      }

      _recording = true;
      _durationSeconds = 0;
      _durationTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        _durationSeconds++;
      });

      debugPrint('[live_recorder] Recording started');
      return true;
    } catch (e) {
      debugPrint('[live_recorder] start failed: $e');
      return false;
    }
  }

  /// Stop recording and return the audio bytes + duration.
  Future<({List<int> bytes, int durationSeconds, String mimeType})?> stop() async {
    if (!_recording) return null;

    _durationTimer?.cancel();
    _durationTimer = null;
    _recording = false;

    try {
      final result = await platform.stopRecording();
      if (result == null) return null;

      final bytes = result['bytes'] as List<int>?;
      // Use the client-side timer duration, not the platform-reported one
      // (which is always 0 on native).
      final duration = _durationSeconds;
      final mime = result['mimeType'] as String? ?? 'audio/webm';

      if (bytes == null || bytes.isEmpty) return null;

      debugPrint('[live_recorder] Recording stopped: ${bytes.length} bytes, ${duration}s');
      return (bytes: bytes, durationSeconds: duration, mimeType: mime);
    } catch (e) {
      debugPrint('[live_recorder] stop failed: $e');
      return null;
    }
  }
}
