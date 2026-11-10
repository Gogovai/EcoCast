import 'dart:convert';

import 'package:ecocast/repositories/comment_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

http.Response _json(Object? body, http.Request request) => http.Response(
  jsonEncode(body),
  200,
  headers: {'content-type': 'application/json'},
  request: request,
);

void main() {
  test('episode comments resolve public profile names without private users access', () async {
    final paths = <String>[];
    final client = SupabaseClient(
      'https://fixture.supabase.co',
      'fixture-key',
      httpClient: MockClient((request) async {
        paths.add(request.url.path);
        if (request.url.path.endsWith('/episodes')) {
          return _json({'Id': 'episode-uuid'}, request);
        }
        if (request.url.path.endsWith('/comments')) {
          return _json([
            {
              'id': 1,
              'user_id': 'listener-uuid',
              'body': 'Hello',
              'likes_count': 0,
            },
          ], request);
        }
        if (request.url.path.endsWith('/profiles')) {
          expect(
            request.url.queryParameters['select'],
            'id,display_name,avatar_url',
          );
          return _json([
            {
              'id': 'listener-uuid',
              'display_name': 'Public listener',
              'avatar_url': '',
            },
          ], request);
        }
        throw StateError('Unexpected access to ${request.url.path}');
      }),
    );
    addTearDown(client.dispose);

    final comments = await SupabaseCommentRepository(client: client)
        .getComments(12);
    expect(comments.single.authorName, 'Public listener');
    expect(paths.any((path) => path.endsWith('/users')), isFalse);
  });

  test(
    'an unavailable episode fails posting instead of reporting false success',
    () async {
      var inserts = 0;
      final client = SupabaseClient(
        'https://fixture.supabase.co',
        'fixture-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient((request) async {
          if (request.url.path == '/auth/v1/token') {
            return _json({
              'access_token': 'e30.e30.synthetic-test-token',
              'token_type': 'bearer',
              'expires_in': 3600,
              'refresh_token': 'synthetic-refresh-token',
              'user': {
                'id': '11111111-1111-4111-8111-111111111111',
                'aud': 'authenticated',
                'email': 'fixture@example.test',
              },
            }, request);
          }
          if (request.url.path.endsWith('/episodes'))
            return _json(null, request);
          if (request.method == 'POST' &&
              request.url.path.endsWith('/comments'))
            inserts++;
          return _json([], request);
        }),
      );
      addTearDown(client.dispose);
      await client.auth.signInWithPassword(
        email: 'fixture@example.test',
        password: 'fixture',
      );

      await expectLater(
        SupabaseCommentRepository(client: client)
            .postComment(999, 'Preserve my draft'),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            contains('no longer available'),
          ),
        ),
      );
      expect(inserts, 0);
    },
  );
}
