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
///   2. Per-environment defaults:
///      • production → the EcoCast production project (only reachable when
///        `APP_ENV=production` was explicitly set);
///      • development / staging → placeholders (demo mode) until a real
///        project URL/key are supplied for that environment.
///
/// Safety: a non-production environment that resolves to the production
/// project URL is **refused** — [isConfigured] becomes false and
/// [configWarning] explains why. Development builds can never silently run
/// against production.
abstract final class SupabaseConfig {
  /// The active environment (defaults to development; never inferred).
  static const AppEnvironment env = AppEnvironment.current;

  /// The EcoCast production Supabase project (West EU — Paris).
  static const String productionUrl = 'https://rxhtbajuimtfnjbqhfji.supabase.co';

  /// Public (anon) key for the EcoCast production project — safe to ship;
  /// RLS protects the data.
  static const String productionAnonKey =
      'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InJ4aHRiYWp1aW10Zm5qYnFoZmppIiwicm9sZSI6ImFub24iLCJpYXQiOjE3ODU1Njg0MDgsImV4cCI6MjEwMTE0NDQwOH0.DDUX42kUvnnFxsWotV5qr1eP6Vc5gXJhF3_EDHeQwio';

  static const String _defaultUrl = env == AppEnvironment.production
      ? productionUrl
      : 'https://your-project.supabase.co';
  static const String _defaultAnonKey = env == AppEnvironment.production
      ? productionAnonKey
      : 'your-anon-key';

  /// Supabase API URL for the active environment. Explicit defines win;
  /// otherwise the per-environment default applies.
  static const String url =
      String.fromEnvironment('SUPABASE_URL', defaultValue: _defaultUrl);

  /// Supabase anon/public key for the active environment.
  static const String anonKey =
      String.fromEnvironment('SUPABASE_ANON_KEY', defaultValue: _defaultAnonKey);

  /// Whether real Supabase credentials are configured for the active
  /// environment (not placeholders, and not production sneaking into a
  /// non-production build).
  static bool get isConfigured {
    if (url.contains('your-project') || anonKey.contains('your-anon')) {
      return false;
    }
    // Non-production environments must never connect to production.
    if (env != AppEnvironment.production && url == productionUrl) {
      return false;
    }
    return true;
  }

  /// Non-null when the active environment is not usable, with the reason.
  /// Surfaced loudly at startup (see `main.dart`) so a misconfigured build
  /// is obvious instead of silently degrading.
  static String? get configWarning {
    if (env != AppEnvironment.production && url == productionUrl) {
      return 'APP_ENV is "${env.label}" but SUPABASE_URL points at the '
          'production project. Refusing to connect: build with '
          '--dart-define=APP_ENV=production to use production, or point '
          'SUPABASE_URL at a development/staging project.';
    }
    if (!isConfigured) {
      return 'Supabase is not configured for ${env.label} — running in demo '
          'mode. Provide --dart-define=SUPABASE_URL and '
          '--dart-define=SUPABASE_ANON_KEY (and APP_ENV, which defaults to '
          'development) to connect to a real project.';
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
