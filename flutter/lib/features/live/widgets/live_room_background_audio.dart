import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../live_data.dart';
import '../live_host_data.dart';
import '../live_host_provider.dart';

/// Synchronizes host background-music controls with the server-side LiveKit
/// publisher. Music is sent as a real room audio track, not played only on the
/// host's device. LiveKit delivers that track to subscribed listeners.
class LiveRoomBackgroundAudio extends ConsumerStatefulWidget {
  const LiveRoomBackgroundAudio({
    super.key,
    required this.roomId,
  });

  /// EcoCast's local room ID; the repository resolves it to the LiveKit UUID.
  final int roomId;

  @override
  ConsumerState<LiveRoomBackgroundAudio> createState() =>
      _LiveRoomBackgroundAudioState();
}

class _LiveRoomBackgroundAudioState
    extends ConsumerState<LiveRoomBackgroundAudio> {
  String? _roomUuid;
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

  Future<String> _resolveRoomUuid() async {
    final cached = _roomUuid;
    if (cached != null) return cached;
    final uuid = await ref.read(liveRepositoryProvider).roomUuid(widget.roomId);
    if (uuid == null || uuid.isEmpty) {
      throw StateError('Could not resolve the LiveKit room');
    }
    _roomUuid = uuid;
    return uuid;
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

    while (_requestInFlight) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      if (!mounted || version != _syncVersion) return;
    }
    _requestInFlight = true;
    try {
      final roomUuid = await _resolveRoomUuid();
      final response = await Supabase.instance.client.functions.invoke(
        'livekit-background-audio',
        body: {
          'room_id': roomUuid,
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
        _hasSentInitialCommand = false;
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

  @override
  Widget build(BuildContext context) {
    ref.listen(liveHostProvider, (previous, next) {
      if (previous?.host != next.host) unawaited(_sync(next.host));
    });
    return const SizedBox.shrink();
  }
}
