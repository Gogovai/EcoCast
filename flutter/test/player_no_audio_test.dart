import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ecocast/features/home/home_data.dart';
import 'package:ecocast/features/player/player_provider.dart';
import 'package:ecocast/features/podcast/podcast_data.dart';
import 'package:ecocast/repositories/podcast_repository.dart';

void main() {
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
