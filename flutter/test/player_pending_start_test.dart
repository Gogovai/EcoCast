import 'dart:async';

import 'package:ecocast/features/home/home_data.dart';
import 'package:ecocast/features/player/player_provider.dart';
import 'package:ecocast/features/podcast/podcast_data.dart';
import 'package:ecocast/repositories/podcast_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('stopping during resume lookup cannot resurrect playback', () async {
    final repository = _PendingResumeRepository();
    final container = ProviderContainer(
      overrides: [podcastRepositoryProvider.overrideWithValue(repository)],
    );
    addTearDown(container.dispose);
    final player = container.read(playerProvider.notifier);
    final pending = player.start(_podcast, _episode(1));
    player.stop();
    repository.firstResume.complete(const Duration(seconds: 60));
    await pending;
    final state = container.read(playerProvider);
    expect(state.episode, isNull);
    expect(state.isPlaying, isFalse);
    expect(state.positionSeconds, 0);
    expect(state.error, isNull);
  });

  test('old resume position cannot overwrite a newer episode', () async {
    final repository = _PendingResumeRepository();
    final container = ProviderContainer(
      overrides: [podcastRepositoryProvider.overrideWithValue(repository)],
    );
    addTearDown(container.dispose);
    final player = container.read(playerProvider.notifier);
    final oldStart = player.start(_podcast, _episode(1));
    await player.start(_podcast, _episode(2));
    repository.firstResume.complete(const Duration(seconds: 60));
    await oldStart;
    final state = container.read(playerProvider);
    expect(state.episode?.id, 2);
    expect(state.positionSeconds, 0);
    expect(state.isPlaying, isFalse);
  });
}

final _podcast = Podcast(
  id: 1,
  title: 'Show',
  creator: 'Creator',
  creatorAvatar: '',
  cover: '',
  duration: '2 min',
  category: 'Test',
  plays: '0',
  isLive: false,
  episodes: 2,
  description: '',
);

Episode _episode(int id) => Episode(
  id: id,
  number: id,
  title: 'Episode $id',
  duration: '2 min',
  date: '',
  plays: '0',
  durationSeconds: 120,
);

class _PendingResumeRepository implements PodcastRepository {
  final firstResume = Completer<Duration>();
  @override
  Future<Duration> getResumePosition(int episodeId) =>
      episodeId == 1 ? firstResume.future : Future.value(Duration.zero);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
