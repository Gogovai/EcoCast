import 'dart:js_interop';

import 'package:livekit_client/livekit_client.dart';

@JS('ecoStageSpeech.start')
external JSPromise<JSString> _start(
  JSFunction tracks,
  JSFunction phrase,
  JSFunction ended,
);
@JS('ecoStageSpeech.stop')
external void stopStageSpeech();
const supportsStageSpeech = true;
Future<String?> startStageSpeech(
  Room room,
  void Function(String) onPhrase,
  void Function(String) onEnd,
) async {
  JSArray<JSObject> tracks() {
    final list = <JSObject>[];
    final publications = <TrackPublication>[
      ...?room.localParticipant?.audioTrackPublications,
      for (final remote in room.remoteParticipants.values)
        ...remote.audioTrackPublications,
    ];
    for (final pub in publications) {
      if (pub.muted ||
          pub.source != TrackSource.microphone ||
          pub.track == null)
        continue;
      final dynamic track = pub.track!.mediaStreamTrack;
      list.add(track.jsTrack as JSObject);
    }
    return list.toJS;
  }

  final result = (await _start(
    tracks.toJS,
    ((JSString phrase) => onPhrase(phrase.toDart)).toJS,
    ((JSString reason) => onEnd(reason.toDart)).toJS,
  ).toDart).toDart;
  return result.isEmpty ? null : result;
}
