import 'dart:async';

import 'package:ecocast/core/services/app_user.dart';
import 'package:ecocast/repositories/authentication_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final method in ['email', 'Google']) {
    test(
      'successful $method sign-in updates auth state before stream emission',
      () async {
        final repository = _AuthenticationRepositoryFake();
        final container = ProviderContainer(
          overrides: [
            authenticationRepositoryProvider.overrideWithValue(repository),
          ],
        );
        final subscription = container.listen(authUserProvider, (_, _) {});
        addTearDown(() async {
          subscription.close();
          container.dispose();
          await repository.dispose();
        });

        final notifier = container.read(authUserProvider.notifier);
        final user = method == 'email'
            ? await notifier.signInWithEmail(
                email: 'listener@example.com',
                password: 'password',
              )
            : await notifier.signInWithGoogle();

        expect(container.read(authUserProvider).value?.id, user.id);
        expect(repository.isAuthenticated, isTrue);
        expect(repository.currentUser?.id, user.id);
      },
    );
  }
}

class _AuthenticationRepositoryFake implements AuthenticationRepository {
  final _authChanges = StreamController<AppUser?>.broadcast();
  bool _signedIn = false;
  final _user = const AppUser(
    id: 'signed-in-user',
    email: 'listener@example.com',
    fullName: 'Listener',
  );

  Future<void> dispose() => _authChanges.close();

  @override
  Stream<AppUser?> authStateChanges() => _authChanges.stream;

  @override
  AppUser? get currentUser => _signedIn ? _user : null;

  @override
  Future<AppUser?> refreshUserRole() async => _user;

  @override
  bool get isAuthenticated => _signedIn;

  @override
  Future<Map<String, dynamic>?> getCurrentUserProfile() async => null;

  @override
  Future<AppUser> signInWithGoogle() async {
    _signedIn = true;
    return _user;
  }

  @override
  Future<AppUser> signUpWithEmail({
    required String email,
    required String password,
    String? fullName,
  }) async => _user;

  @override
  Future<AppUser> signInWithEmail({
    required String email,
    required String password,
  }) async {
    _signedIn = true;
    return _user;
  }

  @override
  Future<void> resetPassword(String email) async {}

  @override
  bool get isPasswordRecoveryPending => false;

  @override
  Future<void> updatePassword(String newPassword) async {}

  @override
  Future<void> resendEmailVerification() async {}

  @override
  List<String> get connectedProviders => const [];

  @override
  Future<void> signOut({bool allDevices = false}) async {}

  @override
  Future<void> deleteAccount() async {}
}
