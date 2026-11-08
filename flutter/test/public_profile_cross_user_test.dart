import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:ecocast/repositories/profile_repository.dart';

void main() {
  test('another user profile loads without private users role access', () async {
    final requests = <http.Request>[];
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-anon-key',
      httpClient: MockClient((request) async {
        requests.add(request);
        if (request.url.path.endsWith('/profiles')) {
          return http.Response(
            jsonEncode({
              'id': '12345678-1234-1234-1234-123456789012',
              'display_name': 'Public Creator',
              'username': 'public_creator',
              'bio': 'Listen to the latest episodes.',
              'avatar_url': '',
              'cover_url': '',
              'website': '',
              'country': 'GH',
              'created_at': '2026-11-01T12:00:00Z',
            }),
            200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }
        if (request.url.path.endsWith('/creator_profiles')) {
          return http.Response(
            jsonEncode({'is_verified': true}),
            200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }
        if (request.url.path.endsWith('/rpc/get_profile_stats')) {
          // Optional stats can fail without hiding a valid public identity.
          return http.Response(
            jsonEncode({
              'code': '42501',
              'message': 'profile stats temporarily unavailable',
            }),
            403,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }
        if (request.url.path.endsWith('/users')) {
          throw StateError('Public profile must not read owner-only users');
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

    final profile = await SupabaseProfileRepository(client: client)
        .getPublicProfile('@PUBLIC_CREATOR');
    expect(profile.userId, '12345678-1234-1234-1234-123456789012');
    expect(profile.username, 'public_creator');
    expect(profile.displayName, 'Public Creator');
    expect(profile.isCreator, isTrue);
    expect(profile.verified, isTrue);
    expect(profile.followers, '0');
    expect(
      requests.any((request) => request.url.path.endsWith('/users')),
      isFalse,
    );
  });
}
