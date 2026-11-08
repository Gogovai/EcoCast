import 'package:flutter_test/flutter_test.dart';

import 'package:ecocast/core/config/app_environment.dart';
import 'package:ecocast/core/config/supabase_config.dart';

/// The active environment is selected explicitly at build time:
///   flutter test test/environment_config_test.dart                          (development)
///   flutter test test/environment_config_test.dart --dart-define=APP_ENV=staging
///   flutter test test/environment_config_test.dart --dart-define=APP_ENV=production
///
/// Credential contract: an explicit `--dart-define=SUPABASE_URL` /
/// `SUPABASE_ANON_KEY` always wins. Without explicit defines, only a
/// production build falls back to the EcoCast production project. Development
/// (the default for a plain test run) and staging stay disconnected so a local
/// or staging build can never write to production by accident.
void main() {
  // True only for a plain `flutter test` run (no --dart-define), which is the
  // only configuration where the fallback defaults below are observable.
  const noDefines =
      String.fromEnvironment('APP_ENV') == '' &&
      String.fromEnvironment('SUPABASE_URL') == '' &&
      String.fromEnvironment('SUPABASE_ANON_KEY') == '';

  test('environment defaults to development when not explicitly set', () {
    if (!noDefines) return;
    // The label is still never inferred — only APP_ENV=production opts in.
    expect(AppEnvironment.current, AppEnvironment.development);
    expect(SupabaseConfig.env, AppEnvironment.development);
  });

  test('development does not fall back to the production project', () {
    if (!noDefines) return;
    expect(SupabaseConfig.url, isEmpty);
    expect(SupabaseConfig.anonKey, isEmpty);
    expect(SupabaseConfig.isConfigured, isFalse);
    expect(SupabaseConfig.configWarning, isNotNull);
  });

  test('staging requires explicit Supabase credentials', () {
    if (AppEnvironment.current != AppEnvironment.staging ||
        String.fromEnvironment('SUPABASE_URL') != '' ||
        String.fromEnvironment('SUPABASE_ANON_KEY') != '') {
      return;
    }
    expect(SupabaseConfig.url, isEmpty);
    expect(SupabaseConfig.anonKey, isEmpty);
    expect(SupabaseConfig.isConfigured, isFalse);
    expect(SupabaseConfig.configWarning, isNotNull);
  });

  test(
    'empty credentials are never considered configured (deploy regression)',
    () {
      // The October 2026 outage: `--dart-define=SUPABASE_URL=""` overrode the
      // production default, baked an empty URL into the bundle, and sign-in
      // POSTed to the app's own origin (Vercel answered 405). Empty creds must
      // send a build to demo mode instead of issuing auth requests.
      expect(
        SupabaseConfig.isConfiguredWith(url: '', anonKey: 'anything'),
        isFalse,
      );
      expect(
        SupabaseConfig.isConfiguredWith(
          url: 'https://x.supabase.co',
          anonKey: '',
        ),
        isFalse,
      );
      expect(
        SupabaseConfig.isConfiguredWith(
          url: 'not-a-url',
          anonKey: 'test-public-key',
        ),
        isFalse,
      );
      expect(
        SupabaseConfig.isConfiguredWith(
          url: 'http://localhost:54321',
          anonKey: 'test-public-key',
        ),
        isTrue,
      );
      expect(
        SupabaseConfig.isConfiguredWith(
          url: SupabaseConfig.productionUrl,
          anonKey: SupabaseConfig.productionAnonKey,
        ),
        isTrue,
      );
    },
  );

  test('both blank overrides restore production fallback but never in staging', () {
    const explicitUrl = String.fromEnvironment('SUPABASE_URL');
    const explicitKey = String.fromEnvironment('SUPABASE_ANON_KEY');
    if (explicitUrl.trim().isNotEmpty || explicitKey.trim().isNotEmpty) return;

    if (AppEnvironment.current == AppEnvironment.production) {
      expect(SupabaseConfig.url, SupabaseConfig.productionUrl);
      expect(SupabaseConfig.anonKey, SupabaseConfig.productionAnonKey);
      expect(SupabaseConfig.isConfigured, isTrue);
    } else {
      expect(SupabaseConfig.url, isEmpty);
      expect(SupabaseConfig.anonKey, isEmpty);
      expect(SupabaseConfig.isConfigured, isFalse);
    }
  });

  test('only one Supabase define supplied is rejected', () {
    const explicitUrl = String.fromEnvironment('SUPABASE_URL');
    const explicitKey = String.fromEnvironment('SUPABASE_ANON_KEY');
    if (explicitUrl.trim().isNotEmpty && explicitKey.trim().isEmpty) {
      expect(SupabaseConfig.anonKey, isEmpty);
      expect(SupabaseConfig.isConfigured, isFalse);
    }
    if (explicitKey.trim().isNotEmpty && explicitUrl.trim().isEmpty) {
      expect(SupabaseConfig.url, isEmpty);
      expect(SupabaseConfig.isConfigured, isFalse);
    }
  });

  test('isConfigured and configWarning are exact inverses', () {
    if (SupabaseConfig.isConfigured) {
      expect(SupabaseConfig.configWarning, isNull);
      expect(SupabaseConfig.url, isNot(contains('your-project')));
      expect(SupabaseConfig.anonKey, isNot(contains('your-anon')));
    } else {
      // When a build has incomplete or placeholder credentials.
      expect(SupabaseConfig.configWarning, isNotNull);
    }
  });
}
