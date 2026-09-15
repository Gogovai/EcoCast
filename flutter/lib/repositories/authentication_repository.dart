import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config/supabase_config.dart';
import '../core/services/app_user.dart';
import '../core/services/auth_service.dart';

/// Abstract interface for authentication operations.
/// Replaces direct calls to [AuthService] so the app can be tested with
/// mock data until Supabase is wired up.
abstract class AuthenticationRepository {
  /// Stream of auth state changes (null = signed out).
  Stream<AppUser?> authStateChanges();

  /// Current user, or null if signed out.
  AppUser? get currentUser;

  /// Re-reads the signed-in user's role from the backend and returns the
  /// updated [AppUser] (null when signed out).
  ///
  /// Used after a server-side role change (e.g. creator activation) so the
  /// UI unlocks without a sign-out/sign-in round-trip.
  Future<AppUser?> refreshUserRole();

  /// Whether a user is currently authenticated.
  bool get isAuthenticated;

  /// Sign in with Google.
  Future<AppUser> signInWithGoogle();

  /// Sign in with Apple.
  Future<AppUser> signInWithApple();

  /// Sign up with email and password.
  Future<AppUser> signUpWithEmail({
    required String email,
    required String password,
    String? fullName,
  });

  /// Sign in with email and password.
  Future<AppUser> signInWithEmail({
    required String email,
    required String password,
  });

  /// Send a password reset email.
  Future<void> resetPassword(String email);

  /// Whether the current session is a password-recovery session (the user
  /// arrived via a reset-email link and must choose a new password before
  /// using the app).
  bool get isPasswordRecoveryPending;

  /// Updates the signed-in user's password — completes a recovery session.
  Future<void> updatePassword(String newPassword);

  /// Resends the email-verification OTP for the signed-in user's email.
  Future<void> resendEmailVerification();

  /// The OAuth providers linked to the signed-in account (google, apple…).
  List<String> get connectedProviders;

  /// Sign out.
  Future<void> signOut();

  /// Permanently delete the signed-in account.
  Future<void> deleteAccount();
}

/// Supabase-backed implementation wrapping [AuthService].
///
/// Maps Supabase auth state to [AppUser] and persists the session through
/// the Supabase client (shared_preferences on mobile, localStorage on web),
/// so login is restored automatically after an app restart. When Supabase is
/// unavailable (not initialized / not running), the service falls back to
/// demo mode and the repository keeps working end-to-end.
class SupabaseAuthenticationRepository implements AuthenticationRepository {
  SupabaseAuthenticationRepository({AuthService? service})
      : _service = service ?? AuthService();

  final AuthService _service;

  bool get _isDemo => _service.isDemoMode;

  /// Loads the persisted role from the `users` table (defaults to listener)
  /// and attaches it to the auth-derived [AppUser].
  ///
  /// Self-heals unprovisioned accounts: `connect_user_profiles` recreates the
  /// users / profiles / settings tables, and the signup trigger only fires
  /// for NEW auth users — so accounts created before the migration tracker
  /// existed are missing their `users` row, which breaks every FK-constrained
  /// write (reactions, comments, follows, …) with a 23503 error. When the row
  /// is missing, [ensureUserProfile] re-provisions it from auth metadata.
  Future<AppUser?> _userWithRole(User? user) async {
    if (user == null) return null;
    final client = SupabaseConfig.tryResolveClient();
    var role = UserRole.listener;
    try {
      var row = await client
          ?.from('users')
          .select('role')
          .eq('id', user.id)
          .maybeSingle();
      if (row == null && client != null) {
        // Row missing (pre-migration account) — re-provision it, then retry.
        await ensureUserProfile();
        row = await client
            .from('users')
            .select('role')
            .eq('id', user.id)
            .maybeSingle();
      }
      role = switch (row?['role'] as String?) {
        'creator' => UserRole.creator,
        'admin' => UserRole.admin,
        'moderator' => UserRole.moderator,
        _ => UserRole.listener,
      };
    } catch (e) {
      debugPrint('[auth] role lookup failed, keeping default: $e');
    }
    return AppUser.fromSupabaseUser(user).copyWith(role: role);
  }

  /// Re-provisions the signed-in user's `users`, `profiles` and `settings`
  /// rows from their auth metadata (idempotent). Prefers the new
  /// `ensure_user_profile` RPC and falls back to direct owner-scoped upserts
  /// so it works on databases where the migration has not been applied yet.
  ///
  /// Static so other repositories can self-heal without constructing a new
  /// authentication repository ([client] defaults to the shared Supabase
  /// client; pass it explicitly when one is already in hand).
  static Future<void> ensureUserProfile({SupabaseClient? client}) async {
    final resolved = client ?? SupabaseConfig.tryResolveClient();
    if (resolved == null) return;
    try {
      await resolved.rpc('ensure_user_profile');
      return;
    } catch (e) {
      debugPrint('[auth] ensure_user_profile RPC failed, using manual upserts: $e');
    }
    final user = resolved.auth.currentUser;
    if (user == null) return;
    final metadata = user.userMetadata ?? {};
    final email = user.email ?? '';
    final username = metadata['username'] as String? ??
        email.split('@').first;
    final fullName = metadata['full_name'] as String? ??
        metadata['name'] as String? ??
        '';
    final avatar = metadata['avatar_url'] as String? ??
        metadata['picture'] as String?;
    try {
      await resolved.from('users').upsert({
        'id': user.id,
        'email': email,
        'username': username,
        'full_name': fullName,
        'avatar_url': avatar,
      }, onConflict: 'id');
      await resolved.from('profiles').upsert({
        'id': user.id,
        'display_name': fullName,
        'username': username,
        'avatar_url': avatar,
      }, onConflict: 'id');
      await resolved.from('settings').upsert({'user_id': user.id},
          onConflict: 'user_id');
    } catch (e) {
      debugPrint('[auth] manual user profile upsert failed: $e');
    }
  }

  /// Set when the auth stream reports a `passwordRecovery` event — the
  /// session is a recovery session and the router must force the new-password
  /// screen until [updatePassword] succeeds.
  bool _passwordRecoveryPending = false;

  @override
  bool get isPasswordRecoveryPending => _passwordRecoveryPending;

  @override
  Stream<AppUser?> authStateChanges() {
    if (_isDemo) return _service.demoAuthStateChanges;
    return _service.authStateChanges.asyncMap((state) async {
      if (state.event == AuthChangeEvent.passwordRecovery) {
        _passwordRecoveryPending = true;
      }
      return _userWithRole(state.session?.user);
    });
  }

  @override
  AppUser? get currentUser {
    final user = _service.currentUser;
    if (user == null) return null;
    // Role lookup is async — fall back to the default until the stream emits.
    return AppUser.fromSupabaseUser(user);
  }

  @override
  Future<AppUser?> refreshUserRole() async {
    final user = _service.currentUser;
    if (user == null) return null;
    return _userWithRole(user);
  }

  @override
  bool get isAuthenticated => _service.isAuthenticated;

  @override
  Future<AppUser> signInWithGoogle() async {
    if (_isDemo) {
      throw StateError('Authentication service is not configured.');
    }
    return AppUser.fromSupabaseUser(await _service.signInWithGoogle());
  }

  @override
  Future<AppUser> signInWithApple() async {
    if (_isDemo) {
      throw StateError('Authentication service is not configured.');
    }
    return AppUser.fromSupabaseUser(await _service.signInWithApple());
  }

  @override
  Future<AppUser> signUpWithEmail({
    required String email,
    required String password,
    String? fullName,
  }) async {
    if (_isDemo) {
      throw StateError('Authentication service is not configured.');
    }
    final user = await _service.signUpWithEmail(
      email: email,
      password: password,
      fullName: fullName,
    );
    return AppUser.fromSupabaseUser(user);
  }

  @override
  Future<AppUser> signInWithEmail({
    required String email,
    required String password,
  }) async {
    if (_isDemo) {
      throw StateError('Authentication service is not configured.');
    }
    return AppUser.fromSupabaseUser(
      await _service.signInWithEmail(email: email, password: password),
    );
  }

  @override
  Future<void> resetPassword(String email) async {
    if (_isDemo) {
      throw StateError('Authentication service is not configured.');
    }
    await _service.resetPassword(email);
  }

  @override
  Future<void> updatePassword(String newPassword) async {
    if (_isDemo) {
      throw StateError('Authentication service is not configured.');
    }
    await _service.updatePassword(newPassword);
    _passwordRecoveryPending = false;
  }

  @override
  Future<void> resendEmailVerification() async {
    if (_isDemo) {
      throw StateError('Authentication service is not configured.');
    }
    await _service.resendEmailVerification();
  }

  @override
  List<String> get connectedProviders => _service.connectedProviders;

  @override
  Future<void> signOut() async {
    _passwordRecoveryPending = false;
    if (_isDemo) return;
    await _service.signOut();
  }

  @override
  Future<void> deleteAccount() async {
    _passwordRecoveryPending = false;
    if (_isDemo) {
      throw StateError('Authentication service is not configured.');
    }
    await _service.deleteAccount();
  }

}

/// Mock implementation — returns the demo user instantly.
class MockAuthenticationRepository implements AuthenticationRepository {
  MockAuthenticationRepository({
    AppUser? initialUser,
    bool pendingPasswordRecovery = false,
  })  : _currentUser = initialUser,
        _passwordRecoveryPending = pendingPasswordRecovery;

  final StreamController<AppUser?> _controller =
      StreamController<AppUser?>.broadcast();
  AppUser? _currentUser;

  @override
  Stream<AppUser?> authStateChanges() async* {
    yield _currentUser;
    yield* _controller.stream;
  }

  @override
  AppUser? get currentUser => _currentUser;

  @override
  Future<AppUser?> refreshUserRole() async => _currentUser;

  @override
  bool get isAuthenticated => _currentUser != null;

  @override
  Future<AppUser> signInWithGoogle() => _demoSignIn();

  @override
  Future<AppUser> signInWithApple() => _demoSignIn();

  @override
  Future<AppUser> signUpWithEmail({
    required String email,
    required String password,
    String? fullName,
  }) =>
      _demoSignIn(email: email, fullName: fullName);

  @override
  Future<AppUser> signInWithEmail({
    required String email,
    required String password,
  }) =>
      _demoSignIn(email: email);

  @override
  Future<void> resetPassword(String email) async {}

  bool _passwordRecoveryPending;

  @override
  bool get isPasswordRecoveryPending => _passwordRecoveryPending;

  @override
  Future<void> updatePassword(String newPassword) async {
    _passwordRecoveryPending = false;
  }

  @override
  Future<void> resendEmailVerification() async {}

  @override
  List<String> get connectedProviders => ['google'];

  @override
  Future<void> signOut() async {
    _passwordRecoveryPending = false;
    _currentUser = null;
    _controller.add(null);
  }

  @override
  Future<void> deleteAccount() async {
    _passwordRecoveryPending = false;
    _currentUser = null;
    _controller.add(null);
  }

  Future<AppUser> _demoSignIn({String? email, String? fullName}) async {
    final user = AppUser(
      id: 'demo-user',
      email: email ?? 'demo@ecocast.app',
      fullName: (fullName != null && fullName.trim().isNotEmpty)
          ? fullName.trim()
          : 'Demo Creator',
    );
    _currentUser = user;
    _controller.add(user);
    return user;
  }

  void dispose() => _controller.close();
}

// ── Riverpod providers ────────────────────────────────────────────────

final authenticationRepositoryProvider =
    Provider<AuthenticationRepository>((ref) {
  if (!SupabaseConfig.isConfigured) {
    throw StateError(
      'Supabase authentication is not configured. Build with production '
      'Supabase credentials before starting the app.',
    );
  }
  return SupabaseAuthenticationRepository();
});

final authUserProvider = StreamNotifierProvider<AuthUserNotifier, AppUser?>(
  AuthUserNotifier.new,
);

class AuthUserNotifier extends StreamNotifier<AppUser?> {
  @override
  Stream<AppUser?> build() {
    return ref.watch(authenticationRepositoryProvider).authStateChanges();
  }

  Future<AppUser> signInWithGoogle() async {
    final repo = ref.read(authenticationRepositoryProvider);
    return repo.signInWithGoogle();
  }

  Future<AppUser> signInWithApple() async {
    final repo = ref.read(authenticationRepositoryProvider);
    return repo.signInWithApple();
  }

  Future<AppUser> signUpWithEmail({
    required String email,
    required String password,
    String? fullName,
  }) async {
    final repo = ref.read(authenticationRepositoryProvider);
    return repo.signUpWithEmail(
      email: email,
      password: password,
      fullName: fullName,
    );
  }

  Future<AppUser> signInWithEmail({
    required String email,
    required String password,
  }) async {
    final repo = ref.read(authenticationRepositoryProvider);
    return repo.signInWithEmail(email: email, password: password);
  }

  Future<void> resetPassword(String email) async {
    final repo = ref.read(authenticationRepositoryProvider);
    return repo.resetPassword(email);
  }

  Future<void> updatePassword(String newPassword) async {
    final repo = ref.read(authenticationRepositoryProvider);
    return repo.updatePassword(newPassword);
  }

  Future<void> signOut() async {
    final repo = ref.read(authenticationRepositoryProvider);
    return repo.signOut();
  }

  /// Re-reads the signed-in user's role from the backend and emits the
  /// updated user on the stream — used after a server-side role change
  /// (e.g. creator activation) so creator gates unlock immediately without
  /// requiring a sign-out/sign-in.
  Future<void> refreshCurrentUser() async {
    final repo = ref.read(authenticationRepositoryProvider);
    final user = await repo.refreshUserRole();
    // StreamNotifier state is AsyncValue — emit the refreshed user onto the
    // stream so every currentUserProvider consumer rebuilds immediately.
    state = AsyncValue<AppUser?>.data(user);
  }
}

final currentUserProvider = Provider<AppUser?>((ref) {
  return ref.watch(authUserProvider).value;
});

/// Whether the current session is a password-recovery session (user arrived
/// via a reset-email link and must set a new password). The router forces
/// `/reset-password` while this is true.
final passwordRecoveryProvider =
    NotifierProvider<PasswordRecoveryNotifier, bool>(PasswordRecoveryNotifier.new);

class PasswordRecoveryNotifier extends Notifier<bool> {
  @override
  bool build() {
    final repo = ref.watch(authenticationRepositoryProvider);
    // Rebuild whenever the auth stream emits — a `passwordRecovery` event
    // flips the repository flag in real mode, and overrides (tests) swap the
    // whole repository. (watched, not listened: a listen here creates a
    // circular dependency when auth actions read this notifier.)
    ref.watch(authUserProvider);
    return repo.isPasswordRecoveryPending;
  }

  /// Clears the recovery flag once the new password has been set.
  void complete() {
    state = false;
  }
}