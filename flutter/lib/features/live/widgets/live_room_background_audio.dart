import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../live_host_data.dart';
import '../live_host_provider.dart';

/// Synchronizes the host's background-audio controls with the server-side
/// LiveKit publisher. Music is published as a real room track, not played only
/// on the host's device. LiveKit delivers that track to subscribed listeners.
class LiveRoomBackgroundAudio extends ConsumerStatefulWidget {
  const LiveRoomBackgroundAudio({super.key});

  @override
  ConsumerState<LiveRoomBackgroundAudio> createState() =>
      _LiveRoomBackgroundAudioState();
}

class _LiveRoomBackgroundAudioState
    extends ConsumerState<LiveRoomBackgroundAudio> {
  String? _lastUrl;
  double? _lastVolume;
  bool? _lastPlaying;
  bool _hasSentInitialCommand = false;
  bool _requestInFlight = false;
  int _syncVersion = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_sync(ref.read(liveHostProvider).host));
    });
  }

  Future<void> _sync(LiveHostState? host) async {
    if (host == null) return;

    final url = host.backgroundAudioUrl;
    final volume = host.backgroundAudioVolume.clamp(0.0, 1.0).toDouble();
    final playing = host.backgroundAudioPlaying && url != null && url.isNotEmpty;

    if (_hasSentInitialCommand &&
        _lastUrl == url &&
        _lastVolume == volume &&
        _lastPlaying == playing) {
      return;
    }

    final version = ++_syncVersion;
    _lastUrl = url;
    _lastVolume = volume;
    _lastPlaying = playing;
    _hasSentInitialCommand = true;

    // Avoid overlapping requests when a host changes the volume slider quickly.
    while (_requestInFlight) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      if (!mounted || version != _syncVersion) return;
    }
    _requestInFlight = true;
    try {
      final response = await Supabase.instance.client.functions.invoke(
        'livekit-background-audio',
        body: {
          'room_id': ref.read(liveHostProvider).host == null
              ? null
              : _roomIdFromProvider(),
          'url': url,
          'volume': volume,
          'playing': playing,
        },
      );
      if (!mounted || version != _syncVersion) return;
      if (response.status < 200 || response.status >= 300) {
        throw StateError('Background audio publisher returned ${response.status}');
      }
    } catch (error) {
      debugPrint('LiveKit background audio update failed: $error');
      if (mounted && version == _syncVersion) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(
            content: Text(
              'Room music could not be published. Check the audio service and retry.',
            ),
          ),
        );
      }
    } finally {
      _requestInFlight = false;
    }
  }

  String _roomIdFromProvider() {
    // The host repository uses the active room ID; the widget's key is set by
    // CreatorLiveRoomLayout, which supplies the actual ID through the key.
    final key = widget.key;
    if (key is ValueKey<String>) return key.value;
    return '';
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(liveHostProvider, (previous, next) {
      if (previous?.host != next.host) unawaited(_sync(next.host));
    });
    return const SizedBox.shrink();
  }
}
