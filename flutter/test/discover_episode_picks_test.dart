import 'package:ecocast/screens/discover_screen.dart';
import 'package:ecocast/repositories/podcast_repository.dart';
import 'package:ecocast/features/home/home_data.dart';
import 'package:ecocast/features/podcast/podcast_data.dart';
import 'package:ecocast/features/player/player_provider.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const show = Podcast(
    id: 1,
    title: 'Talk',
    creator: 'A',
    creatorId: 'c1',
    creatorAvatar: '',
    cover: '',
    duration: '1 min',
    category: 'Talk',
    plays: '1',
    isLive: false,
    episodes: 2,
    description: '',
  );
  const another = Podcast(
    id: 2,
    title: 'Story',
    creator: 'B',
    creatorId: 'c2',
    creatorAvatar: '',
    cover: '',
    duration: '1 min',
    category: 'Talk',
    plays: '1',
    isLive: false,
    episodes: 1,
    description: '',
  );
  Episode ep(
    int id, {
    bool paid = false,
    String? audio = 'https://example.test/audio.mp3',
  }) => Episode(
    id: id,
    number: id,
    title: 'Item $id',
    duration: '1 min',
    plays: '0',
    date: '',
    audioUrl: audio,
    isPremium: paid,
  );
  test('recommendations favor new episodes of relevant shows and keep other episodes', () {
    final items = [
      NewEpisodeEntry(episode: ep(1), podcast: show),
      NewEpisodeEntry(episode: ep(2), podcast: another),
      NewEpisodeEntry(episode: ep(3), podcast: show),
    ];
    final history = [
      ContinueEntry(
        episode: ep(1),
        podcast: show,
        position: Duration.zero,
        duration: const Duration(minutes: 1),
      ),
    ];
    expect(episodePicks(items, [show], history).map((e) => e.episode.id), [
      3,
      2,
      1,
    ]);
    expect(episodePicks(items, [], []).map((e) => e.episode.id), [1, 2, 3]);
  });
  test('next excludes current, locked and missing streams', () {
    expect(canAdvanceTo(ep(1), ep(1)), false);
    expect(canAdvanceTo(ep(1), ep(2, paid: true)), false);
    expect(canAdvanceTo(ep(1), ep(3, audio: null)), false);
    expect(canAdvanceTo(ep(1), ep(4)), true);
  });
}
