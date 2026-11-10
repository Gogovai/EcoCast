import 'dart:async';

import 'package:ecocast/core/services/app_user.dart';
import 'package:ecocast/core/services/latest_auth_users.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('sign-out overtakes an unfinished profile lookup', () async {
    final events = StreamController<AuthState>();
    final oldProfile = Completer<AppUser?>();
    final received = <AppUser?>[];
    final subscription = latestAuthUsers(
      events.stream,
      resolve: (user) async => user == null ? null : oldProfile.future,
    ).listen(received.add);
    events.add(AuthState(AuthChangeEvent.signedIn, _session('old-user')));
    await Future<void>.delayed(Duration.zero);
    events.add(const AuthState(AuthChangeEvent.signedOut, null));
    await Future<void>.delayed(Duration.zero);
    expect(received, [null]);

    oldProfile.complete(_appUser('old-user'));
    await Future<void>.delayed(Duration.zero);
    expect(received, [null]);
    await events.close();
    await subscription.cancel();
  });

  test('switching accounts ignores the previous role response', () async {
    final events = StreamController<AuthState>();
    final oldProfile = Completer<AppUser?>();
    final received = <AppUser?>[];
    final subscription = latestAuthUsers(
      events.stream,
      resolve: (user) async =>
          user?.id == 'old-user' ? oldProfile.future : _appUser(user!.id),
    ).listen(received.add);
    events.add(AuthState(AuthChangeEvent.signedIn, _session('old-user')));
    events.add(AuthState(AuthChangeEvent.signedIn, _session('new-user')));
    await Future<void>.delayed(Duration.zero);
    expect(received.map((user) => user?.id), ['new-user']);
    oldProfile.complete(_appUser('old-user'));
    await events.close();
    expect(received.map((user) => user?.id), ['new-user']);
    await subscription.cancel();
  });

  test('a canceled auth observer drops late errors', () async {
    final events = StreamController<AuthState>();
    final pending = Completer<AppUser?>();
    final errors = <Object>[];
    final subscription = latestAuthUsers(
      events.stream,
      resolve: (_) => pending.future,
    ).listen((_) {}, onError: errors.add);
    events.add(AuthState(AuthChangeEvent.signedIn, _session('old-user')));
    await Future<void>.delayed(Duration.zero);
    await subscription.cancel();
    pending.completeError(StateError('late lookup failure'));
    await Future<void>.delayed(Duration.zero);
    expect(errors, isEmpty);
    await events.close();
  });
}

AppUser _appUser(String id) =>
    AppUser(id: id, email: '$id@example.com', fullName: id);

Session _session(String id) => Session(
  accessToken: 'test-token',
  tokenType: 'bearer',
  user: User(
    id: id,
    appMetadata: const {},
    userMetadata: const {},
    aud: 'authenticated',
    createdAt: '2026-11-09T00:00:00Z',
  ),
);
