import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../live_voice_service.dart';

/// Background audio is published by the server-side LiveKit Agent.
///
/// The audio is received as a remote track through the LiveKit SDK.
/// This widget ensures the room's audio context is properly initialized
/// and handles browser autoplay restrictions.
class LiveRoomBackgroundAudio extends ConsumerWidget {
  const LiveRoomBackgroundAudio({super.key, this.roomId});

  /// Optional room ID to connect audio when the room has background music.
  final int? roomId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Watch the voice state to ensure audio is unlocked when needed.
    // The LiveKit SDK handles actual audio playback through its internal
    // audio elements when tracks are subscribed.
    ref.watch(liveVoiceProvider);

    // When the room needs audio unlock (browser autoplay blocked),
    // the _AudioUnlockBanner in the parent layout handles the UI.
    // This widget's job is to ensure the LiveKit room's audio pipeline
    // is active - which happens automatically when tracks are subscribed.

    // For web: the LiveKit SDK creates HTML audio elements for remote tracks.
    // On connect, if there are remote audio tracks and playback is blocked,
    // the voice service sets needsAudioUnlock = true.
    // The unlock is triggered by user gesture via unlockAudio() method.

    return const SizedBox.shrink();
  }
}
