import 'dart:async';

import 'package:ecocast/features/home/home_data.dart';
import 'package:ecocast/features/player/audio_engine.dart';
import 'package:ecocast/features/player/player_provider.dart';
import 'package:ecocast/features/podcast/podcast_data.dart';
import 'package:ecocast/repositories/podcast_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _WaitingPodcastRepository implements PodcastRepository {
  final resumed = Completer<Duration>();

  @override
  Future<Duration> getResumePosition(int _) => resumed.future;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('entering live cancels an in-flight episode load without erasing it', () async {
    final repository = _WaitingPodcastRepository();
    final container = ProviderContainer(overrides: [
      podcastRepositoryProvider.overrideWithValue(repository),
    ]);
    addTearDown(() {
      EcoCastAudioEngine.instance.setLiveRoomActive(false);
      container.dispose();
    });

    const podcast = Podcast(
      id: 3, title: 'Example podcast', creator: 'Creator',
      creatorAvatar: '', cover: '', duration: '5 min', category: '',
      plays: '0', isLive: false, episodes: 1, description: '',
    );
    const episode = Episode(
      id: 31, number: 1, title: 'Talk', duration: '5 min',
      date: '', plays: '0', audioUrl: 'https://example.test/talk.mp3',
    );
    final player = container.read(playerProvider.notifier);
    final starting = player.start(podcast, episode);
    player.pauseForLiveRoom();
    expect(EcoCastAudioEngine.instance.liveRoomActive, isTrue);
    repository.resumed.complete(const Duration(seconds: 40));
    await starting;
    expect(container.read(playerProvider).episode?.id, 31);
    expect(container.read(playerProvider).isPlaying, isFalse);

    // Exiting Live releases focus but never automatically restarts audio.
    EcoCastAudioEngine.instance.setLiveRoomActive(false);
    expect(container.read(playerProvider).isPlaying, isFalse);
  });

  test('live focus prevents starting new podcast audio', () async {
    final container = ProviderContainer(overrides: [
      podcastRepositoryProvider.overrideWithValue(_WaitingPodcastRepository()),
    ]);
    addTearDown(() {
      EcoCastAudioEngine.instance.setLiveRoomActive(false);
      container.dispose();
    });
    final player = container.read(playerProvider.notifier);
    player.pauseForLiveRoom();
    await player.start(
      const Podcast(
        id: 7, title: 'Unrelated', creator: 'Creator',
        creatorAvatar: '', cover: '', duration: '', category: '',
        plays: '0', isLive: false, episodes: 1, description: '',
      ),
      const Episode(
        id: 8, number: 1, title: 'Competing audio',
        duration: '', date: '', plays: '0',
      ),
    );
    expect(container.read(playerProvider).episode, isNull);
    expect(container.read(playerProvider).isPlaying, isFalse);
  });
}
