import 'package:flutter/material.dart';

/// Background music is published by the server-side LiveKit music participant.
///
/// This widget deliberately does not create a local AudioPlayer. Playing the
/// same source on each listener device would duplicate the music once the
/// LiveKit track is subscribed. Keep the widget in the room composition tree
/// so existing screen layouts do not need route-level changes.
class LiveRoomBackgroundAudio extends StatelessWidget {
  const LiveRoomBackgroundAudio({super.key});

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
