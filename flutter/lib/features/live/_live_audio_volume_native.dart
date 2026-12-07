import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:livekit_client/livekit_client.dart';

bool get speakerVolumeSupported =>
    defaultTargetPlatform != TargetPlatform.fuchsia;

void setAudioTrackVolume(Track track, double volume) {
  if (!speakerVolumeSupported || track is! RemoteAudioTrack) return;
  unawaited(
    Helper.setVolume(volume, track.mediaStreamTrack).catchError(
      (Object error) =>
          debugPrint('[live_voice] Could not set speaker volume: $error'),
    ),
  );
}

// The native SDK owns platform audio focus.
void configureLiveAudioSession({required bool publishing}) {}
void releaseLiveAudioSession() {}
