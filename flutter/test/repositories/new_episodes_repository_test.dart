import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:ecocast/repositories/podcast_repository.dart';

void main() {
  test('signed-out listeners can discover standalone episodes', () async {
    final requests = <http.Request>[];
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-anon-key',
      httpClient: MockClient((request) async {
        requests.add(request);
        if (request.url.path.endsWith('/episodes')) {
          return http.Response(
            jsonEncode([
              {
                'Id': 'episode-uuid',
                'PublicId': 42,
                'PodcastId': null,
                'CreatorId': 'creator-uuid',
                'Title': 'A story on its own',
                'Description': 'An independent episode.',
                'EpisodeNumber': 1,
                'Duration': '00:12:30',
                'AudioUrl': 'https://cdn.example.com/audio.mp3',
                'ThumbnailUrl': 'https://cdn.example.com/cover.jpg',
                'PublishedAt': '2026-10-09T12:00:00Z',
                'PlayCount': 3,
                'IsPublished': true,
                'IsPremium': false,
              },
            ]),
            200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }
        if (request.url.path.endsWith('/profiles')) {
          return http.Response(
            jsonEncode([
              {
                'id': 'creator-uuid',
                'display_name': 'Ari Rivera',
                'username': 'aririvera',
                'avatar_url': 'https://cdn.example.com/avatar.jpg',
              },
            ]),
            200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }
        return http.Response(
          '[]',
          200,
          headers: {'content-type': 'application/json'},
          request: request,
        );
      }),
    );
    addTearDown(client.dispose);

    final episodes = await SupabasePodcastRepository(client: client)
        .getNewEpisodes();

    expect(episodes, hasLength(1));
    expect(episodes.single.episode.id, 42);
    expect(
      episodes.single.episode.audioUrl,
      'https://cdn.example.com/audio.mp3',
    );
    expect(episodes.single.podcast.id, 0);
    expect(episodes.single.podcast.creator, 'Ari Rivera');
    expect(episodes.single.podcast.creatorUsername, 'aririvera');
    expect(
      requests.any(
        (request) =>
            request.url.path.endsWith('/episodes') &&
            request.url.queryParameters['PodcastId'] == 'is.null',
      ),
      isTrue,
    );
  });

  test(
    'anonymous discovery keeps standalone audio when profiles are denied',
    () async {
      final client = SupabaseClient(
        'https://example.supabase.co',
        'test-anon-key',
        httpClient: MockClient((request) async {
          if (request.url.path.endsWith('/episodes')) {
            return http.Response(
              jsonEncode([
                {
                  'Id': 'standalone-episode-uuid',
                  'PublicId': 49,
                  'PodcastId': null,
                  'CreatorId': 'creator-uuid',
                  'Title': 'Freshly published',
                  'Description': 'A public standalone episode.',
                  'EpisodeNumber': 1,
                  'Duration': null,
                  'AudioUrl': 'https://cdn.example.com/fresh.mp3',
                  'ThumbnailUrl': 'https://cdn.example.com/cover.png',
                  'PublishedAt': '2026-11-07T19:18:23Z',
                  'PlayCount': 0,
                  'IsPublished': true,
                  'IsPremium': false,
                },
              ]),
              200,
              headers: {'content-type': 'application/json'},
              request: request,
            );
          }
          if (request.url.path.endsWith('/profiles')) {
            return http.Response(
              jsonEncode({
                'code': '42501',
                'message': 'permission denied for table profiles',
              }),
              403,
              headers: {'content-type': 'application/json'},
              request: request,
            );
          }
          return http.Response(
            '[]',
            200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }),
      );
      addTearDown(client.dispose);

      final episodes = await SupabasePodcastRepository(client: client)
          .getNewEpisodes();
      expect(episodes, hasLength(1));
      expect(episodes.single.episode.id, 49);
      expect(
        episodes.single.episode.audioUrl,
        'https://cdn.example.com/fresh.mp3',
      );
      expect(episodes.single.podcast.creator, 'EcoCast Creator');
    },
  );

  test(
    'creator playback resolves a published standalone episode by PublicId',
    () async {
      final requests = <http.Request>[];
      final client = SupabaseClient(
        'https://example.supabase.co',
        'test-anon-key',
        httpClient: MockClient((request) async {
          requests.add(request);
          if (request.url.path.endsWith('/episodes')) {
            return http.Response(
              jsonEncode({
                'Id': 'standalone-episode-uuid',
                'PublicId': 49,
                'PodcastId': null,
                'CreatorId': 'creator-uuid',
                'Title': 'Freshly published',
                'Description': 'A public standalone episode.',
                'EpisodeNumber': 1,
                'Duration': null,
                'AudioUrl': 'https://cdn.example.com/fresh.mp3',
                'ThumbnailUrl': 'https://cdn.example.com/cover.png',
                'PublishedAt': '2026-11-07T19:18:23Z',
                'PlayCount': 0,
                'IsPublished': true,
                'IsPremium': false,
              }),
              200,
              headers: {'content-type': 'application/json'},
              request: request,
            );
          }
          if (request.url.path.endsWith('/profiles')) {
            return http.Response(
              jsonEncode({'id': 'creator-uuid', 'display_name': 'Creator'}),
              200,
              headers: {'content-type': 'application/json'},
              request: request,
            );
          }
          return http.Response(
            '[]',
            200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }),
      );
      addTearDown(client.dispose);

      final found = await SupabasePodcastRepository(client: client)
          .getPublishedEpisodeForPlayback(49);
      expect(found, isNotNull);
      expect(found!.episode.id, 49);
      expect(found.episode.audioUrl, 'https://cdn.example.com/fresh.mp3');
      expect(found.podcast.id, 0);
      expect(
        requests.any(
          (request) =>
              request.url.path.endsWith('/episodes') &&
              request.url.queryParameters['PublicId'] == 'eq.49',
        ),
        isTrue,
      );
    },
  );
}
