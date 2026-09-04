import 'package:flutter_test/flutter_test.dart';

import 'package:ecocast/core/config/app_environment.dart';
import 'package:ecocast/core/config/supabase_config.dart';

/// Run this file three ways to prove the environment switch is explicit:
///   flutter test test/environment_config_test.dart                          (expects development)
///   flutter test test/environment_config_test.dart --dart-define=APP_ENV=staging
///   flutter test test/environment_config_test.dart --dart-define=APP_ENV=production
void main() {
  test('environment defaults to development when not explicitly set', () {
    // This branch only runs when the test is launched WITHOUT any defines —
    // proving there is no silent production default.
    if (const String.fromEnvironment('APP_ENV') == '' &&
        const String.fromEnvironment('SUPABASE_URL') == '') {
      expect(AppEnvironment.current, AppEnvironment.development);
      // Development defaults to placeholders → demo mode, never production.
      expect(SupabaseConfig.isConfigured, isFalse);
      expect(SupabaseConfig.configWarning, isNotNull);
      expect(SupabaseConfig.url == SupabaseConfig.productionUrl, isFalse);
    }
  });

  test('environment is explicitly selected and config is consistent', () {
    final env = AppEnvironment.current;
    switch (env) {
      case AppEnvironment.production:
        // Explicit production build resolves to the production project.
        expect(SupabaseConfig.url, SupabaseConfig.productionUrl);
        expect(SupabaseConfig.isConfigured, isTrue);
        expect(SupabaseConfig.configWarning, isNull);
      case AppEnvironment.staging:
        // Staging has no hardcoded default → demo mode until a real URL is
        // provided.
        expect(SupabaseConfig.isConfigured, isFalse);
        expect(SupabaseConfig.configWarning, isNotNull);
      case AppEnvironment.development:
        expect(SupabaseConfig.isConfigured, isFalse);
        expect(SupabaseConfig.configWarning, isNotNull);
    }
  });

  test('non-production environments refuse the production project', () {
    // When a non-production build is (mis)configured with the production URL
    // — explicitly or by accident — it must NOT connect: demo mode + warning.
    // Run with: --dart-define=SUPABASE_URL=https://rxhtbajuimtfnjbqhfji.supabase.co
    //           --dart-define=SUPABASE_ANON_KEY=<anything>
    if (AppEnvironment.current != AppEnvironment.production &&
        SupabaseConfig.url == SupabaseConfig.productionUrl) {
      expect(SupabaseConfig.isConfigured, isFalse,
          reason: 'development/staging must never connect to production');
      expect(SupabaseConfig.configWarning, isNotNull);
      expect(SupabaseConfig.configWarning, contains('APP_ENV'));
    }
  });
}
