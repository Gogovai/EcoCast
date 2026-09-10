import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:livekit_client/livekit_client.dart';

import '_live_recorder_stub.dart'
    if (dart.library.js) '_live_recorder_web.dart' as web;

/// Client-side audio recorder for live rooms (web only).
///
/// Uses a JavaScript MediaRecorder helper (`live_recorder.js`) loaded in
/// `index.html`. The host's local microphone track is captured and recorded
/// as a webm/opus blob, then uploaded to Supabase Storage when the room ends.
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
    if (!kIsWeb || _recording) return false;

    try {
      final local = room.localParticipant;
      if (local == null) {
        debugPrint('[live_recorder] No local participant');
        return false;
      }

      final ok = await web.startRecording(local);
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
    if (!kIsWeb || !_recording) return null;

    _durationTimer?.cancel();
    _durationTimer = null;
    _recording = false;

    try {
      final result = await web.stopRecording();
      if (result == null) return null;

      final bytes = result['bytes'] as List<int>?;
      final duration = result['duration'] as int? ?? 0;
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
