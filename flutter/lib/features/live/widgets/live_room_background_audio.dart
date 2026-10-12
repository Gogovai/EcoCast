import 'package:flutter/material.dart';

/// Background audio is published by the server-side LiveKit Agent.
///
/// Do not play the selected URL with just_audio on every client: that only
/// produces local sound and would double-play the music once the LiveKit
/// publisher track arrives. The host controls publication through
/// SupabaseLiveHostRepository.setBackgroundAudio.
class LiveRoomBackgroundAudio extends StatelessWidget {
  const LiveRoomBackgroundAudio({super.key});

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
