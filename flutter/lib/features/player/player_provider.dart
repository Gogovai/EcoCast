import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart' as ja;

import '../../repositories/podcast_repository.dart';
import '../home/home_data.dart';
import '../podcast/podcast_data.dart';
import 'audio_engine.dart';

// ═══════════════════════════════════════════════════════════════════
// Shared playback state for the full player and the floating mini player.
//
// The repository provides the data; the provider manages the UI state
// (play/pause, current episode, progress, speed, shuffle, repeat, sleep
// timer). When the current episode has a real streaming URL the provider
// drives the [EcoCastAudioEngine] (just_audio + audio_service) so audio
// actually plays, with background/lockscreen/headset controls; otherwise
// the transport is simulated (demo mode / mock episodes / widget tests).
// Positions are persisted through the repository so "Continue Listening"
// restores where the listener left off.
// ═══════════════════════════════════════════════════════════════════

final playerProvider =
    NotifierProvider<PlayerNotifier, PlayerState>(PlayerNotifier.new);

/// Repeat modes for the player transport.
///
/// Named `PlayerRepeatMode` (not `RepeatMode`) to avoid a name collision with
/// Flutter's own `RepeatMode` exported by `package:flutter/material.dart`.
enum PlayerRepeatMode { off, all, one }

class PlayerState {
  const PlayerState({
    this.podcast,
    this.episode,
    this.isPlaying = true,
    this.positionSeconds = 0,
    this.speed = 1.0,
    this.shuffle = false,
    this.repeat = PlayerRepeatMode.off,
    this.engineDurationSeconds,
    this.sleepMinutes,
    this.volume = 1.0,
  });

  final Podcast? podcast;
  final Episode? episode;
  final bool isPlaying;
  final int positionSeconds;
  final double speed;
  final bool shuffle;
  final PlayerRepeatMode repeat;

  /// Real duration reported by the audio engine, when known.
  final int? engineDurationSeconds;

  /// Sleep timer: `null` = off, `-1` = end of episode, otherwise minutes.
  final int? sleepMinutes;

  /// Volume boost level (0.0–2.0).
  final double volume;

  /// Duration derived from the engine, the episode's exact duration, or the
  /// episode's "N min" label (in that order).
  int get durationSeconds {
    final engine = engineDurationSeconds;
    if (engine != null && engine > 0) return engine;
    final exact = episode?.durationSeconds;
    if (exact != null && exact > 0) return exact;
    final minutes = int.tryParse(episode?.duration.split(' ').first ?? '');
    return (minutes ?? 42) * 60;
  }

  /// 0..1 playback fraction.
  double get progress =>
      durationSeconds == 0 ? 0 : positionSeconds / durationSeconds;

  PlayerState copyWith({
    Podcast? podcast,
    Episode? episode,
    bool? isPlaying,
    int? positionSeconds,
    double? speed,
    bool? shuffle,
    PlayerRepeatMode? repeat,
    int? engineDurationSeconds,
    int? sleepMinutes,
    double? volume,
  }) {
    return PlayerState(
      podcast: podcast ?? this.podcast,
      episode: episode ?? this.episode,
      isPlaying: isPlaying ?? this.isPlaying,
      positionSeconds: positionSeconds ?? this.positionSeconds,
      speed: speed ?? this.speed,
      shuffle: shuffle ?? this.shuffle,
      repeat: repeat ?? this.repeat,
      engineDurationSeconds: engineDurationSeconds ?? this.engineDurationSeconds,
      sleepMinutes: sleepMinutes ?? this.sleepMinutes,
      volume: volume ?? this.volume,
    );
  }
}

class PlayerNotifier extends Notifier<PlayerState> {
  /// True once the current episode's play has been recorded (counts once).
  bool _playRecorded = false;

  /// True when the audio engine loaded the current episode.
  bool _engineActive = false;

  StreamSubscription<Duration>? _posSub;
  StreamSubscription<Duration>? _durSub;
  StreamSubscription<bool>? _playSub;
  StreamSubscription<void>? _completedSub;
  Timer? _sleepTimer;

  /// Simulated-transport ticker: advances the position while playing when
  /// no real audio engine is loaded (placeholder / unreachable stream URLs,
  /// demo episodes, widget tests). Without this the player would sit at
  /// 0:00 forever despite showing "playing".
  Timer? _simTicker;

  @override
  PlayerState build() {
    ref.watch(podcastRepositoryProvider);
    ref.onDispose(() {
      _sleepTimer?.cancel();
      _simTicker?.cancel();
      _posSub?.cancel();
      _durSub?.cancel();
      _playSub?.cancel();
      _completedSub?.cancel();
    });
    _attachEngineStreams();
    return const PlayerState(
      isPlaying: true,
    );
  }

  /// Subscribes to the engine's position / duration / playing streams so
  /// the UI (and mini player) track real playback. The engine is inert on
  /// platforms/tests where audio_service is unavailable, so these streams
  /// simply never emit there.
  void _attachEngineStreams() {
    final engine = EcoCastAudioEngine.instance;
    _posSub = engine.positionStream.listen((position) {
      if (!ref.mounted) return;
      state = state.copyWith(
        positionSeconds: position.inSeconds.clamp(0, state.durationSeconds),
      );
    });
    _durSub = engine.durationStream.listen((duration) {
      if (!ref.mounted) return;
      final seconds = duration.inSeconds;
      if (seconds != state.engineDurationSeconds) {
        state = state.copyWith(engineDurationSeconds: seconds);
      }
    });
    _playSub = engine.playingStream.listen((playing) {
      if (!ref.mounted || !_engineActive) return;
      if (playing != state.isPlaying) {
        state = state.copyWith(isPlaying: playing);
      }
    });
    // Queue finished (loop off) → clear the episode so the mini player hides.
    _completedSub = engine.completedStream.listen((_) {
      if (!ref.mounted) return;
      if (state.repeat != PlayerRepeatMode.off) return;
      _playRecorded = false;
      _engineActive = false;
      _syncSimTicker();
      state = const PlayerState(isPlaying: false);
    });
  }

  // ── Simulated transport ────────────────────────────────────────────

  /// Starts / stops the simulated ticker to match the current state: it runs
  /// only while the engine is inactive AND the episode is set AND playing.
  void _syncSimTicker() {
    final running = _engineActive ||
        !state.isPlaying ||
        state.episode == null ||
        state.durationSeconds <= 0;
    if (running) {
      _simTicker?.cancel();
      _simTicker = null;
      return;
    }
    if (_simTicker?.isActive ?? false) return;
    _simTicker = Timer.periodic(const Duration(seconds: 1), (_) => _tickSim());
  }

  void _tickSim() {
    if (!ref.mounted) return;
    final max = state.durationSeconds;
    final next = (state.positionSeconds + state.speed).round().clamp(0, max);
    if (next >= max) {
      // Episode finished in the simulated transport.
      if (state.repeat != PlayerRepeatMode.off) {
        state = state.copyWith(positionSeconds: 0);
        return;
      }
      _savePosition();
      _playRecorded = false;
      _engineActive = false;
      _simTicker?.cancel();
      _simTicker = null;
      state = const PlayerState(isPlaying: false);
      return;
    }
    state = state.copyWith(positionSeconds: next);
    // Persist progress in modest intervals (>= 30s, every 15s) so
    // "Continue Listening" survives a restart without spamming the API.
    if (next >= 30 && next % 15 == 0) _savePosition();
  }

  /// Stops playback and clears the current episode — hides the mini player.
  void stop() {
    _cancelSleepTimer();
    _simTicker?.cancel();
    _simTicker = null;
    _playRecorded = false;
    _engineActive = false;
    EcoCastAudioEngine.instance.stop();
    state = const PlayerState(isPlaying: false);
  }

  /// Called after the player page loads to seed the initial podcast.
  Future<void> seed() async {
    final repo = ref.read(podcastRepositoryProvider);
    final podcasts = await repo.getPodcasts();
    if (podcasts.isNotEmpty) {
      final episodes = await repo.getEpisodes(podcasts.first.id);
      state = PlayerState(
        podcast: podcasts.first,
        episode: episodes.isNotEmpty ? episodes.first : null,
        isPlaying: true,
      );
    }
  }

  Future<void> start(Podcast podcast, Episode episode) async {
    _playRecorded = false;
    _cancelSleepTimer();
    state = PlayerState(podcast: podcast, episode: episode, isPlaying: true);
    _syncSimTicker();
    _recordPlay();
    await _restorePosition();
    await _loadIntoEngine(podcast, episode);
  }

  /// Starts playback of [episode] at an exact [position] — the Library
  /// "Continue Listening" / history resume path. The engine (when active)
  /// seeks to the saved timestamp so playback continues where it left off.
  Future<void> resumeFrom(
    Podcast podcast,
    Episode episode,
    Duration position,
  ) async {
    _playRecorded = false;
    _cancelSleepTimer();
    final maxSeconds = episode.durationSeconds ?? 0;
    state = PlayerState(
      podcast: podcast,
      episode: episode,
      isPlaying: true,
      positionSeconds: maxSeconds > 0
          ? position.inSeconds.clamp(0, maxSeconds)
          : position.inSeconds.clamp(0, 1 << 31),
    );
    _recordPlay();
    await _loadIntoEngine(podcast, episode);
  }

  void setEpisode(Episode episode) {
    _playRecorded = false;
    _cancelSleepTimer();
    state = PlayerState(
      podcast: state.podcast,
      episode: episode,
      isPlaying: state.isPlaying,
      positionSeconds: 0,
      speed: state.speed,
      shuffle: state.shuffle,
      repeat: state.repeat,
      sleepMinutes: null,
    );
    _syncSimTicker();
    _recordPlay();
    _restorePosition();
    final podcast = state.podcast;
    if (podcast != null) _loadIntoEngine(podcast, episode);
  }

  // ── Transport ────────────────────────────────────────────────────────

  void togglePlay() {
    final wasPlaying = state.isPlaying;
    if (_engineActive) {
      final engine = EcoCastAudioEngine.instance;
      if (wasPlaying) {
        engine.pause();
        _savePosition();
      } else {
        engine.play();
      }
    } else if (wasPlaying) {
      _savePosition();
    }
    state = state.copyWith(isPlaying: !wasPlaying);
    _syncSimTicker();
  }

  void seek(double fraction) {
    final max = state.durationSeconds;
    final seconds = (fraction * max).round().clamp(0, max);
    state = state.copyWith(positionSeconds: seconds);
    if (_engineActive) {
      EcoCastAudioEngine.instance.seek(Duration(seconds: seconds));
    }
  }

  void skipBack() {
    final next = state.positionSeconds - 15;
    final seconds = next < 0 ? 0 : next;
    state = state.copyWith(positionSeconds: seconds);
    if (_engineActive) {
      EcoCastAudioEngine.instance.seek(Duration(seconds: seconds));
    }
  }

  void skipForward() {
    final next = state.positionSeconds + 15;
    final max = state.durationSeconds;
    final seconds = next > max ? max : next;
    state = state.copyWith(positionSeconds: seconds);
    if (_engineActive) {
      EcoCastAudioEngine.instance.seek(Duration(seconds: seconds));
    }
  }

  void setSpeed(double speed) {
    state = state.copyWith(speed: speed);
    if (_engineActive) EcoCastAudioEngine.instance.setSpeed(speed);
  }

  void setVolume(double volume) {
    state = state.copyWith(volume: volume.clamp(0.0, 2.0));
  }

  void toggleShuffle() {
    _savePosition();
    final shuffle = !state.shuffle;
    state = state.copyWith(shuffle: shuffle);
    if (_engineActive) EcoCastAudioEngine.instance.setShuffle(shuffle);
  }

  void cycleRepeat() {
    _savePosition();
    final repeat = switch (state.repeat) {
      PlayerRepeatMode.off => PlayerRepeatMode.all,
      PlayerRepeatMode.all => PlayerRepeatMode.one,
      PlayerRepeatMode.one => PlayerRepeatMode.off,
    };
    state = state.copyWith(repeat: repeat);
    if (_engineActive) {
      EcoCastAudioEngine.instance.setRepeatLoop(
        repeat == PlayerRepeatMode.all,
        repeat == PlayerRepeatMode.one,
      );
    }
  }

  // ── Queue ────────────────────────────────────────────────────────

  List<Episode> get queue => List.unmodifiable(_queue);

  final List<Episode> _queue = [];

  void addToQueue(Episode episode) {
    _queue.add(episode);
    if (ref.mounted) state = state.copyWith();
  }

  void removeFromQueue(Episode episode) {
    _queue.removeWhere((e) => e.id == episode.id);
    if (ref.mounted) state = state.copyWith();
  }

  void clearQueue() {
    _queue.clear();
    if (ref.mounted) state = state.copyWith();
  }

  void moveInQueue(int oldIndex, int newIndex) {
    if (oldIndex < 0 || oldIndex >= _queue.length) return;
    if (newIndex < 0 || newIndex >= _queue.length) return;
    final item = _queue.removeAt(oldIndex);
    _queue.insert(newIndex, item);
    if (ref.mounted) state = state.copyWith();
  }

  // ── Sleep timer ─────────────────────────────────────────────────────

  /// Sets the sleep timer. `null` turns it off, `-1` = end of episode,
  /// otherwise a duration in minutes.
  void setSleepTimer(int? minutes) {
    _cancelSleepTimer();
    state = state.copyWith(sleepMinutes: minutes);
    if (minutes == null) return;
    if (minutes == -1) {
      final remaining = (state.durationSeconds - state.positionSeconds)
          .clamp(1, 1 << 31);
      _sleepTimer = Timer(Duration(seconds: remaining), _pauseForSleep);
    } else if (minutes > 0) {
      _sleepTimer = Timer(Duration(minutes: minutes), _pauseForSleep);
    }
  }

  void _pauseForSleep() {
    _sleepTimer = null;
    if (!ref.mounted) return;
    if (_engineActive) EcoCastAudioEngine.instance.pause();
    state = state.copyWith(isPlaying: false, sleepMinutes: null);
    _syncSimTicker();
    _savePosition();
  }

  void _cancelSleepTimer() {
    _sleepTimer?.cancel();
    _sleepTimer = null;
  }

  // ── Engine ──────────────────────────────────────────────────────────

  /// Loads the episode (and its podcast queue) into the audio engine so
  /// playback is real. Falls back to the simulated transport silently when
  /// there is no streamable URL or the platform has no audio backend.
  Future<void> _loadIntoEngine(Podcast podcast, Episode episode) async {
    _engineActive = false;
    _syncSimTicker();
    final audioUrl = episode.audioUrl;
    if (audioUrl == null || audioUrl.isEmpty) return;

    final engine = EcoCastAudioEngine.instance;
    try {
      await engine.init();
      final handler = engine.handler;
      if (handler == null) return;

      // Build the queue from the podcast's episodes (fall back to just the
      // current episode when the catalog lookup fails).
      List<Episode> queue;
      try {
        queue = await ref.read(podcastRepositoryProvider).getEpisodes(podcast.id);
      } catch (_) {
        queue = [episode];
      }
      if (!queue.any((e) => e.id == episode.id)) queue = [episode, ...queue];

      final streamable = queue.where((e) => e.audioUrl != null).toList();
      final startIndex = streamable.indexWhere((e) => e.id == episode.id);
      if (startIndex < 0) return;

      final coverUrl = podcast.cover.isEmpty
          ? null
          : 'https://images.unsplash.com/photo-${podcast.cover}'
              '?w=496&h=496&fit=crop&auto=format';

      await handler.playSequence(
        [
          for (final e in streamable)
            engine.mediaItemFor(
              audioUrl: e.audioUrl!,
              title: e.title,
              artist: podcast.title,
              coverUrl: coverUrl,
              episodeId: e.id,
              durationSeconds: e.durationSeconds,
            ),
        ],
        startIndex: startIndex,
      );

      // Re-apply the user's transport settings.
      await handler.applyTransport(
        speed: state.speed,
        shuffle: state.shuffle,
        loopMode: switch (state.repeat) {
          PlayerRepeatMode.one => ja.LoopMode.one,
          PlayerRepeatMode.all => ja.LoopMode.all,
          PlayerRepeatMode.off => ja.LoopMode.off,
        },
      );

      _engineActive = true;

      // Restore the resume position (already restored into state).
      final resume = state.positionSeconds;
      if (resume >= 30) {
        await engine.seek(Duration(seconds: resume));
      }
    } catch (e) {
      debugPrint('[player] engine load failed: $e');
      _engineActive = false;
    }
    _syncSimTicker();
  }

  // ── Persistence ────────────────────────────────────────────────────

  /// Records one play for the current episode (increments counts) and then
  /// restores any saved resume position.
  Future<void> _recordPlay() async {
    final episode = state.episode;
    final episodeId = episode?.id;
    if (episodeId == null || _playRecorded) return;
    _playRecorded = true;
    try {
      final repo = ref.read(podcastRepositoryProvider);
      await repo.recordPlay(episodeId, duration: _durationOf(episode));
    } catch (_) {
      // Play recording is best-effort; never block playback on it.
    }
  }

  Future<void> _restorePosition() async {
    final episode = state.episode;
    final episodeId = episode?.id;
    if (episodeId == null) return;
    try {
      final repo = ref.read(podcastRepositoryProvider);
      final resume = await repo.getResumePosition(episodeId);
      if (!ref.mounted) return;
      final max = state.durationSeconds;
      final seconds = resume.inSeconds.clamp(0, max);
      // Only restore meaningful progress (>= 30s) so episodes don't restart
      // in the middle for a fresh listener.
      state = state.copyWith(positionSeconds: seconds >= 30 ? seconds : 0);
    } catch (_) {
      // Fall back to the start position when the lookup fails.
    }
  }

  /// Saves the current position without touching play counters.
  Future<void> _savePosition() async {
    final episode = state.episode;
    final episodeId = episode?.id;
    if (episodeId == null || state.positionSeconds < 30) return;
    try {
      final repo = ref.read(podcastRepositoryProvider);
      await repo.savePosition(
        episodeId,
        position: Duration(seconds: state.positionSeconds),
        duration: _durationOf(episode),
      );
    } catch (_) {
      // Best-effort persistence.
    }
  }

  Duration _durationOf(Episode? episode) =>
      Duration(seconds: state.durationSeconds);
}
