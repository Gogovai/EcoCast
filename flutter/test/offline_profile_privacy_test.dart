import 'dart:convert';

import 'package:ecocast/repositories/offline_cache_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('profile cache uses readable public columns instead of restricted contact fields', () async {
    const owner = '11111111-1111-4111-8111-111111111111';
    final client = SupabaseClient(
      'https://fixture.supabase.co',
      'fixture-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        Object body;
        if (request.url.path == '/auth/v1/token') {
          body = {
            'access_token': 'e30.e30.synthetic-test-token',
            'token_type': 'bearer',
            'expires_in': 3600,
            'refresh_token': 'synthetic-refresh-token',
            'user': {'id': owner, 'aud': 'authenticated'},
          };
        } else {
          expect(request.url.path, '/rest/v1/profiles');
          expect(request.url.queryParameters['id'], 'eq.$owner');
          expect(
            request.url.queryParameters['select'],
            isNot(contains('contact_email')),
          );
          body = [
            {'id': owner, 'display_name': 'Owner'},
          ];
        }
        return http.Response(
          jsonEncode(body),
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    addTearDown(client.dispose);
    await client.auth.signInWithPassword(
      email: 'owner@example.test',
      password: 'fixture',
    );
    final profile = await SupabaseCacheSyncSource(client: client)
        .fetchProfile();
    expect(profile?['display_name'], 'Owner');
  });
}
