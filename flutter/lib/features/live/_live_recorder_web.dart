import 'dart:js_interop';

import 'package:flutter/foundation.dart';
import 'package:livekit_client/livekit_client.dart';

/// Web-only recording implementation using dart:js_interop.
/// Only imported when dart.library.js is available (web platform).

Future<bool> startRecording(LocalParticipant local) async {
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

    final jsTrack = track.mediaStreamTrack;
    if (jsTrack == null) {
      debugPrint('[live_recorder_web] mediaStreamTrack is null');
      return false;
    }

    // Call JS helper: window.__ecocast_rec.start(jsTrack)
    final recObj = js_util.getProperty(js_util.context, '__ecocast_rec'.toJS);
    if (recObj == null || recObj == undefined) {
      debugPrint('[live_recorder_web] JS helper not loaded');
      return false;
    }

    final result = await js_util.promiseToFuture<bool>(
      js_util.callMethod(recObj, 'start'.toJS, [jsTrack]),
    );

    return result == true;
  } catch (e) {
    debugPrint('[live_recorder_web] start error: $e');
    return false;
  }
}

Future<Map<String, dynamic>?> stopRecording() async {
  try {
    final recObj = js_util.getProperty(js_util.context, '__ecocast_rec'.toJS);
    if (recObj == null || recObj == undefined) return null;

    final result = await js_util.promiseToFuture(
      js_util.callMethod(recObj, 'stop'.toJS, []),
    );

    if (result == null || result == undefined) return null;

    // Extract fields from JS object: { bytes: number[], duration: number, mimeType: string }
    final bytesJs = js_util.getProperty(result, 'bytes'.toJS);
    final duration = js_util.getProperty(result, 'duration'.toJS);
    final mimeType = js_util.getProperty(result, 'mimeType'.toJS);

    if (bytesJs == null || bytesJs == undefined) return null;

    // Convert JS array to Dart List<int>.
    final length = js_util.getProperty(bytesJs, 'length'.toJS) as int;
    final bytes = <int>[];
    for (var i = 0; i < length; i++) {
      bytes.add(js_util.getProperty(bytesJs, i.toString().toJS) as int);
    }

    return {
      'bytes': bytes,
      'duration': duration as int? ?? 0,
      'mimeType': mimeType as String? ?? 'audio/webm',
    };
  } catch (e) {
    debugPrint('[live_recorder_web] stop error: $e');
    return null;
  }
}
