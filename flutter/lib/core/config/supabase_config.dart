import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_environment.dart';

/// Supabase configuration for EcoCast — environment-aware.
///
/// The active environment is selected **explicitly** at build time with
/// `--dart-define=APP_ENV=development|staging|production` (see
/// [AppEnvironment]). Credentials resolve in this order:
///
///   1. `--dart-define=SUPABASE_URL` / `--dart-define=SUPABASE_ANON_KEY`
///      (any environment).
///   2. Fallback defaults: the EcoCast production project, for **every**
///      environment. There is no placeholder default, so a build with no
///      defines reaches production regardless of `APP_ENV`.
///
/// Note: `APP_ENV` selects the *label* only — it no longer gates which
/// project is reached. Pass explicit `SUPABASE_URL` / `SUPABASE_ANON_KEY`
/// defines to target a development or staging project.
abstract final class SupabaseConfig {
  /// The active environment (defaults to development; never inferred).
  static const AppEnvironment env = AppEnvironment.current;

  /// The EcoCast production Supabase project (West EU — Paris).
  static const String productionUrl = 'https://rxhtbajuimtfnjbqhfji.supabase.co';

  /// Public (anon) key for the EcoCast production project — safe to ship;
  /// RLS protects the data.
  static const String productionAnonKey =
      'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InJ4aHRiYWp1aW10Zm5qYnFoZmppIiwicm9sZSI6ImFub24iLCJpYXQiOjE3ODU1Njg0MDgsImV4cCI6MjEwMTE0NDQwOH0.DDUX42kUvnnFxsWotV5qr1eP6Vc5gXJhF3_EDHeQwio';

  static const String _defaultUrl = productionUrl;
  static const String _defaultAnonKey = productionAnonKey;

  /// Supabase API URL for the active environment. Explicit defines win;
  /// otherwise the per-environment default applies.
  static const String url =
      String.fromEnvironment('SUPABASE_URL', defaultValue: _defaultUrl);

  /// Supabase anon/public key for the active environment.
  static const String anonKey =
      String.fromEnvironment('SUPABASE_ANON_KEY', defaultValue: _defaultAnonKey);

  /// Whether real Supabase credentials are configured — i.e. [url] and
  /// [anonKey] are present and not the placeholder values.
  ///
  /// Empty values are explicitly *not* configured. Historically the deploy
  /// pipeline passed `--dart-define=SUPABASE_URL=""`, which overrides the
  /// [productionUrl] default (defaultValue only applies when the define is
  /// absent) and made the auth client issue requests against the app's own
  /// origin — failing all sign-ins with a bare HTTP 405 from the SPA rewrite.
  /// Treating empty as unconfigured sends such a build to demo mode with a
  /// loud [configWarning] instead.
  static bool get isConfigured =>
      isConfiguredWith(url: url, anonKey: anonKey);

  /// Pure predicate of [isConfigured] so the contract is directly testable.
  static bool isConfiguredWith({required String url, required String anonKey}) {
    final normalizedUrl = url.trim();
    final normalizedKey = anonKey.trim();
    if (normalizedUrl.isEmpty || normalizedKey.isEmpty) return false;
    if (normalizedUrl.contains('your-project') ||
        normalizedKey.contains('your-anon')) {
      return false;
    }
    final parsedUrl = Uri.tryParse(normalizedUrl);
    return parsedUrl != null &&
        (parsedUrl.scheme == 'http' || parsedUrl.scheme == 'https') &&
        parsedUrl.host.isNotEmpty;
  }

  /// Non-null when the active environment is not usable, with the reason.
  /// Surfaced loudly at startup (see `main.dart`) so a misconfigured build
  /// is obvious instead of silently degrading.
  static String? get configWarning {
    if (!isConfigured) {
      return 'Supabase is not configured — running in demo mode. Provide '
          '--dart-define=SUPABASE_URL and --dart-define=SUPABASE_ANON_KEY '
          'to connect to a real project.';
    }
    return null;
  }

  /// Resolves the initialized Supabase client, or `null` when not configured
  /// or not initialized yet (e.g. widget tests, demo mode). Mirrors the
  /// fallback pattern in `AuthService` so repositories can degrade to their
  /// mock implementations gracefully.
  static SupabaseClient? tryResolveClient() {
    if (!isConfigured) return null;
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }
}
