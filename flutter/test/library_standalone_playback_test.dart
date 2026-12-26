import 'package:ecocast/features/home/home_data.dart';
import 'package:ecocast/features/library/library_playback.dart';
import 'package:ecocast/features/podcast/podcast_data.dart';
import 'package:ecocast/repositories/podcast_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const episode = Episode(
    id: 51,
    number: 1,
    title: 'Live session recording',
    duration: '2 min',
    date: 'Today',
    plays: '0',
    audioUrl: 'https://example.test/audio.mp3',
  );

  test('Standalone history supplies a playable display podcast', () {
    const entry = LibraryHistoryEntry(
      episode: episode,
      position: Duration(seconds: 10),
      duration: Duration(seconds: 120),
    );
    final podcast = podcastForLibraryEntry(entry);
    expect(podcast.id, 0);
    expect(podcast.title, episode.title);
    expect(libraryEpisodeTitle(entry), episode.title);
    expect(podcast.isLive, isFalse);
  });

  test('Linked episode retains its actual podcast', () {
    const linked = Podcast(
      id: 7,
      title: 'Original Show',
      creator: 'Creator',
      creatorAvatar: '',
      cover: '',
      duration: '2 min',
      category: 'Other',
      plays: '0',
      isLive: false,
      episodes: 1,
      description: '',
    );
    const entry = LibraryHistoryEntry(
      episode: episode,
      position: Duration.zero,
      duration: Duration(seconds: 120),
      podcast: linked,
    );
    expect(identical(podcastForLibraryEntry(entry), linked), isTrue);
  });
}
