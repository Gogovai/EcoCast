import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ecocast/features/home/home_data.dart';
import 'package:ecocast/features/player/player_provider.dart';
import 'package:ecocast/features/podcast/podcast_data.dart';
import 'package:ecocast/repositories/podcast_repository.dart';

void main() {
  test('idle player can initialize without a podcast repository', () {
    // LiveRoomScreen pauses player audio on entry before any episode needs
    // loading. This must work in widget tests without initialized Supabase.
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final player = container.read(playerProvider);
    expect(player.episode, isNull);
    expect(player.isPlaying, isFalse);
  });

  test('stop cancels a pending start without restoring playback or progress', () async {
    final repository = _DelayedResumeRepository();
    final container = ProviderContainer(overrides: [
      podcastRepositoryProvider.overrideWithValue(repository),
    ]);
    addTearDown(container.dispose);
    final player = container.read(playerProvider.notifier);
    final pending = player.start(
      Podcast(id: 1, title: 'Private show', creator: 'Creator', creatorAvatar: '',
        cover: '', duration: '5 min', category: '', plays: '0', isLive: false,
        episodes: 1, description: ''),
      const Episode(id: 1, number: 1, title: 'Private episode', duration: '5 min',
        date: '', plays: '0', audioUrl: 'https://example.com/audio.mp3'),
    );
    player.stop();
    repository.resume.complete(const Duration(seconds: 90));
    await pending;
    final state = container.read(playerProvider);
    expect(state.episode, isNull);
    expect(state.isPlaying, isFalse);
    expect(state.positionSeconds, 0);
    expect(state.error, isNull);
  });

  test(
    'episode without an audio URL never enters simulated playback',
    () async {
      final container = ProviderContainer(
        overrides: [
          podcastRepositoryProvider.overrideWithValue(_PodcastRepositoryStub()),
        ],
      );
      addTearDown(container.dispose);

      final podcast = Podcast(
        id: 1,
        title: 'Test podcast',
        creator: 'Test creator',
        creatorAvatar: '',
        cover: '',
        duration: '1 min',
        category: 'Test',
        plays: '0',
        isLive: false,
        episodes: 1,
        description: '',
      );
      const episode = Episode(
        id: 1,
        number: 1,
        title: 'Unavailable episode',
        duration: '1 min',
        date: '',
        plays: '0',
      );

      await container.read(playerProvider.notifier).start(podcast, episode);

      final state = container.read(playerProvider);
      expect(state.isPlaying, isFalse);
      expect(state.positionSeconds, 0);
      expect(state.error, 'This episode does not have an audio stream yet.');
    },
  );
}

class _PodcastRepositoryStub implements PodcastRepository {
  @override
  Future<Duration> getResumePosition(int episodeId) async => Duration.zero;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _DelayedResumeRepository extends _PodcastRepositoryStub {
  final resume = Completer<Duration>();
  @override
  Future<Duration> getResumePosition(int episodeId) => resume.future;
}
