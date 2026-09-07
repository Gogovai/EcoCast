import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import 'app_user.dart';

/// Wraps Supabase Auth operations for EcoCast.
///
/// Handles Google, Apple, and email/password authentication with
/// error handling, session persistence, and offline awareness.
///
/// ## Demo mode
/// Supabase is not initialized yet in this build (see `main.dart`), and the
/// config ships with placeholder credentials. While that is the case the
/// service runs in **demo mode**: `isDemoMode` is true, `Supabase.instance`
/// is never touched (its uninitialized-access assertion would crash the app),
/// and auth calls are simulated with an in-memory [AppUser] through
/// [demoAuthStateChanges]. Screens therefore work end-to-end until real
/// Supabase credentials are wired up via `--dart-define`.
class AuthService {
  AuthService({SupabaseClient? client})
      : _client = client ?? _resolveSupabaseClient();

  final SupabaseClient? _client;

  /// Resolves the real Supabase client, or `null` (demo mode) when no
  /// credentials are configured or the SDK isn't initialized.
  static SupabaseClient? _resolveSupabaseClient() {
    // Placeholder credentials → real calls would fail anyway; stay in demo.
    if (SupabaseConfig.url.contains('your-project') ||
        SupabaseConfig.anonKey.contains('your-anon')) {
      return null;
    }
    try {
      return Supabase.instance.client;
    } catch (_) {
      // Not initialized yet — `Supabase.instance` asserts in debug builds.
      return null;
    }
  }

  /// True when the backend isn't wired up and auth is simulated locally.
  bool get isDemoMode => _client == null;

  // ── Demo-mode stream ────────────────────────────────────────────────
  // The controller lives for the app lifetime (the service is held by the
  // repository providers) — never closed on purpose.

  final StreamController<AppUser?> _demoController =
      StreamController<AppUser?>.broadcast();

  /// The current in-memory demo user (null while signed out). Replayed to
  /// every new listener so a subscription established *after* a sign-in still
  /// observes the signed-in user (broadcast controllers don't replay).
  AppUser? _currentDemoUser;

  /// Emits the in-memory demo user (or null on sign-out) in demo mode.
  ///
  /// Replays the current user first, then follows live changes — this keeps
  /// the auth state consistent even if the Riverpod element subscribes late.
  Stream<AppUser?> get demoAuthStateChanges async* {
    yield _currentDemoUser;
    yield* _demoController.stream;
  }

  /// Publishes a demo user to [demoAuthStateChanges] (demo mode only).
  void emitDemoUser(AppUser? user) {
    _currentDemoUser = user;
    _demoController.add(user);
  }

  // ── Stream & getters ────────────────────────────────────────────────

  /// Stream of auth state changes. Emits when the user signs in, signs out,
  /// or a token refresh occurs.
  ///
  /// Only valid in real mode — callers must branch on [isDemoMode] first and
  /// use [demoAuthStateChanges] instead; reads while in demo mode fail loudly.
  Stream<AuthState> get authStateChanges {
    assert(!isDemoMode, 'authStateChanges is unavailable in demo mode.');
    if (isDemoMode) {
      throw StateError('authStateChanges is unavailable in demo mode.');
    }
    return _client!.auth.onAuthStateChange;
  }

  /// Current session, or null if signed out.
  Session? get currentSession => _client?.auth.currentSession;

  /// Current user, or null if signed out.
  User? get currentUser => _client?.auth.currentUser;

  /// Whether a user is currently authenticated.
  bool get isAuthenticated => currentUser != null;

  // ── Google Sign-In ──────────────────────────────────────────────────

  /// Signs in with Google via Supabase OAuth.
  ///
  /// Returns the [User] on success, or throws an [AuthException].
  Future<User> signInWithGoogle() async {
    try {
      await _client!.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: kIsWeb
            ? '${Uri.base.origin}/#/auth/callback'
            : 'io.ecocast.app://login-callback/',
        scopes: 'email profile',
      );
      // After OAuth redirect, the session is restored automatically.
      // For mobile, the app resumes via deep link and the stream fires.
      // We return the current user after a brief wait for the stream.
      if (currentUser != null) return currentUser!;
      // Fallback: wait for auth state change (max 30s).
      return await _waitForUser();
    } catch (e) {
      debugPrint('Google sign-in error: $e');
      rethrow;
    }
  }

  // ── Apple Sign-In ───────────────────────────────────────────────────

  /// Signs in with Apple via Supabase OAuth.
  Future<User> signInWithApple() async {
    try {
      await _client!.auth.signInWithOAuth(
        OAuthProvider.apple,
        redirectTo: kIsWeb
            ? '${Uri.base.origin}/#/auth/callback'
            : 'io.ecocast.app://login-callback/',
        scopes: 'email name',
      );
      if (currentUser != null) return currentUser!;
      return await _waitForUser();
    } catch (e) {
      debugPrint('Apple sign-in error: $e');
      rethrow;
    }
  }

  // ── Email & Password ────────────────────────────────────────────────

  /// Creates a new account with email and password.
  Future<User> signUpWithEmail({
    required String email,
    required String password,
    String? fullName,
  }) async {
    try {
      final response = await _client!.auth.signUp(
        email: email,
        password: password,
        // Every new account is a Listener by default — creator onboarding
        // happens later from Settings (never during signup). The local
        // Supabase trigger (`handle_new_auth_user`) picks up this role.
        data: {'full_name': ?fullName, 'role': 'listener'},
      );
      if (response.user == null) {
        throw const AuthException('Sign up failed — no user returned.');
      }
      return response.user!;
    } on AuthException {
      rethrow;
    } catch (e) {
      debugPrint('Email sign-up error: $e');
      rethrow;
    }
  }

  /// Signs in with email and password.
  Future<User> signInWithEmail({
    required String email,
    required String password,
  }) async {
    try {
      final response = await _client!.auth.signInWithPassword(
        email: email,
        password: password,
      );
      if (response.user == null) {
        throw const AuthException('Sign in failed — no user returned.');
      }
      return response.user!;
    } on AuthException {
      rethrow;
    } catch (e) {
      debugPrint('Email sign-in error: $e');
      rethrow;
    }
  }

  // ── Password Reset ──────────────────────────────────────────────────

  /// Sends a password reset email.
  Future<void> resetPassword(String email) async {
    try {
      await _client!.auth.resetPasswordForEmail(
        email,
        redirectTo: kIsWeb
            ? '${Uri.base.origin}/#/auth/reset-password'
            : 'io.ecocast.app://login-callback/',
      );
    } on AuthException {
      rethrow;
    } catch (e) {
      debugPrint('Password reset error: $e');
      rethrow;
    }
  }

  /// Resends the email-verification OTP for the signed-in user's email.
  Future<void> resendEmailVerification() async {
    final email = currentUser?.email;
    if (email == null || email.isEmpty) {
      // Never silently claim success when there is no session to resend from.
      throw StateError('No signed-in session to resend verification to.');
    }
    try {
      await _client!.auth.resend(
        type: OtpType.email,
        email: email,
      );
    } catch (e) {
      debugPrint('Resend verification error: $e');
      rethrow;
    }
  }

  /// Updates the user's password (called from the reset-password callback).
  ///
  /// After the change, every *other* active session is revoked so old
  /// devices can't keep using stale tokens (the current session stays).
  Future<void> updatePassword(String newPassword) async {
    try {
      await _client!.auth.updateUser(
        UserAttributes(password: newPassword),
      );
      // Revoke all other sessions (not `global`, which would also sign out
      // this device mid-flow). Failure here is non-fatal: the password
      // itself is already updated.
      try {
        await _client.auth.signOut(scope: SignOutScope.others);
      } catch (e) {
        debugPrint('Other-session revocation error: $e');
      }
    } on AuthException {
      rethrow;
    } catch (e) {
      debugPrint('Password update error: $e');
      rethrow;
    }
  }

  // ── Sign Out ────────────────────────────────────────────────────────

  /// Signs out from all providers and clears the session.
  Future<void> signOut() async {
    try {
      await _client!.auth.signOut(scope: SignOutScope.global);
    } catch (e) {
      debugPrint('Sign-out error: $e');
      rethrow;
    }
  }

  /// Permanently deletes the signed-in user's account (Supabase Auth).
  ///
  /// Client-side account deletion goes through the SECURITY DEFINER RPC
  /// `delete_account` (the GoTrue admin API is server-only and not exposed
  /// on the client SDK). The function deletes the calling user's row from
  /// `auth.users`; cascading foreign keys clean up profiles, settings, and
  /// engagement rows. An anonymous (non-authenticated) call is rejected by
  /// the function itself.
  Future<void> deleteAccount() async {
    try {
      await _client!.rpc('delete_account');
    } catch (e) {
      debugPrint('Account deletion error: $e');
      rethrow;
    }
  }

  // ── User Profile Helpers ────────────────────────────────────────────

  /// Returns the display name from the user metadata, falling back to email.
  String get displayName {
    final user = currentUser;
    if (user == null) return '';
    return user.userMetadata?['full_name'] as String? ??
        user.userMetadata?['name'] as String? ??
        user.email ??
        'User';
  }

  /// Returns the avatar URL from the user metadata.
  String? get avatarUrl {
    final user = currentUser;
    if (user == null) return null;
    return user.userMetadata?['avatar_url'] as String? ??
        user.userMetadata?['picture'] as String?;
  }

  /// Returns the user's email.
  String? get email => currentUser?.email;

  /// The OAuth providers linked to the signed-in account (e.g. `google`,
  /// `apple`), derived from the user's app metadata.
  List<String> get connectedProviders {
    final user = currentUser;
    final provider = user?.appMetadata['provider'] as String?;
    if (provider == null || provider.isEmpty) return const [];
    return [provider];
  }

  // ── Private helpers ─────────────────────────────────────────────────

  /// Waits for the auth state to emit a user (used after OAuth redirect).
  Future<User> _waitForUser() async {
    final completer = Completer<User>();
    final sub = authStateChanges.listen((state) {
      if (state.event == AuthChangeEvent.signedIn && state.session != null) {
        if (!completer.isCompleted) {
          completer.complete(state.session!.user);
        }
      }
    });

    // Timeout after 30 seconds (cancelled on success so the timer never
    // outlives the await).
    final timeout = Timer(const Duration(seconds: 30), () {
      if (!completer.isCompleted) {
        completer.completeError(
          const AuthException('Sign-in timed out. Please try again.'),
        );
      }
    });

    try {
      return await completer.future;
    } finally {
      timeout.cancel();
      sub.cancel();
    }
  }
}
