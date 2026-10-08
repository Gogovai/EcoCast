import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ecocast/features/creator/episode_upload_data.dart';
import 'package:ecocast/features/creator/episode_upload_provider.dart';
import 'package:ecocast/features/discover/discover_models.dart';

void main() {
  group('standalone episode publishing', () {
    test('can clear a podcast from an upload draft', () {
      const draft = EpisodeDraft(podcastId: 'podcast-uuid');

      expect(draft.copyWith(clearPodcast: true).podcastId, isNull);
    });

    test('does not require a podcast in standalone mode', () {
      final state = EpisodeUploadState(
        isStandaloneEpisode: true,
        draft: EpisodeDraft(
          title: 'A single episode',
          description: 'Published independently.',
          audioFileBytes: Uint8List.fromList([1]),
        ),
      );

      expect(state.errors, isEmpty);
    });

    test('still requires a destination in podcast mode', () {
      final state = EpisodeUploadState(
        draft: EpisodeDraft(
          title: 'An episode',
          description: 'Published under a podcast.',
          audioFileBytes: Uint8List.fromList([1]),
        ),
      );

      expect(state.errors['podcast'], isNotNull);
    });
  });

  test('maps standalone discovery rows with playable media and artwork', () {
    final hit = EpisodeHit.fromJson({
      'PublicId': 27,
      'Title': 'A standalone episode',
      'Duration': 'PT5M20S',
      'PublishedAt': '2026-09-05T12:00:00Z',
      'PlayCount': 4,
      'podcast_public_id': null,
      'podcast_title': 'Standalone episode',
      'audio_url': 'https://cdn.example.test/episode.mp3',
      'artwork_url': 'https://cdn.example.test/cover.jpg',
      'creator_name': 'Creator Name',
      'creator_avatar': 'https://cdn.example.test/avatar.jpg',
      'creator_username': 'creator',
    });

    expect(hit.episodeId, 27);
    expect(hit.podcastId, 0);
    expect(hit.audioUrl, 'https://cdn.example.test/episode.mp3');
    expect(hit.artworkUrl, 'https://cdn.example.test/cover.jpg');
    expect(hit.creatorName, 'Creator Name');
  });
}
