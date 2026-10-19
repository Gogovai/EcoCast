import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart' as ja;

import 'ambient_data.dart';

/// Ambient Relaxation playback state (Podbean 2025 §2).
@immutable
class AmbientState {
  const AmbientState({
    this.sound,
    this.isPlaying = false,
    this.position = Duration.zero,
    this.sleepMinutes,
    this.sleepRemaining,
    this.error,
  });

  final AmbientSound? sound;
  final bool isPlaying;
  final Duration position;

  /// The selected sleep-timer preset, if any.
  final int? sleepMinutes;

  /// Time left before playback stops itself.
  final Duration? sleepRemaining;

  final String? error;

  AmbientState copyWith({
    AmbientSound? sound,
    bool? isPlaying,
    Duration? position,
    int? sleepMinutes,
    Duration? sleepRemaining,
    String? error,
    bool clearSound = false,
    bool clearSleep = false,
    bool clearError = false,
  }) {
    return AmbientState(
      sound: clearSound ? null : (sound ?? this.sound),
      isPlaying: isPlaying ?? this.isPlaying,
      position: position ?? this.position,
      sleepMinutes: clearSleep ? null : (sleepMinutes ?? this.sleepMinutes),
      sleepRemaining: clearSleep
          ? null
          : (sleepRemaining ?? this.sleepRemaining),
      error: clearError ? null : (error ?? this.error),
    );
  }
}

class AmbientNotifier extends Notifier<AmbientState> {
  ja.AudioPlayer? _player;
  Timer? _ticker;
  StreamSubscription<Duration>? _positionSub;

  @override
  AmbientState build() {
    // Nothing is started here on purpose: an idle ambient library must not
    // leave a timer or a platform audio session behind (widget tests tear the
    // provider down and would otherwise flag the leak).
    ref.onDispose(() {
      _ticker?.cancel();
      _positionSub?.cancel();
      _player?.dispose();
      _player = null;
    });
    return const AmbientState();
  }

  /// Toggles [sound]: starts it, pauses it when it is already current, or
  /// switches to the new track when a different one is picked.
  Future<void> toggle(AmbientSound sound) async {
    if (state.sound?.id == sound.id && state.isPlaying) {
      await pause();
      return;
    }
    await play(sound);
  }

  Future<void> play(AmbientSound sound) async {
    _stopTicker();
    final url = sound.streamUrl;
    if (url == null || url.isEmpty) {
      // No stream to play: keep the previous sound from continuing under a
      // UI that reports the new sound as unavailable.
      await stop();
      if (!ref.mounted) return;
      state = state.copyWith(
        sound: sound,
        isPlaying: false,
        position: Duration.zero,
        error: '${sound.name} is not available to play yet.',
      );
      return;
    }

    state = state.copyWith(
      sound: sound,
      isPlaying: false,
      position: Duration.zero,
      clearError: true,
    );

    try {
      final player = _ensurePlayer();
      await player.setUrl(url);
      await player.setLoopMode(ja.LoopMode.one);
      _positionSub?.cancel();
      _positionSub = player.positionStream.listen((p) {
        if (!ref.mounted) return;
        state = state.copyWith(position: p);
      });
      state = state.copyWith(isPlaying: true, clearError: true);
      unawaited(player.play());
      _startTicker();
    } catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(
        isPlaying: false,
        error: 'Could not play ${sound.name}.',
      );
      debugPrint('[ambient] play failed: $e');
    }
  }

  Future<void> pause() async {
    _stopTicker();
    state = state.copyWith(isPlaying: false);
    await _player?.pause();
  }

  Future<void> resume() async {
    final sound = state.sound;
    if (sound == null) return;
    if (sound.streamUrl == null || sound.streamUrl!.isEmpty) {
      await play(sound);
      return;
    }
    if (state.sleepRemaining != null &&
        state.sleepRemaining! <= Duration.zero) {
      return;
    }
    final player = _player;
    if (player == null) {
      await play(sound);
      return;
    }
    try {
      await player.play();
      if (!ref.mounted) return;
      state = state.copyWith(isPlaying: true, clearError: true);
      _startTicker();
    } catch (error) {
      if (!ref.mounted) return;
      state = state.copyWith(
        isPlaying: false,
        error: 'Could not resume ${sound.name}.',
      );
      debugPrint('[ambient] resume failed: $error');
    }
  }

  Future<void> stop() async {
    _stopTicker();
    await _player?.stop();
    state = const AmbientState();
  }

  /// Arms a sleep timer, or clears it when [minutes] is null / zero.
  void setSleepTimer(int? minutes) {
    if (minutes == null || minutes <= 0) {
      state = state.copyWith(clearSleep: true);
      return;
    }
    state = state.copyWith(
      sleepMinutes: minutes,
      sleepRemaining: Duration(minutes: minutes),
    );
    _ensureTicker();
  }

  void _ensureTicker() {
    _ticker ??= Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  void _startTicker() => _ensureTicker();

  void _stopTicker() {
    _ticker?.cancel();
    _ticker = null;
  }

  void _tick() {
    if (!ref.mounted || !state.isPlaying) return;

    final remaining = state.sleepRemaining;
    if (remaining != null) {
      final next = remaining - _oneSecond;
      if (next <= Duration.zero) {
        unawaited(stop());
        return;
      }
      state = state.copyWith(sleepRemaining: next);
      return;
    }

    // Playback position comes only from the audio player's position stream.
  }

  static const Duration _oneSecond = Duration(seconds: 1);

  ja.AudioPlayer _ensurePlayer() => _player ??= ja.AudioPlayer();
}

final ambientProvider = NotifierProvider<AmbientNotifier, AmbientState>(
  AmbientNotifier.new,
);
