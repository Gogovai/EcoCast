import 'dart:convert';

import 'package:ecocast/repositories/live_host_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  const hostId = '12345678-1234-1234-1234-123456789012';
  const oldAvatar = 'https://lh3.googleusercontent.com/old.jpg';
  const currentAvatar =
      'https://example.supabase.co/storage/v1/object/public/avatars/current.jpg';

  for (final profileAvailable in [true, false]) {
    test(
      'creating a room uses the saved avatar, profile available: $profileAvailable',
      () async {
        final claims = base64Url
            .encode(utf8.encode(jsonEncode({'exp': 4102444800, 'sub': hostId})))
            .replaceAll('=', '');
        final client = SupabaseClient(
          'https://example.supabase.co',
          'test-anon-key',
          httpClient: MockClient((request) async {
            http.Response respond(Object body, [int status = 200]) =>
                http.Response(
                  jsonEncode(body),
                  status,
                  headers: {'content-type': 'application/json'},
                  request: request,
                );

            switch (request.url.path) {
              case '/auth/v1/token':
                return respond({
                  'access_token': 'eyJhbGciOiJIUzI1NiJ9.$claims.test',
                  'token_type': 'bearer',
                  'expires_in': 3600,
                  'refresh_token': 'test-refresh-token',
                  'user': {
                    'id': hostId,
                    'aud': 'authenticated',
                    'user_metadata': {
                      'full_name': 'Google display name',
                      'avatar_url': oldAvatar,
                    },
                    'created_at': '2026-11-01T12:00:00Z',
                  },
                });
              case '/rest/v1/rpc/start_live_room':
                return respond({'ok': true, 'public_id': 42});
              case '/rest/v1/profiles':
                expect(request.url.queryParameters['id'], 'eq.$hostId');
                return profileAvailable
                    ? respond({
                        'display_name': 'EcoCast Host',
                        'avatar_url': currentAvatar,
                      })
                    : respond({
                        'code': '42501',
                        'message': 'profile unavailable',
                      }, 403);
              default:
                fail('Unexpected path: ${request.url.path}');
            }
          }),
        );
        addTearDown(client.dispose);
        await client.auth.signInWithPassword(
          email: 'host@example.com',
          password: 'test-password',
        );
        final room = await SupabaseLiveHostRepository(client: client)
            .createRoom(title: 'Test room', category: 'Music');

        expect(room.id, 42);
        expect(room.host.avatar, profileAvailable ? currentAvatar : '');
        if (profileAvailable) expect(room.host.name, 'EcoCast Host');
      },
    );
  }
}
