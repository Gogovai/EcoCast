import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:livekit_client/livekit_client.dart';

@JS('document.getElementById')
external JSObject? _getElementById(JSString id);

const speakerVolumeSupported = true;

/// Sets the volume on a LiveKit-managed HTML <audio> element on web.
///
/// LiveKit names its audio elements `livekit_audio_<cid>`. We look up the
/// element by ID and set its `volume` property via JS interop.
void setAudioTrackVolume(Track track, double volume) {
  try {
    final el = _getElementById('livekit_audio_${track.getCid()}'.toJS);
    if (el == null) return;
    el.setProperty('volume'.toJS, volume.toJS);
  } catch (_) {
    // Best-effort: silently ignore on platforms without DOM access.
  }
}
