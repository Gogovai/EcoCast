import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart' as ja;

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
    this.volumeBoostLevel = 0,
    this.intelligentSpeedEnabled = false,
    this.currentAd,
    this.isPlayingAd = false,
    this.adQueue = const [],
    this.midRollTriggered = const {},
    this.isLiked = false,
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
    int? volumeBoostLevel,
    bool? intelligentSpeedEnabled,
    Ad? currentAd,
    bool? isPlayingAd,
    List<Ad>? adQueue,
    Set<double>? midRollTriggered,
    bool? isLiked,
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
      volumeBoostLevel: volumeBoostLevel ?? this.volumeBoostLevel,
      intelligentSpeedEnabled:
          intelligentSpeedEnabled ?? this.intelligentSpeedEnabled,
      currentAd: currentAd ?? this.currentAd,
      isPlayingAd: isPlayingAd ?? this.isPlayingAd,
      adQueue: adQueue ?? this.adQueue,
      midRollTriggered: midRollTriggered ?? this.midRollTriggered,
      isLiked: isLiked ?? this.isLiked,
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

  /// Silence gaps detected from waveform data for the current episode.
  List<SilenceGap> _silenceGaps = const [];

  /// Index into [_silenceGaps] of the next gap to potentially skip.
  int _nextGapIndex = 0;

  /// Whether the player is currently restoring an ad (prevents re-entrant).
  bool _restoringAd = false;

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
      EngagementTracker.instance.dispose();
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
      final seconds =
          position.inSeconds.clamp(0, state.durationSeconds);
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
      if (state.repeat != PlayerRepeatMode.off) return;
      _recordEngagement('complete');
      // Record ad completion if an ad was playing.
      if (state.isPlayingAd && state.currentAd != null) {
        try {
          final adRepo = ref.read(adRepositoryProvider);
          adRepo.recordImpression(
            state.currentAd!.id,
            state.episode?.id?.toString(),
            'complete',
          );
        } catch (_) {}
      }
      _playRecorded = false;
      _engineActive = false;
      _syncSimTicker();
      // Play post-roll ad if available.
      if (state.adQueue.isNotEmpty && !_restoringAd) {
        _playPostRollAd();
      }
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
    var next = (state.positionSeconds + state.speed).round().clamp(0, max);

    // Intelligent Speed: skip silence gaps in simulated transport too.
    if (state.intelligentSpeedEnabled &&
        _nextGapIndex < _silenceGaps.length) {
      final gap = _silenceGaps[_nextGapIndex];
      if (next >= gap.start && next < gap.end) {
        next = gap.end.ceil().clamp(0, max);
      }
      while (_nextGapIndex < _silenceGaps.length &&
          _silenceGaps[_nextGapIndex].end <= next) {
        _nextGapIndex++;
      }
    }

    if (next >= max) {
      // Episode finished in the simulated transport.
      if (state.repeat != PlayerRepeatMode.off) {
        state = state.copyWith(positionSeconds: 0);
        return;
      }
      _recordEngagement('complete');
      _savePosition();
      _playRecorded = false;
      _engineActive = false;
      _simTicker?.cancel();
      _simTicker = null;
      // Play post-roll ad if available.
      if (state.adQueue.isNotEmpty && !_restoringAd) {
        _playPostRollAd();
      }
      state = const PlayerState(isPlaying: false);
      return;
    }
    state = state.copyWith(positionSeconds: next);
    // Persist progress in modest intervals (>= 30s, every 15s) so
    // "Continue Listening" survives a restart without spamming the API.
    if (next >= 30 && next % 15 == 0) _savePosition();

    // Ad Marketplace: check mid-roll thresholds in simulated transport.
    if (!state.isPlayingAd) _checkMidRollAds();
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
    _silenceGaps = const [];
    _nextGapIndex = 0;
    state = PlayerState(
      podcast: podcast,
      episode: episode,
      isPlaying: true,
      intelligentSpeedEnabled: state.intelligentSpeedEnabled,
    );
    _syncSimTicker();
    _recordPlay();
    _recordEngagement('play');
    await _restorePosition();
    await _loadIntoEngine(podcast, episode);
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
    _playRecorded = false;
    _cancelSleepTimer();
    _silenceGaps = const [];
    _nextGapIndex = 0;
    final maxSeconds = episode.durationSeconds ?? 0;
    state = PlayerState(
      podcast: podcast,
      episode: episode,
      isPlaying: true,
      positionSeconds: maxSeconds > 0
          ? position.inSeconds.clamp(0, maxSeconds)
          : position.inSeconds.clamp(0, 1 << 31),
      intelligentSpeedEnabled: state.intelligentSpeedEnabled,
    );
    _recordPlay();
    _recordEngagement('play');
    await _loadIntoEngine(podcast, episode);
    if (state.intelligentSpeedEnabled) _loadSilenceGaps();
    final episodeUuid = episode.id?.toString();
    if (episodeUuid != null) _loadAdsForEpisode(episodeUuid);
  }

  void setEpisode(Episode episode) {
    _playRecorded = false;
    _cancelSleepTimer();
    _silenceGaps = const [];
    _nextGapIndex = 0;
    state = PlayerState(
      podcast: state.podcast,
      episode: episode,
      isPlaying: state.isPlaying,
      positionSeconds: 0,
      speed: state.speed,
      shuffle: state.shuffle,
      repeat: state.repeat,
      sleepMinutes: null,
      intelligentSpeedEnabled: state.intelligentSpeedEnabled,
    );
    _syncSimTicker();
    _recordPlay();
    _restorePosition();
    final podcast = state.podcast;
    if (podcast != null) {
      _loadIntoEngine(podcast, episode);
      if (state.intelligentSpeedEnabled) _loadSilenceGaps();
    }
    final episodeUuid = episode.id?.toString();
    if (episodeUuid != null) _loadAdsForEpisode(episodeUuid);
  }

  // ── Transport ────────────────────────────────────────────────────────

  void togglePlay() {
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
      _savePosition();
      _recordEngagement('pause');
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
    _recordEngagement('seek_backward');
    if (_engineActive) {
      EcoCastAudioEngine.instance.seek(Duration(seconds: seconds));
    }
  }

  void skipForward() {
    final next = state.positionSeconds + 15;
    final max = state.durationSeconds;
    final seconds = next > max ? max : next;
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
      final waveform =
          await ref.read(podcastRepositoryProvider).getWaveform(episodeId);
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
      EcoCastAudioEngine.instance
          .setVolumeBoost(VolumeBoostService.multiplierForLevel(level));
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
    if (state.isPlayingAd || state.adQueue.isEmpty) return;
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

    state = state.copyWith(
      currentAd: ad,
      isPlayingAd: true,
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

    // Play the ad audio through the engine.
    await _playAdAudio(ad);

    // After the ad finishes, resume the episode.
    _restoringAd = false;
    state = state.copyWith(
      currentAd: null,
      isPlayingAd: false,
      podcast: savedPodcast,
      episode: savedEpisode,
      positionSeconds: savedPosition,
    );
    if (_engineActive) {
      EcoCastAudioEngine.instance.seek(Duration(seconds: savedPosition));
    }
    _syncSimTicker();
  }

  /// Plays an ad's audio through the engine, awaiting completion.
  Future<void> _playAdAudio(Ad ad) async {
    final engine = EcoCastAudioEngine.instance;
    try {
      await engine.init();
      final handler = engine.handler;
      if (handler == null) {
        // Simulate ad duration when engine is unavailable.
        await Future.delayed(Duration(seconds: ad.durationSeconds));
        return;
      }
      await handler.playSequence([
        engine.mediaItemFor(
          audioUrl: ad.audioUrl,
          title: ad.title,
          artist: 'Advertisement',
          coverUrl: ad.imageUrl,
          durationSeconds: ad.durationSeconds,
        ),
      ]);
      // Wait for the ad to finish playing.
      await for (final state
          in handler.player.processingStateStream) {
        if (state == ja.ProcessingState.completed) break;
      }
    } catch (_) {
      // On error, just wait the ad duration.
      await Future.delayed(Duration(seconds: ad.durationSeconds));
    }
  }

  /// Plays the post-roll ad after the episode completes. Called from the
  /// completion handler when there are remaining ads in the queue.
  Future<void> _playPostRollAd() async {
    if (_restoringAd || state.adQueue.isEmpty) return;
    _restoringAd = true;

    final ad = state.adQueue.firstOrNull;
    if (ad == null) {
      _restoringAd = false;
      return;
    }

    state = state.copyWith(currentAd: ad, isPlayingAd: true);

    try {
      final adRepo = ref.read(adRepositoryProvider);
      await adRepo.recordImpression(
        ad.id,
        state.episode?.id?.toString(),
        'impression',
      );
    } catch (_) {}

    await _playAdAudio(ad);

    _restoringAd = false;
    state = state.copyWith(
      currentAd: null,
      isPlayingAd: false,
    );
  }

  /// Handles a user click/tap on the currently-playing ad overlay.
  void onAdClicked() {
    final ad = state.currentAd;
    if (ad == null) return;
    try {
      final adRepo = ref.read(adRepositoryProvider);
      adRepo.recordImpression(
        ad.id,
        state.episode?.id?.toString(),
        'click',
      );
    } catch (_) {}
  }

  /// Skips the current ad and resumes episode playback.
  void skipAd() {
    if (!state.isPlayingAd) return;
    final ad = state.currentAd;
    if (ad != null) {
      try {
        final adRepo = ref.read(adRepositoryProvider);
        adRepo.recordImpression(
          ad.id,
          state.episode?.id?.toString(),
          'complete',
        );
      } catch (_) {}
    }
    // Stop the ad audio and restore episode state.
    EcoCastAudioEngine.instance.stop();
    _restoringAd = false;
    final savedPosition = state.positionSeconds;
    state = state.copyWith(
      currentAd: null,
      isPlayingAd: false,
      positionSeconds: savedPosition,
    );
    if (_engineActive && state.episode != null) {
      final engine = EcoCastAudioEngine.instance;
      engine.seek(Duration(seconds: savedPosition));
    }
    _syncSimTicker();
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

      String? coverUrlFor(Episode item) {
        final cover = item.artworkUrl ?? podcast.cover;
        if (cover.isEmpty) return null;
        if (cover.startsWith('http://') || cover.startsWith('https://')) {
          return cover;
        }
        return 'https://images.unsplash.com/photo-$cover'
            '?w=496&h=496&fit=crop&auto=format';
      }

      await handler.playSequence(
        [
          for (final e in streamable)
            engine.mediaItemFor(
              audioUrl: e.audioUrl!,
              title: e.title,
              artist: podcast.id == 0 ? podcast.creator : podcast.title,
              coverUrl: coverUrlFor(e),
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

  /// Sends an engagement event to the batched tracker.
  void _recordEngagement(String eventType) {
    final episode = state.episode;
    final episodeId = episode?.id;
    if (episodeId == null) return;
    EngagementTracker.instance.record(
      eventType: eventType,
      episodeId: episodeId.toString(),
      positionSeconds: state.positionSeconds.toDouble(),
    );
  }

  Duration _durationOf(Episode? episode) =>
      Duration(seconds: state.durationSeconds);
}
