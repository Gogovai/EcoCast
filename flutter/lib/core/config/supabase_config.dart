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
///   2. Only production builds fall back to the production project.
///      Development and staging builds without explicit credentials remain
///      disconnected instead of silently writing to production.
abstract final class SupabaseConfig {
  /// The active environment (defaults to development; never inferred).
  static const AppEnvironment env = AppEnvironment.current;

  /// The EcoCast production Supabase project (West EU — Paris).
  static const String productionUrl =
      'https://rxhtbajuimtfnjbqhfji.supabase.co';

  /// Public (anon) key for the EcoCast production project — safe to ship;
  /// RLS protects the data.
  static const String productionAnonKey =
      'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InJ4aHRiYWp1aW10Zm5qYnFoZmppIiwicm9sZSI6ImFub24iLCJpYXQiOjE3ODU1Njg0MDgsImV4cCI6MjEwMTE0NDQwOH0.DDUX42kUvnnFxsWotV5qr1eP6Vc5gXJhF3_EDHeQwio';

  static const String _defaultUrl = env == AppEnvironment.production
      ? productionUrl
      : '';
  static const String _defaultAnonKey = env == AppEnvironment.production
      ? productionAnonKey
      : '';

  // An explicitly blank deployment define must not replace a valid
  // production fallback. A *partial* override must still fail closed; never
  // mix a custom project URL with the key of the production project.
  static const String _definedUrl = String.fromEnvironment('SUPABASE_URL');
  static const String _definedKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  /// Supabase API URL for the active environment.
  static String get url {
    final explicitUrl = _definedUrl.trim();
    final explicitKey = _definedKey.trim();
    if (explicitUrl.isNotEmpty) return explicitUrl;
    return explicitKey.isEmpty ? _defaultUrl : '';
  }

  /// Public Supabase key. Only matched URL/key override pairs are accepted.
  static String get anonKey {
    final explicitUrl = _definedUrl.trim();
    final explicitKey = _definedKey.trim();
    if (explicitKey.isNotEmpty) return explicitKey;
    return explicitUrl.isEmpty ? _defaultAnonKey : '';
  }

  /// Whether real Supabase credentials are configured — i.e. [url] and
  /// [anonKey] are present and not the placeholder values.
  ///
  /// Empty and partial overrides cannot accidentally configure a different
  /// project. Production restores its public project fallback only when
  /// *both* overrides are empty; staging/development remain disconnected.
  static bool get isConfigured => isConfiguredWith(url: url, anonKey: anonKey);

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
      return env == AppEnvironment.production
          ? 'EcoCast cannot start: production Supabase configuration is incomplete.'
          : 'Supabase is not configured — development/demo mode. Provide '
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
