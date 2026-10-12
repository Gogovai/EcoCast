import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';

import '../live_host_data.dart';
import '../live_host_provider.dart';

/// Plays the host-selected background track on each connected room device.
/// Supports background playback, volume control, and synchronization across devices.
class LiveRoomBackgroundAudio extends ConsumerStatefulWidget {
  const LiveRoomBackgroundAudio({
    super.key,
    required this.enabled,
  });

  /// Background audio is currently a creator-local preview. Until a
  /// server-side mixer or published secondary LiveKit track is available,
  /// listeners must not play the creator's URL locally and imply that it is
  /// part of the live transport.
  final bool enabled;

  @override
  ConsumerState<LiveRoomBackgroundAudio> createState() =>
      _LiveRoomBackgroundAudioState();
}

class _LiveRoomBackgroundAudioState
    extends ConsumerState<LiveRoomBackgroundAudio> {
  final AudioPlayer _player = AudioPlayer();
  StreamSubscription<PlayerException>? _errorSubscription;
  String? _loadedUrl;
  double? _appliedVolume;
  bool? _appliedPlaying;
  int _syncVersion = 0;

  @override
  void initState() {
    super.initState();
    _errorSubscription = _player.errorStream.listen(_reportPlaybackError);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.enabled) {
        unawaited(_sync(ref.read(liveHostProvider).host));
      }
    });
  }

  @override
  void dispose() {
    _errorSubscription?.cancel();
    _player.dispose();
    super.dispose();
  }

  Future<void> _sync(LiveHostState? host) async {
    final version = ++_syncVersion;
    if (!widget.enabled) {
      if (_loadedUrl != null) {
        await _player.stop();
        _loadedUrl = null;
        _appliedPlaying = false;
      }
      return;
    }
    final url = host?.backgroundAudioUrl;

    if (url == null || url.isEmpty) {
      if (_loadedUrl != null) {
        await _player.stop();
        _loadedUrl = null;
        _appliedPlaying = false;
      }
      return;
    }

    try {
      if (_loadedUrl != url) {
        await _player.setUrl(url);
        if (!mounted || version != _syncVersion) return;
        _loadedUrl = url;
        _appliedVolume = null;
        _appliedPlaying = null;
        await _player.setLoopMode(LoopMode.one);
      }
      if (!mounted || version != _syncVersion) return;

      final volume = host!.backgroundAudioVolume.clamp(0.0, 1.0).toDouble();
      if (_appliedVolume != volume) {
        await _player.setVolume(volume);
        _appliedVolume = volume;
      }
      if (!mounted || version != _syncVersion) return;

      if (host.backgroundAudioPlaying && _appliedPlaying != true) {
        _appliedPlaying = true;
        unawaited(
          _player.play().catchError((Object error) {
            if (error is! PlayerInterruptedException) {
              _reportPlaybackError(error);
            }
          }),
        );
      } else if (!host.backgroundAudioPlaying && _appliedPlaying != false) {
        await _player.pause();
        _appliedPlaying = false;
      }
    } catch (error, stackTrace) {
      debugPrint('Live-room background audio failed: $error\n$stackTrace');
      if (!mounted || version != _syncVersion) return;
      _appliedPlaying = false;
      _showPlaybackError();
    }
  }

  void _reportPlaybackError(Object error) {
    debugPrint('Live-room background audio playback failed: $error');
    if (mounted) {
      _appliedPlaying = false;
      _showPlaybackError();
    }
  }

  void _showPlaybackError() {
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: const Text('Room audio could not start on this device.'),
        action: SnackBarAction(
          label: 'Retry',
          onPressed: () => unawaited(_sync(ref.read(liveHostProvider).host)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(liveHostProvider, (previous, next) {
      if (widget.enabled && previous?.host != next.host) {
        unawaited(_sync(next.host));
      }
    });
    return const SizedBox.shrink();
  }
}
