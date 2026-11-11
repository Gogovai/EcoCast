import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:audio_service/audio_service.dart';
import 'package:just_audio/just_audio.dart' as ja;

/// EcoCast's audio handler — the bridge between `just_audio` (the player)
/// and `audio_service` (background playback, notification / lockscreen /
/// headset controls).
///
/// The handler owns a single [ja.AudioPlayer]. Playback starts through
/// [playSequence] (a concatenating queue of episodes); the notification,
/// lockscreen, Bluetooth, and Android Auto controls all funnel back through
/// this handler's `play` / `pause` / `seek` / `skipToNext` / `skipToPrevious`
/// callbacks, which are mapped onto the player.
class EcoCastAudioHandler extends BaseAudioHandler with SeekHandler {
  EcoCastAudioHandler() {
    _player.playbackEventStream.map(_transformEvent).pipe(playbackState);
    _player.sequenceStateStream
        .map((state) => state.currentSource?.tag as MediaItem?)
        .pipe(mediaItem);
  }

  final ja.AudioPlayer _player = ja.AudioPlayer();
  bool _liveRoomActive = false;

  ja.AudioPlayer get player => _player;

  /// The Live Room takes exclusive audible focus. A media button or pending
  /// episode load must not restart podcast audio over a voice conversation.
  void setLiveRoomActive(bool active) {
    _liveRoomActive = active;
    if (active) unawaited(_player.pause());
  }

  /// Whether the engine currently has a loaded sequence.
  bool get hasSequence => _player.sequenceState.sequence.isNotEmpty;

  /// Loads a queue of episodes (as [MediaItem]s) and starts playback at
  /// [startIndex].
  Future<void> playSequence(List<MediaItem> items, {int startIndex = 0}) async {
    if (items.isEmpty) return;
    final safeIndex = startIndex.clamp(0, items.length - 1);
    await _player.stop();
    await _player.setAudioSources(
      [
        for (final item in items)
          ja.AudioSource.uri(Uri.parse(item.id), tag: item),
      ],
      initialIndex: safeIndex,
      initialPosition: Duration.zero,
    );
    if (!_liveRoomActive) _player.play();
  }

  /// Re-applies transport settings after a fresh load.
  Future<void> applyTransport({
    double speed = 1.0,
    bool shuffle = false,
    ja.LoopMode loopMode = ja.LoopMode.off,
  }) async {
    await _player.setSpeed(speed);
    await _player.setShuffleModeEnabled(shuffle);
    await _player.setLoopMode(loopMode);
  }

  PlaybackState _transformEvent(ja.PlaybackEvent event) {
    return PlaybackState(
      controls: [
        MediaControl.skipToPrevious,
        if (_player.playing) MediaControl.pause else MediaControl.play,
        MediaControl.stop,
        MediaControl.skipToNext,
      ],
      systemActions: const {
        MediaAction.seek,
        MediaAction.seekForward,
        MediaAction.seekBackward,
      },
      androidCompactActionIndices: const [0, 1, 3],
      processingState: const {
        ja.ProcessingState.idle: AudioProcessingState.idle,
        ja.ProcessingState.loading: AudioProcessingState.loading,
        ja.ProcessingState.buffering: AudioProcessingState.buffering,
        ja.ProcessingState.ready: AudioProcessingState.ready,
        ja.ProcessingState.completed: AudioProcessingState.completed,
      }[_player.processingState]!,
      playing: _player.playing,
      updatePosition: _player.position,
      bufferedPosition: _player.bufferedPosition,
      speed: _player.speed,
      queueIndex: event.currentIndex,
    );
  }

  // ── audio_service callbacks (notification / lockscreen / headset) ────

  @override
  Future<void> play() => _liveRoomActive
      ? Future<void>.value()
      : _player.play();

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> stop() async {
    await _player.stop();
    await super.stop();
  }

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> skipToNext() => _player.seekToNext();

  @override
  Future<void> skipToPrevious() => _player.seekToPrevious();

  @override
  Future<void> setSpeed(double speed) => _player.setSpeed(speed);

  @override
  Future<void> setShuffleMode(AudioServiceShuffleMode shuffleMode) async {
    await _player.setShuffleModeEnabled(
      shuffleMode == AudioServiceShuffleMode.all,
    );
  }

  @override
  Future<void> setRepeatMode(AudioServiceRepeatMode repeatMode) async {
    final mode = switch (repeatMode) {
      AudioServiceRepeatMode.one => ja.LoopMode.one,
      AudioServiceRepeatMode.all => ja.LoopMode.all,
      AudioServiceRepeatMode.none => ja.LoopMode.off,
      _ => ja.LoopMode.off,
    };
    await _player.setLoopMode(mode);
  }

  Future<void> disposePlayer() => _player.dispose();
}

/// App-wide audio engine facade.
///
/// Initializes `audio_service` once for native background playback and
/// browser Media Session controls, re-broadcasting live player state. On
/// browsers without Media Session support, the engine uses just_audio.
class EcoCastAudioEngine {
  EcoCastAudioEngine._();

  static final EcoCastAudioEngine instance = EcoCastAudioEngine._();

  EcoCastAudioHandler? _handler;
  bool _initialized = false;
  Future<void>? _initFuture;
  bool _liveRoomActive = false;

  final StreamController<Duration> _position = StreamController.broadcast();
  final StreamController<Duration> _duration = StreamController.broadcast();
  final StreamController<bool> _playing = StreamController.broadcast();
  final StreamController<void> _completed = StreamController.broadcast();

  Stream<Duration> get positionStream => _position.stream;
  Stream<Duration> get durationStream => _duration.stream;
  Stream<bool> get playingStream => _playing.stream;

  /// Emits when playback reaches the end of the queue (loop off) — lets the
  /// mini player hide itself after playback finishes.
  Stream<void> get completedStream => _completed.stream;

  EcoCastAudioHandler? get handler => _handler;

  /// Initializes exactly once. All concurrent play requests await the same
  /// startup future instead of mistaking "initializing" for "ready".
  Future<void> init() {
    if (_initialized) return Future<void>.value();
    return _initFuture ??= _initialize().whenComplete(() {
      _initFuture = null;
    });
  }

  Future<void> _initialize() async {
    try {
      try {
        // audio_service supports Android, iOS and modern Web Media Session
        // integration. Using it on Web enables browser media controls.
        _handler = await AudioService.init(
          builder: EcoCastAudioHandler.new,
          config: const AudioServiceConfig(
            androidNotificationChannelId: 'com.ecocast.app.channel.audio',
            androidNotificationChannelName: 'EcoCast playback',
            androidNotificationOngoing: true,
            androidStopForegroundOnPause: true,
            androidNotificationIcon: 'mipmap/ic_launcher',
          ),
        );
      } catch (error) {
        if (!kIsWeb) rethrow;
        // Some browsers do not expose the Media Session service. Keep
        // foreground Web audio usable even without those optional controls.
        debugPrint('[audio_engine] Web Media Session unavailable: $error');
        _handler = EcoCastAudioHandler();
      }
      _handler!.setLiveRoomActive(_liveRoomActive);
      _handler!.player.positionStream.listen(_position.add);
      _handler!.player.durationStream.listen((d) {
        if (d != null) _duration.add(d);
      });
      _handler!.player.playerStateStream.listen((s) => _playing.add(s.playing));
      _handler!.player.processingStateStream.listen((s) {
        if (s == ja.ProcessingState.completed) _completed.add(null);
      });
      _initialized = true;
    } catch (e) {
      debugPrint('[audio_engine] init failed: $e');
      _initialized = false;
    }
  }

  /// Suspend podcast audio for a Live Room without clearing the episode,
  /// queue or listening position. Leaving live never auto-resumes playback.
  void setLiveRoomActive(bool active) {
    _liveRoomActive = active;
    _handler?.setLiveRoomActive(active);
  }

  bool get liveRoomActive => _liveRoomActive;

  Future<void> play() async {
    if (!_initialized) await init();
    await _handler?.play();
  }

  Future<void> pause() async => _handler?.pause();
  Future<void> stop() async => _handler?.stop();

  Future<void> seek(Duration position) async => _handler?.seek(position);

  Future<void> setSpeed(double speed) async => _handler?.setSpeed(speed);

  /// Sets the output volume multiplier (1.0 = normal, >1.0 = boost).
  Future<void> setVolumeBoost(double multiplier) async {
    _handler?.player.setVolume(multiplier.clamp(0.0, 8.0));
  }

  void setShuffle(bool enabled) {
    _handler?.setShuffleMode(
      enabled ? AudioServiceShuffleMode.all : AudioServiceShuffleMode.none,
    );
  }

  void setRepeatLoop(bool all, bool one) {
    _handler?.setRepeatMode(
      one
          ? AudioServiceRepeatMode.one
          : all
          ? AudioServiceRepeatMode.all
          : AudioServiceRepeatMode.none,
    );
  }

  /// Builds a notification [MediaItem] for an episode.
  MediaItem mediaItemFor({
    required String audioUrl,
    required String title,
    required String artist,
    required String? coverUrl,
    int? episodeId,
    int? durationSeconds,
  }) {
    return MediaItem(
      id: audioUrl,
      title: title,
      artist: artist,
      album: 'EcoCast',
      duration: durationSeconds != null
          ? Duration(seconds: durationSeconds)
          : null,
      artUri: coverUrl == null ? null : Uri.parse(coverUrl),
      extras: {'episodeId': episodeId},
    );
  }
}
