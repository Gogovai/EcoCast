import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart' as ja;

import '../../core/config/supabase_config.dart';
import '../../repositories/ad_repository.dart';
import '../../repositories/podcast_repository.dart';
import '../home/home_data.dart';
import '../podcast/podcast_data.dart';
import 'audio_engine.dart';
import 'intelligent_speed_service.dart';
import 'engagement_tracker.dart';
import 'volume_boost_service.dart';

// ═══════════════════════════════════════════════════════════════════
// Shared playback state for the full player and the floating mini player.
//
// The repository provides the data; the provider manages the UI state
// (play/pause, current episode, progress, speed, shuffle, repeat, sleep
// timer). When the current episode has a real streaming URL the provider
// drives the [EcoCastAudioEngine] (just_audio + audio_service) so audio
// actually plays, with background/lockscreen/headset controls. Episodes
// without a playable stream stay stopped and report an error.
// Positions are persisted through the repository so "Continue Listening"
// restores where the listener left off.
// ═══════════════════════════════════════════════════════════════════

final playerProvider = NotifierProvider<PlayerNotifier, PlayerState>(
  PlayerNotifier.new,
);

/// Repeat modes for the player transport.
///
/// Named `PlayerRepeatMode` (not `RepeatMode`) to avoid a name collision with
/// Flutter's own `RepeatMode` exported by `package:flutter/material.dart`.
enum PlayerRepeatMode { off, all, one }

class PlayerState {
  const PlayerState({
    this.podcast,
    this.episode,
    this.isPlaying = false,
    this.positionSeconds = 0,
    this.speed = 1.0,
    this.shuffle = false,
    this.repeat = PlayerRepeatMode.off,
    this.engineDurationSeconds,
    this.sleepMinutes,
    this.volume = 1.0,
    this.volumeBoostLevel = 0,
    this.intelligentSpeedEnabled = false,
    this.currentAd,
    this.isPlayingAd = false,
    this.adQueue = const [],
    this.midRollTriggered = const {},
    this.isLiked = false,
    this.error,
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

  /// Volume boost level: 0 = Off, 1 = Low, 2 = Med, 3 = High.
  final int volumeBoostLevel;

  /// When true, detected silence gaps are automatically skipped during
  /// playback (Podbean-style "Intelligent Speed").
  final bool intelligentSpeedEnabled;

  /// The ad currently being played (null when no ad is playing).
  final Ad? currentAd;

  /// Whether the player is currently playing an ad (not the episode).
  final bool isPlayingAd;

  /// Ads queued for the current episode, ordered by placement position.
  final List<Ad> adQueue;

  /// Set of mid-roll trigger thresholds (0.25, 0.5, 0.75) already fired
  /// for the current episode so each triggers only once.
  final Set<double> midRollTriggered;

  /// Whether the current episode is liked/favorited.
  final bool isLiked;
  final String? error;

  /// Duration derived from the engine, the episode's exact duration, or the
  /// episode's "N min" label (in that order).
  int get durationSeconds {
    final engine = engineDurationSeconds;
    if (engine != null && engine > 0) return engine;
    final exact = episode?.durationSeconds;
    if (exact != null && exact > 0) return exact;
    final minutes = int.tryParse(episode?.duration.split(' ').first ?? '');
    return (minutes ?? 0) * 60;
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
    int? volumeBoostLevel,
    bool? intelligentSpeedEnabled,
    Ad? currentAd,
    bool? isPlayingAd,
    List<Ad>? adQueue,
    Set<double>? midRollTriggered,
    bool? isLiked,
    String? error,
    bool clearError = false,
  }) {
    return PlayerState(
      podcast: podcast ?? this.podcast,
      episode: episode ?? this.episode,
      isPlaying: isPlaying ?? this.isPlaying,
      positionSeconds: positionSeconds ?? this.positionSeconds,
      speed: speed ?? this.speed,
      shuffle: shuffle ?? this.shuffle,
      repeat: repeat ?? this.repeat,
      engineDurationSeconds:
          engineDurationSeconds ?? this.engineDurationSeconds,
      sleepMinutes: sleepMinutes ?? this.sleepMinutes,
      volume: volume ?? this.volume,
      volumeBoostLevel: volumeBoostLevel ?? this.volumeBoostLevel,
      intelligentSpeedEnabled:
          intelligentSpeedEnabled ?? this.intelligentSpeedEnabled,
      currentAd: currentAd ?? this.currentAd,
      isPlayingAd: isPlayingAd ?? this.isPlayingAd,
      adQueue: adQueue ?? this.adQueue,
      midRollTriggered: midRollTriggered ?? this.midRollTriggered,
      isLiked: isLiked ?? this.isLiked,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

class PlayerNotifier extends Notifier<PlayerState> {
  int _playbackGeneration = 0;

  bool _isCurrentPlayback(int generation) =>
      ref.mounted && generation == _playbackGeneration;
  /// True once the current episode's play has been recorded (counts once).
  bool _playRecorded = false;

  /// True when the audio engine loaded the current episode.
  bool _engineActive = false;

  StreamSubscription<Duration>? _posSub;
  StreamSubscription<Duration>? _durSub;
  StreamSubscription<bool>? _playSub;
  StreamSubscription<void>? _completedSub;
  Timer? _sleepTimer;

  /// Silence gaps detected from waveform data for the current episode.
  List<SilenceGap> _silenceGaps = const [];

  /// Index into [_silenceGaps] of the next gap to potentially skip.
  int _nextGapIndex = 0;

  /// Whether the player is currently restoring an ad (prevents re-entrant).
  bool _restoringAd = false;

  /// Monotonic token for the active ad session. Skipping an ad, stopping the
  /// player, or loading another episode bumps it so the pending ad
  /// continuation can never overwrite the state the listener moved on to.
  int _adSession = 0;

  /// Resolves the in-flight [_playAdAudio] wait. Cancelling a session
  /// completes it as not-finished instead of hanging until some later
  /// `completed` event that the cancelled ad will never emit.
  Completer<bool>? _adWait;

  /// Serializes engine loads (episodes, ads, resumes) so a late-finishing
  /// load can never overwrite the one that superseded it.
  Future<void> _engineQueue = Future<void>.value();

  /// Queues [load] behind any in-flight engine load.
  Future<T> _enqueueEngineLoad<T>(Future<T> Function() load) {
    final result = _engineQueue.then((_) => load());
    _engineQueue = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  /// Invalidates the active ad session, if any: the pending wait resolves as
  /// not-finished and its continuation stops touching player state.
  void _cancelAdSession() {
    _adSession++;
    final wait = _adWait;
    _adWait = null;
    if (wait != null && !wait.isCompleted) wait.complete(false);
    _restoringAd = false;
  }

  @override
  PlayerState build() {
    // The player is constructed when entering a Live Room solely to pause
    // playback. This must not eagerly instantiate a podcast repository,
    // which can be unavailable before Supabase is configured.
    // Episode operations read that repository only when they need it.
    ref.onDispose(() {
      _sleepTimer?.cancel();
      _posSub?.cancel();
      _durSub?.cancel();
      _playSub?.cancel();
      _completedSub?.cancel();
      EngagementTracker.instance.dispose();
    });
    _attachEngineStreams();
    return const PlayerState();
  }

  /// Subscribes to the engine's position / duration / playing streams so
  /// the UI (and mini player) track real playback. The engine is inert on
  /// platforms/tests where audio_service is unavailable, so these streams
  /// simply never emit there.
  void _attachEngineStreams() {
    final engine = EcoCastAudioEngine.instance;
    _posSub = engine.positionStream.listen((position) {
      if (!ref.mounted) return;
      final seconds = position.inSeconds.clamp(0, state.durationSeconds);
      state = state.copyWith(positionSeconds: seconds);

      // Intelligent Speed: auto-skip past silence gaps.
      if (state.intelligentSpeedEnabled &&
          _nextGapIndex < _silenceGaps.length) {
        final gap = _silenceGaps[_nextGapIndex];
        // If the player has entered a silence gap, seek to its end.
        if (seconds >= gap.start && seconds < gap.end) {
          final seekTo = gap.end.ceil().clamp(0, state.durationSeconds);
          EcoCastAudioEngine.instance.seek(Duration(seconds: seekTo));
          state = state.copyWith(positionSeconds: seekTo);
        }
        // Advance the index past any gaps we've moved beyond.
        while (_nextGapIndex < _silenceGaps.length &&
            _silenceGaps[_nextGapIndex].end <= seconds) {
          _nextGapIndex++;
        }
      }

      // Ad Marketplace: check mid-roll thresholds.
      if (!state.isPlayingAd) _checkMidRollAds();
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
      if (!_engineActive || state.isPlayingAd || _restoringAd) return;
      if (state.repeat != PlayerRepeatMode.off) return;
      _recordEngagement('complete');
      _playRecorded = false;
      _engineActive = false;
      // Play post-roll ad if available.
      if (state.adQueue.isNotEmpty && !_restoringAd) {
        unawaited(_playPostRollAd());
        return;
      }
      state = const PlayerState(isPlaying: false);
    });
  }

  // ── Transport state ─────────────────────────────────────────────────

  /// Give the live voice conversation exclusive audible focus. The selected
  /// episode remains available in the mini player, paused for a manual resume
  /// after the listener leaves Live. Pending loads/ad continuations are also
  /// invalidated so they cannot restart podcast audio behind LiveKit.
  void pauseForLiveRoom() {
    _playbackGeneration++;
    _cancelAdSession();
    final wasPlaying = state.isPlaying;
    final engine = EcoCastAudioEngine.instance;
    engine.setLiveRoomActive(true);
    unawaited(engine.pause());
    if (wasPlaying) {
      _recordEngagement('pause');
      unawaited(_savePosition());
    }
    if (state.isPlaying) state = state.copyWith(isPlaying: false);
  }

  /// Stops playback and clears the current episode — hides the mini player.
  void stop() {
    _playbackGeneration++;
    _cancelSleepTimer();
    _cancelAdSession();
    _playRecorded = false;
    _engineActive = false;
    EcoCastAudioEngine.instance.stop();
    // A pending engine load may complete after the immediate stop.
    unawaited(_enqueueEngineLoad(() => EcoCastAudioEngine.instance.stop()));
    state = const PlayerState(isPlaying: false);
  }

  /// Called after the player page loads to seed the initial podcast.
  Future<void> seed() async {
    final repo = ref.read(podcastRepositoryProvider);
    final podcasts = await repo.getPodcasts();
    if (podcasts.isNotEmpty) {
      final episodes = await repo.getEpisodes(podcasts.first.id);
      if (episodes.isNotEmpty) {
        await start(podcasts.first, episodes.first);
      } else {
        state = PlayerState(
          podcast: podcasts.first,
          error: 'This podcast has no playable episodes yet.',
        );
      }
    }
  }

  Future<void> start(Podcast podcast, Episode episode) async {
    if (EcoCastAudioEngine.instance.liveRoomActive) return;
    final generation = ++_playbackGeneration;
    _playRecorded = false;
    _cancelSleepTimer();
    _silenceGaps = const [];
    _nextGapIndex = 0;
    state = PlayerState(
      podcast: podcast,
      episode: episode,
      isPlaying: false,
      intelligentSpeedEnabled: state.intelligentSpeedEnabled,
      error: null,
    );
    await _restorePosition();
    if (!_isCurrentPlayback(generation)) return;
    final loaded = await _loadIntoEngine(podcast, episode);
    if (!loaded || !_isCurrentPlayback(generation)) return;
    state = state.copyWith(isPlaying: true, clearError: true);
    _recordPlay();
    _recordEngagement('play');
    if (state.intelligentSpeedEnabled) _loadSilenceGaps();
    // Load ads for the episode (pre-roll + mid-roll + post-roll).
    final episodeUuid = episode.id?.toString();
    if (episodeUuid != null) _loadAdsForEpisode(episodeUuid);
  }

  /// Starts playback of [episode] at an exact [position] — the Library
  /// "Continue Listening" / history resume path. The engine (when active)
  /// seeks to the saved timestamp so playback continues where it left off.
  Future<void> resumeFrom(
    Podcast podcast,
    Episode episode,
    Duration position,
  ) async {
    if (EcoCastAudioEngine.instance.liveRoomActive) return;
    final generation = ++_playbackGeneration;
    _playRecorded = false;
    _cancelSleepTimer();
    _silenceGaps = const [];
    _nextGapIndex = 0;
    final maxSeconds = episode.durationSeconds ?? 0;
    state = PlayerState(
      podcast: podcast,
      episode: episode,
      isPlaying: false,
      positionSeconds: maxSeconds > 0
          ? position.inSeconds.clamp(0, maxSeconds)
          : position.inSeconds.clamp(0, 1 << 31),
      intelligentSpeedEnabled: state.intelligentSpeedEnabled,
      error: null,
    );
    final loaded = await _loadIntoEngine(podcast, episode);
    if (!loaded || !_isCurrentPlayback(generation)) return;
    state = state.copyWith(isPlaying: true, clearError: true);
    _recordPlay();
    _recordEngagement('play');
    if (state.intelligentSpeedEnabled) _loadSilenceGaps();
    final episodeUuid = episode.id?.toString();
    if (episodeUuid != null) _loadAdsForEpisode(episodeUuid);
  }

  Future<void> setEpisode(Episode episode) async {
    if (EcoCastAudioEngine.instance.liveRoomActive) return;
    final generation = ++_playbackGeneration;
    _playRecorded = false;
    _cancelSleepTimer();
    _silenceGaps = const [];
    _nextGapIndex = 0;
    final podcast = state.podcast;
    final shouldPlay = podcast != null;
    _engineActive = false;
    unawaited(
      _enqueueEngineLoad(() => EcoCastAudioEngine.instance.stop()),
    );
    state = PlayerState(
      podcast: podcast,
      episode: episode,
      isPlaying: false,
      positionSeconds: 0,
      speed: state.speed,
      shuffle: state.shuffle,
      repeat: state.repeat,
      sleepMinutes: null,
      intelligentSpeedEnabled: state.intelligentSpeedEnabled,
      error: null,
    );
    if (podcast == null || !shouldPlay) return;
    final loaded = await _loadIntoEngine(podcast, episode);
    if (!loaded || !_isCurrentPlayback(generation)) return;
    state = state.copyWith(isPlaying: true, clearError: true);
    _recordPlay();
    _recordEngagement('play');
    if (state.intelligentSpeedEnabled) _loadSilenceGaps();
    final episodeUuid = episode.id?.toString();
    if (episodeUuid != null) _loadAdsForEpisode(episodeUuid);
  }

  // ── Transport ────────────────────────────────────────────────────────

  void togglePlay() {
    if (EcoCastAudioEngine.instance.liveRoomActive) return;
    final wasPlaying = state.isPlaying;
    if (_engineActive) {
      final engine = EcoCastAudioEngine.instance;
      if (wasPlaying) {
        engine.pause();
        _savePosition();
        _recordEngagement('pause');
      } else {
        engine.play();
        _recordEngagement('play');
      }
    } else if (wasPlaying) {
      state = state.copyWith(
        isPlaying: false,
        error: state.error ?? 'Audio is not available for this episode.',
      );
      return;
    } else {
      final podcast = state.podcast;
      final episode = state.episode;
      if (podcast != null && episode != null) {
        unawaited(
          resumeFrom(
            podcast,
            episode,
            Duration(seconds: state.positionSeconds),
          ),
        );
      }
      return;
    }
    state = state.copyWith(isPlaying: !wasPlaying);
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
    _recordEngagement('seek_backward');
    if (_engineActive) {
      EcoCastAudioEngine.instance.seek(Duration(seconds: seconds));
    }
  }

  bool _advancing = false;

  Future<void> nextEpisode() async {
    final podcast = state.podcast;
    final current = state.episode;
    if (_advancing || podcast == null || current == null || state.isPlayingAd) return;
    _advancing = true;
    final generation = _playbackGeneration;
    try {
      final repo = ref.read(podcastRepositoryProvider);
      if (podcast.id > 0) {
        final show = await repo.getEpisodes(podcast.id).catchError((_) => <Episode>[]);
        if (!_isCurrentPlayback(generation)) return;
        final index = show.indexWhere((e) => e.id == current.id);
        for (final item in show.skip(index + 1)) {
          if (canAdvanceTo(current,item)) {
            await start(podcast,item);
            return;
          }
        }
      }
      final feed = await repo.getNewEpisodes(limit: 30);
      if (!_isCurrentPlayback(generation)) return;
      final index = feed.indexWhere((e) => e.episode.id == current.id);
      for (var i = 1; i <= feed.length; i++) {
        final item = feed[(index + i) % feed.length];
        if (canAdvanceTo(current,item.episode)) {
          await start(item.podcast,item.episode);
          return;
        }
      }
      if (ref.mounted) state = state.copyWith(error: 'No other episodes available.');
    } catch (_) {
      if (_isCurrentPlayback(generation)) state = state.copyWith(error: 'Unable to play the next episode.');
    } finally {
      _advancing = false;
    }
  }

  void skipForward() {
    final next = state.positionSeconds + 15;
    final max = state.engineDurationSeconds ?? state.durationSeconds;
    final seconds = max > 0 && next > max ? max : next;
    state = state.copyWith(positionSeconds: seconds);
    _recordEngagement('seek_forward');
    if (_engineActive) {
      EcoCastAudioEngine.instance.seek(Duration(seconds: seconds));
    }
  }

  void setSpeed(double speed) {
    state = state.copyWith(speed: speed);
    _recordEngagement('speed_change');
    if (_engineActive) EcoCastAudioEngine.instance.setSpeed(speed);
  }

  void setVolume(double volume) {
    state = state.copyWith(volume: volume.clamp(0.0, 2.0));
  }

  /// Toggles Intelligent Speed (silence removal). When enabled, waveform
  /// data is scanned for dead-air gaps and the player auto-seeks past them.
  void toggleIntelligentSpeed() {
    final next = !state.intelligentSpeedEnabled;
    state = state.copyWith(intelligentSpeedEnabled: next);
    if (next) {
      _loadSilenceGaps();
    } else {
      _silenceGaps = const [];
      _nextGapIndex = 0;
    }
  }

  /// Loads silence gaps from the current episode's waveform data.
  Future<void> _loadSilenceGaps() async {
    final episodeId = state.episode?.id;
    if (episodeId == null) return;
    try {
      final waveform = await ref
          .read(podcastRepositoryProvider)
          .getWaveform(episodeId);
      if (!ref.mounted) return;
      _silenceGaps = IntelligentSpeedService.detectGaps(
        waveform,
        durationSeconds: state.durationSeconds,
      );
      _nextGapIndex = 0;
    } catch (_) {
      _silenceGaps = const [];
      _nextGapIndex = 0;
    }
  }

  /// Cycles volume boost: Off -> Low -> Med -> High -> Off.
  void cycleVolumeBoost() {
    final next = (state.volumeBoostLevel + 1) % 4;
    setVolumeBoostLevel(next);
  }

  /// Sets the volume boost level directly (0 = Off, 1 = Low, 2 = Med, 3 = High).
  void setVolumeBoostLevel(int level) {
    state = state.copyWith(volumeBoostLevel: level.clamp(0, 3));
    if (_engineActive) {
      EcoCastAudioEngine.instance.setVolumeBoost(
        VolumeBoostService.multiplierForLevel(level),
      );
    }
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

  void toggleLike() {
    final liked = !state.isLiked;
    state = state.copyWith(isLiked: liked);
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
      final remaining = (state.durationSeconds - state.positionSeconds).clamp(
        1,
        1 << 31,
      );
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
    _savePosition();
  }

  void _cancelSleepTimer() {
    _sleepTimer?.cancel();
    _sleepTimer = null;
  }

  // ── Ad Marketplace ─────────────────────────────────────────────────

  /// Fetches and queues ads for the current episode. Called when playback
  /// starts or when the episode changes. Separates pre-roll, mid-roll, and
  /// post-roll placements.
  Future<void> _loadAdsForEpisode(String episodeId) async {
    try {
      final adRepo = ref.read(adRepositoryProvider);
      final ads = await adRepo.getAdsForEpisode(episodeId);
      if (!ref.mounted || ads.isEmpty) return;
      state = state.copyWith(adQueue: ads);
    } catch (_) {
      // Ad loading is best-effort; never block episode playback.
    }
  }

  /// Called during playback to check whether a mid-roll ad should fire at
  /// the 25%, 50%, or 75% thresholds. Returns immediately if an ad is
  /// already playing or if the threshold was already triggered.
  void _checkMidRollAds() {
    if (!_engineActive || state.isPlayingAd || state.adQueue.isEmpty) return;
    if (state.durationSeconds <= 0) return;
    final fraction = state.progress;
    const thresholds = [0.25, 0.5, 0.75];
    for (final t in thresholds) {
      if (fraction >= t && !state.midRollTriggered.contains(t)) {
        _triggerMidRollAd(t);
        return;
      }
    }
  }

  /// Triggers a mid-roll ad at the given [threshold]. Pauses episode
  /// playback, plays the ad, then resumes the episode.
  Future<void> _triggerMidRollAd(double threshold) async {
    if (_restoringAd) return;
    _restoringAd = true;
    final session = ++_adSession;

    // Pick the first ad from the queue that qualifies as mid-roll.
    final ad = state.adQueue.firstOrNull;
    if (ad == null) {
      _restoringAd = false;
      return;
    }

    final newTriggered = Set<double>.from(state.midRollTriggered)
      ..add(threshold);
    final savedPosition = state.positionSeconds;
    final savedEpisode = state.episode;
    final savedPodcast = state.podcast;

    _engineActive = false;
    state = state.copyWith(
      currentAd: ad,
      isPlayingAd: true,
      isPlaying: false,
      midRollTriggered: newTriggered,
    );

    // Record impression.
    try {
      final adRepo = ref.read(adRepositoryProvider);
      await adRepo.recordImpression(
        ad.id,
        savedEpisode?.id?.toString(),
        'impression',
      );
    } catch (_) {}

    _engineActive = false;
    final adCompleted = await _playAdAudio(ad, session: session);
    // The listener skipped the ad, stopped playback, or started another
    // episode while the ad was playing: that path already owns the state, so
    // this continuation must not resurrect the saved episode or reload the
    // engine underneath it.
    if (session != _adSession || !ref.mounted) return;

    if (adCompleted) {
      await _recordAdCompletion(ad, savedEpisode);
    } else {
      state = state.copyWith(error: 'The advertisement could not be played.');
    }

    _restoringAd = false;
    state = state.copyWith(
      currentAd: null,
      isPlayingAd: false,
      podcast: savedPodcast,
      episode: savedEpisode,
      positionSeconds: savedPosition,
    );
    if (adCompleted && savedPodcast != null && savedEpisode != null) {
      final resumed = await _loadIntoEngine(savedPodcast, savedEpisode);
      if (!resumed || !ref.mounted) return;
      EcoCastAudioEngine.instance.seek(Duration(seconds: savedPosition));
      state = state.copyWith(isPlaying: true, clearError: true);
      _recordEngagement('play');
    }
  }

  /// Plays an ad and reports success only when the real audio engine finishes.
  ///
  /// [session] identifies the caller's ad session. When the session is
  /// cancelled ([skipAd], [stop], or another episode load) this resolves as
  /// not-finished instead of waiting for a `completed` event the cancelled ad
  /// will never emit.
  Future<bool> _playAdAudio(Ad ad, {required int session}) =>
      _enqueueEngineLoad(() => _playAdAudioNow(ad, session: session));

  Future<bool> _playAdAudioNow(Ad ad, {required int session}) async {
    if (ad.audioUrl.isEmpty) return false;
    if (session != _adSession) return false;
    final engine = EcoCastAudioEngine.instance;
    try {
      await engine.init();
      final handler = engine.handler;
      if (handler == null) return false;
      if (session != _adSession) return false;
      await handler.playSequence([
        engine.mediaItemFor(
          audioUrl: ad.audioUrl,
          title: ad.title,
          artist: 'Advertisement',
          coverUrl: ad.imageUrl,
          durationSeconds: ad.durationSeconds,
        ),
      ]);
      if (session != _adSession) return false;

      // Wait for the ad to finish playing.
      final wait = Completer<bool>();
      _adWait = wait;
      final completionSub = handler.player.processingStateStream.listen((s) {
        if (s == ja.ProcessingState.completed && !wait.isCompleted) {
          wait.complete(true);
        }
      });
      try {
        return await wait.future;
      } finally {
        await completionSub.cancel();
        if (identical(_adWait, wait)) _adWait = null;
      }
    } catch (error) {
      debugPrint('[player] ad playback failed: $error');
      return false;
    }
  }

  Future<void> _recordAdCompletion(Ad ad, Episode? episode) async {
    try {
      await ref
          .read(adRepositoryProvider)
          .recordImpression(ad.id, episode?.id?.toString(), 'complete');
    } catch (error) {
      debugPrint('[player] ad completion recording failed: $error');
    }
  }

  /// Plays the post-roll ad after the episode completes. Called from the
  /// completion handler when there are remaining ads in the queue.
  Future<void> _playPostRollAd() async {
    if (_restoringAd || state.adQueue.isEmpty) return;
    _restoringAd = true;
    final session = ++_adSession;

    final ad = state.adQueue.firstOrNull;
    if (ad == null) {
      _restoringAd = false;
      return;
    }

    state = state.copyWith(
      currentAd: ad,
      isPlayingAd: true,
      isPlaying: false,
    );

    try {
      final adRepo = ref.read(adRepositoryProvider);
      await adRepo.recordImpression(
        ad.id,
        state.episode?.id?.toString(),
        'impression',
      );
    } catch (_) {}

    _engineActive = false;
    final completed = await _playAdAudio(ad, session: session);
    if (session != _adSession || !ref.mounted) return;
    if (completed) {
      await _recordAdCompletion(ad, state.episode);
    } else {
      state = state.copyWith(error: 'The advertisement could not be played.');
    }

    _restoringAd = false;
    if (!ref.mounted) return;
    state = completed
        ? const PlayerState(isPlaying: false)
        : state.copyWith(
            currentAd: null,
            isPlayingAd: false,
            isPlaying: false,
          );
  }

  /// Handles a user click/tap on the currently-playing ad overlay.
  void onAdClicked() {
    final ad = state.currentAd;
    if (ad == null) return;
    try {
      final adRepo = ref.read(adRepositoryProvider);
      adRepo.recordImpression(ad.id, state.episode?.id?.toString(), 'click');
    } catch (_) {}
  }

  /// Skips the current ad and resumes episode playback.
  Future<void> skipAd() async {
    if (!state.isPlayingAd) return;
    // Cancel the ad session first so the pending ad continuation stops
    // touching state before playback resumes.
    _cancelAdSession();
    final savedPosition = state.positionSeconds;
    final savedEpisode = state.episode;
    final savedPodcast = state.podcast;
    state = state.copyWith(
      currentAd: null,
      isPlayingAd: false,
      positionSeconds: savedPosition,
    );
    if (savedPodcast != null && savedEpisode != null && state.error == null) {
      final resumed = await _loadIntoEngine(savedPodcast, savedEpisode);
      if (!resumed || !ref.mounted) return;
      EcoCastAudioEngine.instance.seek(Duration(seconds: savedPosition));
      state = state.copyWith(isPlaying: true, clearError: true);
      _recordEngagement('play');
    } else {
      await _enqueueEngineLoad(() => EcoCastAudioEngine.instance.stop());
    }
  }

  // ── Engine ──────────────────────────────────────────────────────────

  /// Loads an episode into the real audio engine.
  ///
  /// Loading anything else cancels a pending ad session: the listener asked
  /// for this episode, not the resume that the ad was about to perform.
  Future<bool> _loadIntoEngine(Podcast podcast, Episode episode) {
    _cancelAdSession();
    final generation = _playbackGeneration;
    return _enqueueEngineLoad(() =>
        _loadIntoEngineNow(podcast, episode, generation));
  }

  Future<bool> _loadIntoEngineNow(
      Podcast podcast, Episode episode, int generation) async {
    if (!_isCurrentPlayback(generation)) return false;
    _engineActive = false;
    final audioUrl = episode.audioUrl;
    if (audioUrl == null || audioUrl.isEmpty) {
      _setPlaybackFailure('This episode does not have an audio stream yet.');
      return false;
    }

    final engine = EcoCastAudioEngine.instance;
    try {
      await engine.init();
      if (!_isCurrentPlayback(generation)) return false;
      final handler = engine.handler;
      if (handler == null) {
        _setPlaybackFailure('Audio playback is unavailable on this device.');
        return false;
      }

      // Build the queue from the podcast's episodes (fall back to just the
      // current episode when the catalog lookup fails).
      List<Episode> queue;
      try {
        queue = await ref
            .read(podcastRepositoryProvider)
            .getEpisodes(podcast.id);
      } catch (_) {
        queue = [episode];
      }
      if (!_isCurrentPlayback(generation)) return false;
      if (!queue.any((e) => e.id == episode.id)) queue = [episode, ...queue];

      final streamable = queue
          .where((e) => e.audioUrl != null && e.audioUrl!.isNotEmpty)
          .toList();
      if (!streamable.any((e) => e.id == episode.id)) {
        _setPlaybackFailure('This episode does not have an audio stream yet.');
        return false;
      }

      String? coverUrlFor(Episode item) {
        final cover = item.artworkUrl ?? podcast.cover;
        if (cover.isEmpty) return null;
        if (cover.startsWith('http://') || cover.startsWith('https://')) {
          return cover;
        }
        return 'https://images.unsplash.com/photo-$cover'
            '?w=496&h=496&fit=crop&auto=format';
      }

      // Resolve private objects only after Supabase Storage evaluates the
      // listener's current premium entitlement through RLS. Never store a
      // reusable signed URL in the episode database or expose a service key.
      final resolved = <({Episode episode, String url})>[];
      for (final item in streamable) {
        var url = item.audioUrl!;
        if (url.startsWith('premium-audio/')) {
          final client = SupabaseConfig.tryResolveClient();
          if (client == null) {
            if (item.id == episode.id) {
              throw StateError('Sign in to play subscriber-only audio.');
            }
            continue;
          }
          try {
            final path = url.substring('premium-audio/'.length);
            if (path.isEmpty || path.contains('..')) {
              throw StateError('Invalid premium audio reference.');
            }
            url = await client.storage.from('premium-audio').createSignedUrl(path, 3600);
          } catch (_) {
            if (item.id == episode.id) {
              throw StateError('Premium access is unavailable or your subscription has expired.');
            }
            // A denied premium item must not prevent free episodes in the
            // same queue from playing.
            continue;
          }
        }
        resolved.add((episode: item, url: url));
      }
      if (!_isCurrentPlayback(generation)) return false;
      final startIndex = resolved.indexWhere((entry) => entry.episode.id == episode.id);
      if (startIndex < 0) {
        throw StateError('You do not have access to this episode.');
      }
      await handler.playSequence([
        for (final entry in resolved)
          engine.mediaItemFor(
            audioUrl: entry.url,
            title: entry.episode.title,
            artist: podcast.id == 0 ? podcast.creator : podcast.title,
            coverUrl: coverUrlFor(entry.episode),
            episodeId: entry.episode.id,
            durationSeconds: entry.episode.durationSeconds,
          ),
      ], startIndex: startIndex);
      if (!_isCurrentPlayback(generation)) return false;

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

      if (!_isCurrentPlayback(generation)) return false;
      _engineActive = true;

      // Restore the resume position (already restored into state).
      final resume = state.positionSeconds;
      if (resume >= 30) {
        await engine.seek(Duration(seconds: resume));
      }
      if (!_isCurrentPlayback(generation)) return false;
      await handler.play();
      if (!_isCurrentPlayback(generation)) return false;
      _engineActive = true;
      return true;
    } catch (e) {
      if (!_isCurrentPlayback(generation)) return false;
      debugPrint('[player] engine load failed: $e');
      _engineActive = false;
      _setPlaybackFailure(
        'Could not start audio. Check your connection and try again.',
      );
      return false;
    }
  }

  void _setPlaybackFailure(String message) {
    _engineActive = false;
    state = state.copyWith(isPlaying: false, error: message);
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
    final generation = _playbackGeneration;
    final episode = state.episode;
    final episodeId = episode?.id;
    if (episodeId == null) return;
    try {
      final repo = ref.read(podcastRepositoryProvider);
      final resume = await repo.getResumePosition(episodeId);
      if (!_isCurrentPlayback(generation)) return;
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

  /// Sends an engagement event to the batched tracker.
  void _recordEngagement(String eventType) {
    final episode = state.episode;
    final episodeId = episode?.id;
    if (episodeId == null) return;
    EngagementTracker.instance.record(
      eventType: eventType,
      episodeId: episodeId,
      positionSeconds: state.positionSeconds.toDouble(),
    );
  }

  Duration _durationOf(Episode? episode) =>
      Duration(seconds: state.durationSeconds);
}

bool canAdvanceTo(Episode current, Episode candidate) =>
    candidate.id != null && candidate.id != current.id &&
    !candidate.isPremium && (candidate.audioUrl?.trim().isNotEmpty ?? false);
