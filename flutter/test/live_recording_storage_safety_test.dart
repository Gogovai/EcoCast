import 'dart:convert';

import 'package:ecocast/features/creator/live_recording_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  const owner = '12345678-1234-1234-1234-123456789abc';
  const sourceUrl =
      'https://rxhtbajuimtfnjbqhfji.supabase.co/storage/v1/object/public/audio/$owner/live.mp3';

  test(
    'legacy cleanup warning persists after reloading a private review copy',
    () {
      expect(legacyRecordingCleanupMayBePending(sourceUrl, owner), isTrue);
      expect(
        legacyRecordingCleanupMayBePending(
          'recording-drafts/$owner/review-private-copy-live.mp3',
          owner,
        ),
        isTrue,
      );
      expect(
        legacyRecordingCleanupMayBePending(
          'recording-drafts/$owner/live.mp3',
          owner,
        ),
        isFalse,
      );
    },
  );

  for (final changedConcurrently in [false, true]) {
    test(
      'legacy preparation preserves audio when concurrent publication is $changedConcurrently',
      () async {
        final requests = <http.Request>[];
        final locator = 'recording-drafts/$owner/review-new-copy-live.mp3';
        final client = SupabaseClient(
          'https://example.supabase.co',
          'test-key',
          httpClient: MockClient((request) async {
            requests.add(request);
            if (request.url.path.endsWith('/object/copy')) {
              return _json({'Key': 'copied'}, request);
            }
            if (request.method == 'PATCH') {
              expect(
                request.headers['Accept'],
                'application/vnd.pgrst.object+json',
              );
              if (changedConcurrently) {
                return _json(
                  {
                    'code': 'PGRST116',
                    'message':
                        'JSON object requested, multiple (or no) rows returned',
                    'details': 'Results contain 0 rows',
                  },
                  request,
                  statusCode: 406,
                );
              }
              return _json({'AudioUrl': locator}, request);
            }
            return http.Response('Unexpected request', 500);
          }),
        );
        addTearDown(client.dispose);
        final operation = LiveRecordingStorage(client, newId: () => 'new-copy')
            .prepareLegacyDraft(
              episodeId: 42,
              ownerId: owner,
              audioUrl: sourceUrl,
            );
        if (changedConcurrently) {
          await expectLater(operation, throwsStateError);
        } else {
          expect(await operation, locator);
        }

        expect(requests.map((r) => r.method), ['POST', 'PATCH']);
        final copy = jsonDecode(requests.first.body) as Map;
        expect(copy['sourceKey'], '$owner/live.mp3');
        expect(copy['destinationBucket'], 'recording-drafts');
        expect(copy['destinationKey'], '$owner/review-new-copy-live.mp3');
        final update = requests.last;
        expect(update.url.queryParameters['CreatorId'], 'eq.$owner');
        expect(update.url.queryParameters['AudioUrl'], 'eq.$sourceUrl');
        expect(update.url.queryParameters['IsPublished'], 'eq.false');
      },
    );
  }

  test('lost metadata response leaves both recording copies intact', () async {
    final requests = <http.Request>[];
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-key',
      httpClient: MockClient((request) async {
        requests.add(request);
        if (request.url.path.endsWith('/object/copy')) {
          return _json({'Key': 'copied'}, request);
        }
        throw http.ClientException('response lost after commit');
      }),
    );
    addTearDown(client.dispose);
    await expectLater(
      LiveRecordingStorage(
        client,
        newId: () => 'new-copy',
      ).prepareLegacyDraft(episodeId: 42, ownerId: owner, audioUrl: sourceUrl),
      throwsA(isA<http.ClientException>()),
    );
    expect(requests.any((r) => r.method == 'DELETE'), isFalse);
    expect(requests.any((r) => r.url.path.endsWith('/object/move')), isFalse);
  });

  test(
    'publication retries copy original media to distinct public objects',
    () async {
      final requests = <http.Request>[];
      final client = SupabaseClient(
        'https://example.supabase.co',
        'test-key',
        httpClient: MockClient((request) async {
          requests.add(request);
          return _json({'Key': 'copied'}, request);
        }),
      );
      addTearDown(client.dispose);
      var attempt = 0;
      final storage = LiveRecordingStorage(client, newId: () => '${++attempt}');
      final firstUrl = await storage.copyForPublication(
        draftLocator: 'recording-drafts/$owner/live.mp3',
        ownerId: owner,
      );
      final secondUrl = await storage.copyForPublication(
        draftLocator: 'recording-drafts/$owner/live.mp3',
        ownerId: owner,
      );

      expect(firstUrl, endsWith('/$owner/published-1-live.mp3'));
      expect(secondUrl, endsWith('/$owner/published-2-live.mp3'));
      expect(requests, hasLength(2));
      for (final request in requests) {
        expect(request.method, 'POST');
        expect(request.url.path, endsWith('/object/copy'));
        final copy = jsonDecode(request.body) as Map;
        expect(copy['sourceKey'], '$owner/live.mp3');
        expect(copy['destinationBucket'], 'audio');
      }
    },
  );
}

http.Response _json(
  Object body,
  http.Request request, {
  int statusCode = 200,
}) => http.Response(
  jsonEncode(body),
  statusCode,
  headers: {'content-type': 'application/json'},
  request: request,
);
