import 'dart:convert';
import 'dart:io';

import 'package:ecocast/core/services/auth_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Auth-service regression coverage at the real HTTP layer.
///
/// The October 2026 sign-in outage was *not* an auth rejection: a deploy had
/// baked an empty `SUPABASE_URL`, so `signInWithPassword` POSTed to the app's
/// own origin, hit the SPA catch-all rewrite, and Vercel answered
/// `405 Method Not Allowed` with an empty body — surfaced as
/// `AuthUnknownException(405, empty response)`.
///
/// These tests replay that exact server behaviour against a local mock Supabase
/// Auth and assert the visible contract: real errors must surface as real
/// exceptions (never a faked success), and an empty/malformed body must not be
/// treated as a session.
void main() {
  late HttpServer server;
  late String baseUrl;
  late void Function(HttpRequest request) handler;

  setUp(() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    baseUrl = 'http://127.0.0.1:${server.port}';
    handler = (request) async {
      request.response.statusCode = 404;
      await request.response.close();
    };
    server.listen(
      (request) {
        handler(request);
      },
    );
  });

  tearDown(() async {
    try {
      await server.close(force: true);
    } catch (_) {}
  });

  AuthService authFor() =>
      AuthService(client: SupabaseClient(baseUrl, 'test-anon-key'));

  Future<void> expectSignInFails(Future<User> Function() call) async {
    final raw = call();
    await expectLater(raw, throwsA(isA<AuthException>()));
    try {
      await raw;
    } on AuthException {
      // expected
    } catch (e) {
      fail('Expected AuthException, got: $e');
    }
  }

  group('sign-in over real HTTP', () {
    test(
      'rethrows the 405 produced by a static-host rewrite (regression)',
      () async {
        handler = (request) async {
          if (request.method == 'POST' &&
              request.uri.path == '/auth/v1/token' &&
              request.uri.queryParameters['grant_type'] == 'password') {
            final response = request.response;
            response.statusCode = 405;
            response.headers.contentType = ContentType.html;
            await response.close(); // empty body — Vercel static-serving shape
            return;
          }
          request.response.statusCode = 404;
          await request.response.close();
        };

        final auth = authFor();
        await expectSignInFails(
          () => auth.signInWithEmail(
            email: 'listener@example.com',
            password: 'whatever',
          ),
        );
        // Crucially: a 405 must never be mistaken for a success.
        expect(auth.currentSession, isNull);
        expect(auth.currentUser, isNull);
        expect(auth.isAuthenticated, isFalse);
      },
    );

    test(
      'maps a genuine invalid-credentials rejection to AuthException',
      () async {
        handler = (request) async {
          if (request.uri.path == '/auth/v1/token') {
            final response = request.response;
            response.statusCode = 400;
            response.headers.contentType = ContentType.json;
            response.write(
              jsonEncode({
                'code': 400,
                'error_code': 'invalid_credentials',
                'msg': 'Invalid login credentials',
              }),
            );
            await response.close();
            return;
          }
          request.response.statusCode = 404;
          await request.response.close();
        };

        await expectSignInFails(
          () => authFor().signInWithEmail(
            email: 'listener@example.com',
            password: 'bad-password',
          ),
        );
      },
    );

    test('malformed 200 response never yields a session', () async {
      handler = (request) async {
        if (request.uri.path == '/auth/v1/token') {
          final response = request.response;
          response.statusCode = 200;
          response.write('<html>not json</html>');
          await response.close();
          return;
        }
        request.response.statusCode = 404;
        await request.response.close();
      };

      final auth = authFor();
      await expectSignInFails(
        () => auth.signInWithEmail(
          email: 'listener@example.com',
          password: 'whatever',
        ),
      );
      expect(auth.isAuthenticated, isFalse);
    });

    test(
      'successful sign-in returns the user from the real HTTP response',
      () async {
        final logoutScopes = <String?>[];
        handler = (request) async {
          if (request.uri.path == '/auth/v1/token') {
            final response = request.response;
            response.statusCode = 200;
            response.headers.contentType = ContentType.json;
            response.write(
              jsonEncode({
                'access_token':
                    'e30.e30.0Zk3-of-512-bytes-and-not-a-real-credential',
                'token_type': 'bearer',
                'expires_in': 3600,
                'refresh_token': 'test-refresh-token',
                'user': {
                  'id': '11111111-1111-1111-1111-111111111111',
                  'aud': 'authenticated',
                  'email': 'listener@example.com',
                  'user_metadata': {'full_name': 'Listener'},
                },
              }),
            );
            await response.close();
            return;
          }
          if (request.uri.path == '/auth/v1/logout') {
            logoutScopes.add(request.uri.queryParameters['scope']);
            request.response.statusCode = 204;
            await request.response.close();
            return;
          }
          request.response.statusCode = 404;
          await request.response.close();
        };

        final auth = authFor();
        final user = await auth.signInWithEmail(
          email: 'listener@example.com',
          password: 'good-password',
        );

        expect(user.id, '11111111-1111-1111-1111-111111111111');
        expect(user.email, 'listener@example.com');
        expect(auth.isAuthenticated, isTrue);
        await auth.signOut();
        expect(logoutScopes, ['local']);
        await auth.signInWithEmail(email: 'listener@example.com', password: 'good-password');
        await auth.signOut(allDevices: true);
        expect(logoutScopes, ['local', 'global']);
      },
    );

    test(
      'network failures surface as AuthException, not silent success',
      () async {
        // A connection-refused port behaves like a dead/unreachable backend.
        final deadPort = await _portRefusedInstantly();
        final auth = AuthService(
          client: SupabaseClient('http://127.0.0.1:$deadPort', 'test-anon-key'),
        );
        await expectLater(
          auth.signInWithEmail(
            email: 'listener@example.com',
            password: 'whatever',
          ),
          throwsA(isA<AuthException>()),
        );
        expect(auth.isAuthenticated, isFalse);
      },
    );
  });
}

/// Returns a port that immediately refuses connections.
Future<int> _portRefusedInstantly() async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final port = server.port;
  await server.close(force: true);
  return port;
}
