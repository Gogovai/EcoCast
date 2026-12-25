import 'avatar_upload.dart';
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config/supabase_config.dart';
import '../core/services/app_user.dart';
import '../core/services/auth_service.dart';
import '../core/services/fcm_service.dart';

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

  /// Returns the signed-in user's age-verification fields, or null when
  /// there is no authenticated user or profile.
  Future<Map<String, dynamic>?> getCurrentUserProfile();

  /// Sign in with Google.
  Future<AppUser> signInWithGoogle();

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

  /// The OAuth providers linked to the signed-in account (e.g. google).
  List<String> get connectedProviders;

  /// Sign out.
  Future<void> signOut({bool allDevices = false});

  /// Permanently delete the signed-in account.
  Future<void> deleteAccount();
}

/// Supabase-backed implementation wrapping [AuthService].
///
/// Maps Supabase auth state to [AppUser] and persists the session through
/// the Supabase client (shared_preferences on mobile, localStorage on web),
/// so login is restored automatically after an app restart.
class SupabaseAuthenticationRepository implements AuthenticationRepository {
  SupabaseAuthenticationRepository({AuthService? service, this.unregisterDevicePush})
    : _service = service ?? AuthService();

  final AuthService _service;
  final Future<void> Function()? unregisterDevicePush;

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
    Future<Map<String, dynamic>?> loadProfile() async {
      try {
        return await client
            ?.from('profiles')
            .select('display_name,username,avatar_url')
            .eq('id', user.id)
            .maybeSingle();
      } catch (error) {
        debugPrint('[auth] canonical profile refresh failed: $error');
        return null;
      }
    }

    final profileRequest = loadProfile();
    Map<String, dynamic>? row;
    try {
      row = await client
          ?.from('users')
          .select('role,avatar_url,full_name,username')
          .eq('id', user.id)
          .maybeSingle();
      if (row == null && client != null) {
        // Row missing (pre-migration account) — re-provision it, then retry.
        await ensureUserProfile();
        row = await client
            .from('users')
            .select('role,avatar_url,full_name,username')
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
    // Profiles is the canonical source for identity edits; users and OAuth
    // metadata are mirrors that may lag behind. Read it independently so a
    // transient profile request failure cannot erase the resolved role.
    final profile = await profileRequest;
    final authUser = AppUser.fromSupabaseUser(user);
    return authUser.copyWith(
      role: role,
      avatarUrl: profile?['avatar_url'] as String? ??
          row?['avatar_url'] as String? ??
          authUser.avatarUrl,
      fullName: profile?['display_name'] as String? ??
          row?['full_name'] as String? ??
          authUser.fullName,
      username: profile?['username'] as String? ??
          row?['username'] as String? ??
          authUser.username,
    );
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
      debugPrint(
        '[auth] ensure_user_profile RPC failed, using manual upserts: $e',
      );
    }
    final user = resolved.auth.currentUser;
    if (user == null) return;
    final metadata = user.userMetadata ?? {};
    final email = user.email ?? '';
    final username = metadata['username'] as String? ?? email.split('@').first;
    final fullName =
        metadata['full_name'] as String? ?? metadata['name'] as String? ?? '';
    final avatar =
        metadata['avatar_url'] as String? ?? metadata['picture'] as String?;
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
      await resolved.from('settings').upsert({
        'user_id': user.id,
      }, onConflict: 'user_id');
    } catch (e) {
      debugPrint('[auth] manual user profile upsert failed: $e');
    }
  }

  /// Backfills `profiles.avatar_url` from the signed-in user's OAuth
  /// metadata when the stored row is empty. Older signup flows created the
  /// profiles row without copying the provider picture, which left Google
  /// accounts showing the generic person icon on stage/header avatars.
  /// Avatar-only — never touches display_name/username.
  static Future<void> backfillAvatarFromMetadata({
    SupabaseClient? client,
  }) async {
    final resolved = client ?? SupabaseConfig.tryResolveClient();
    if (resolved == null) return;
    final user = resolved.auth.currentUser;
    if (user == null) return;
    final metadata = user.userMetadata ?? {};
    final avatar =
        metadata['avatar_url'] as String? ?? metadata['picture'] as String?;
    if (avatar == null || avatar.isEmpty) return;
    try {
      final row = await resolved
          .from('profiles')
          .select('avatar_url')
          .eq('id', user.id)
          .maybeSingle();
      if (row == null) return;
      if ((row['avatar_url'] as String? ?? '').isNotEmpty) return;
      await resolved
          .from('profiles')
          .update({'avatar_url': avatar})
          .eq('id', user.id);
      debugPrint('[auth] backfilled profiles.avatar_url from OAuth metadata');
    } catch (e) {
      debugPrint('[auth] avatar backfill skipped: $e');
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
    AppUser? lastUser;
    return _service.authStateChanges.where((state) {
      final user = state.session?.user;
      return state.event != AuthChangeEvent.tokenRefreshed ||
          user == null || user.id != lastUser?.id;
    }).asyncMap((state) async {
      if (state.event == AuthChangeEvent.passwordRecovery) {
        _passwordRecoveryPending = true;
      }
      if (state.event == AuthChangeEvent.signedOut) {
        lastUser = null;
        return null;
      }
      final user = state.session?.user ?? _service.currentUser;
      lastUser = await _userWithRole(user);
      return lastUser;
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
  Future<Map<String, dynamic>?> getCurrentUserProfile() async {
    final client = SupabaseConfig.tryResolveClient();
    final userId = client?.auth.currentUser?.id;
    if (client == null || userId == null) return null;

    // Privacy-safe: never fetch sensitive profile columns through the
    // globally readable public profiles table. The backend returns only
    // the authenticated user's fields and grants this RPC to auth only.
    final result = await client.rpc('get_my_profile_sensitive');
    return result is Map ? Map<String, dynamic>.from(result) : null;
  }

  @override
  Future<AppUser> signInWithGoogle() async {
    return AppUser.fromSupabaseUser(await _service.signInWithGoogle());
  }

  @override
  Future<AppUser> signUpWithEmail({
    required String email,
    required String password,
    String? fullName,
  }) async {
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
    return AppUser.fromSupabaseUser(
      await _service.signInWithEmail(email: email, password: password),
    );
  }

  @override
  Future<void> resetPassword(String email) async {
    await _service.resetPassword(email);
  }

  @override
  Future<void> updatePassword(String newPassword) async {
    await _service.updatePassword(newPassword);
    _passwordRecoveryPending = false;
  }

  @override
  Future<void> resendEmailVerification() async {
    await _service.resendEmailVerification();
  }

  @override
  List<String> get connectedProviders => _service.connectedProviders;

  @override
  Future<void> signOut({bool allDevices = false}) async {
    _passwordRecoveryPending = false;
    // The backend token-revocation RPC relies on auth.uid(). Remove push
    // registrations while the global sign-out still has a valid session.
    final client = SupabaseConfig.tryResolveClient();
    final currentUserId = client?.auth.currentUser?.id;
    if (allDevices && currentUserId != null) {
      try {
        await client!
            .from('push_tokens')
            .delete()
            .eq('user_id', currentUserId);
      } catch (error) {
        // The sign-out must remain possible when the user is offline.
        debugPrint('[auth] pre-logout push token cleanup failed: $error');
      }
    }
    if (!allDevices) await unregisterDevicePush?.call();
    await _service.signOut(allDevices: allDevices);
  }

  @override
  Future<void> deleteAccount() async {
    _passwordRecoveryPending = false;
    await _service.deleteAccount();
  }
}

// ── Riverpod providers ────────────────────────────────────────────────

final authenticationRepositoryProvider = Provider<AuthenticationRepository>((
  ref,
) {
  if (!SupabaseConfig.isConfigured) {
    return _NullAuthenticationRepository();
  }
  return SupabaseAuthenticationRepository(
    unregisterDevicePush: () => ref.read(fcmServiceProvider).unregisterCurrentDevice(),
  );
});

/// Fallback when Supabase is not yet initialized.
class _NullAuthenticationRepository implements AuthenticationRepository {
  @override
  Stream<AppUser?> authStateChanges() => Stream.value(null);
  @override
  Future<AppUser?> refreshUserRole() async => null;
  @override
  bool get isAuthenticated => false;
  @override
  Future<Map<String, dynamic>?> getCurrentUserProfile() async => null;
  @override
  AppUser? get currentUser => null;
  @override
  Future<AppUser> signInWithGoogle() async =>
      throw UnsupportedError('Supabase not ready');
  @override
  Future<AppUser> signUpWithEmail({
    required String email,
    required String password,
    String? fullName,
  }) async => throw UnsupportedError('Supabase not ready');
  @override
  Future<AppUser> signInWithEmail({
    required String email,
    required String password,
  }) async => throw UnsupportedError('Supabase not ready');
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
    final user = await repo.signInWithGoogle();
    state = AsyncValue<AppUser?>.data(user);
    return user;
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
    final user = await repo.signInWithEmail(email: email, password: password);
    state = AsyncValue<AppUser?>.data(user);
    return user;
  }

  Future<void> resetPassword(String email) async {
    final repo = ref.read(authenticationRepositoryProvider);
    return repo.resetPassword(email);
  }

  Future<void> updatePassword(String newPassword) async {
    final repo = ref.read(authenticationRepositoryProvider);
    return repo.updatePassword(newPassword);
  }

  /// Verifies the email signup OTP. In demo/test mode (no resolved Supabase
  /// client) any code is accepted so the onboarding flow stays exercisable
  /// while the backend is not wired up.
  Future<void> verifyOtp({required String email, required String token}) async {
    final client = SupabaseConfig.tryResolveClient();
    if (client == null) {
      throw StateError('Authentication is unavailable. Check the Supabase connection.');
    }
    final response = await client.auth.verifyOTP(
      type: OtpType.signup,
      email: email,
      token: token.trim(),
    );
    if (response.session == null) {
      throw const AuthException('Invalid verification code.');
    }
  }

  /// Resends the signup verification OTP to [email].
  Future<void> resendOtp({required String email}) async {
    final client = SupabaseConfig.tryResolveClient();
    if (client == null) {
      throw StateError('Authentication is unavailable. Check the Supabase connection.');
    }
    await client.auth.resend(type: OtpType.signup, email: email);
  }

  /// Saves the signed-in user's onboarding profile (display name, bio and
  /// optional avatar) and re-emits the refreshed user so the app unlocks.
  Future<void> updateProfile({
    required String displayName,
    String? bio,
    Uint8List? avatarBytes,
    String? avatarExt,
  }) async {
    final userId = ref.read(currentUserProvider)?.id;
    final client = SupabaseConfig.tryResolveClient();
    if (client == null || userId == null) {
      throw StateError('Sign in before completing your profile.');
    }

    String? avatarUrl;
    if (avatarBytes != null) {
      avatarUrl = await uploadProfileAvatar(client, avatarBytes);
    }

    await client
        .from('users')
        .update({'full_name': displayName, 'avatar_url': ?avatarUrl})
        .eq('id', userId);
    await client
        .from('profiles')
        .update({
          'display_name': displayName,
          if (bio != null && bio.isNotEmpty) 'bio': bio,
          'avatar_url': ?avatarUrl,
        })
        .eq('id', userId);
    await refreshCurrentUser();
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
  final auth = ref.watch(authUserProvider);
  if (auth.value == null) {
    return ref.watch(authenticationRepositoryProvider).currentUser;
  }
  return auth.value;
});

/// Whether the current session is a password-recovery session (user arrived
/// via a reset-email link and must set a new password). The router forces
/// `/reset-password` while this is true.
final passwordRecoveryProvider =
    NotifierProvider<PasswordRecoveryNotifier, bool>(
      PasswordRecoveryNotifier.new,
    );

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
