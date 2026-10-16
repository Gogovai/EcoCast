import 'package:flutter_test/flutter_test.dart';

import 'package:ecocast/core/config/app_environment.dart';
import 'package:ecocast/core/config/supabase_config.dart';

/// The active environment is selected explicitly at build time:
///   flutter test test/environment_config_test.dart                          (development)
///   flutter test test/environment_config_test.dart --dart-define=APP_ENV=staging
///   flutter test test/environment_config_test.dart --dart-define=APP_ENV=production
///
/// Credential contract: an explicit `--dart-define=SUPABASE_URL` /
/// `SUPABASE_ANON_KEY` always wins. With no defines, **every** environment
/// falls back to the EcoCast production project — there is no placeholder
/// default, so [SupabaseConfig.isConfigured] is true and
/// [SupabaseConfig.configWarning] is null for a plain build.
void main() {
  // True only for a plain `flutter test` run (no --dart-define), which is the
  // only configuration where the fallback defaults below are observable.
  const noDefines =
      String.fromEnvironment('APP_ENV') == '' &&
      String.fromEnvironment('SUPABASE_URL') == '';

  test('environment defaults to development when not explicitly set', () {
    if (!noDefines) return;
    // The label is still never inferred — only APP_ENV=production opts in.
    expect(AppEnvironment.current, AppEnvironment.development);
    expect(SupabaseConfig.env, AppEnvironment.development);
  });

  test('every environment falls back to the production project', () {
    if (!noDefines) return;
    expect(SupabaseConfig.url, SupabaseConfig.productionUrl);
    expect(SupabaseConfig.anonKey, SupabaseConfig.productionAnonKey);
    expect(SupabaseConfig.isConfigured, isTrue);
    expect(SupabaseConfig.configWarning, isNull);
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

  test('isConfigured and configWarning are exact inverses', () {
    if (SupabaseConfig.isConfigured) {
      expect(SupabaseConfig.configWarning, isNull);
      expect(SupabaseConfig.url, isNot(contains('your-project')));
      expect(SupabaseConfig.anonKey, isNot(contains('your-anon')));
    } else {
      // Only reachable when placeholder credentials are supplied via defines.
      expect(SupabaseConfig.configWarning, isNotNull);
    }
  });
}
