import 'dart:js_interop';

import 'package:flutter/foundation.dart';
import 'package:livekit_client/livekit_client.dart';

@JS('__ecocast_rec')
external JSObject? get _recorder;

extension type _Recorder(JSObject _) implements JSObject {
  external JSPromise<JSAny?> start(JSAny track);
  external JSPromise<JSAny?> stop();
  external JSBoolean pause();
  external JSBoolean resume();
}

extension type _RecordingResult(JSObject _) implements JSObject {
  external JSArray<JSNumber> get bytes;
  external JSNumber get duration;
  external JSString get mimeType;
}

/// Web-only recording implementation using static JS interop.
/// Only imported when dart.library.js is available (web platform).

Future<bool> _startRecordingParticipant(LocalParticipant local) async {
  try {
    // Get the raw MediaStreamTrack from LiveKit's audio publications.
    final audioPubs = local.audioTrackPublications;

    if (audioPubs.isEmpty) {
      debugPrint('[live_recorder_web] No audio tracks found');
      return false;
    }

    final track = audioPubs.first.track;
    if (track == null) {
      debugPrint('[live_recorder_web] Audio track is null');
      return false;
    }

    final jsTrack = (track as dynamic).mediaStreamTrack as JSAny;

    // Call JS helper: window.__ecocast_rec.start(jsTrack)
    final recObj = _recorder;
    if (recObj == null) {
      debugPrint('[live_recorder_web] JS helper not loaded');
      return false;
    }

    final result = await _Recorder(recObj).start(jsTrack).toDart;

    return result?.isA<JSBoolean>() == true && (result as JSBoolean).toDart;
  } catch (e) {
    debugPrint('[live_recorder_web] start error: $e');
    return false;
  }
}

Future<bool> startRecording(Room room) async {
  final local = room.localParticipant;
  if (local == null) return false;
  return _startRecordingParticipant(local);
}

/// Pauses the in-flight capture (audio recorded while paused is dropped).
Future<bool> pauseRecording() async {
  try {
    final recObj = _recorder;
    if (recObj == null) return false;
    return _Recorder(recObj).pause().toDart;
  } catch (e) {
    debugPrint('[live_recorder_web] pause error: $e');
    return false;
  }
}

/// Resumes a paused capture.
Future<bool> resumeRecording() async {
  try {
    final recObj = _recorder;
    if (recObj == null) return false;
    return _Recorder(recObj).resume().toDart;
  } catch (e) {
    debugPrint('[live_recorder_web] resume error: $e');
    return false;
  }
}

Future<Map<String, dynamic>?> stopRecording() async {
  try {
    final recObj = _recorder;
    if (recObj == null) return null;

    final result = await _Recorder(recObj).stop().toDart;

    if (result == null) return null;

    final recording = _RecordingResult(result as JSObject);
    final bytes = recording.bytes.toDart
      .map((value) => value.toDartDouble.toInt())
      .toList();

    return {
      'bytes': bytes,
      'duration': recording.duration.toDartDouble.toInt(),
      'mimeType': recording.mimeType.toDart,
    };
  } catch (e) {
    debugPrint('[live_recorder_web] stop error: $e');
    return null;
  }
}
