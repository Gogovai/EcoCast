/// The runtime environment the app was built for.
///
/// Selected **explicitly** at build time with `--dart-define=APP_ENV=...`:
///
/// ```bash
/// flutter run   --dart-define=APP_ENV=development
/// flutter build --dart-define=APP_ENV=staging   --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...
/// flutter build --dart-define=APP_ENV=production --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...
/// ```
///
/// When `APP_ENV` is absent (or set to an unknown value) [current] is
/// [development]. Development and staging require explicit Supabase defines;
/// only production builds may use the production-project fallback.
enum AppEnvironment {
  development,
  staging,
  production;

  static const String _defined = String.fromEnvironment('APP_ENV');

  /// The active environment. Defaults to [development]; production is never
  /// inferred.
  static const AppEnvironment current = _defined == 'production'
      ? AppEnvironment.production
      : (_defined == 'staging' ? AppEnvironment.staging : AppEnvironment.development);

  /// Short label for logs and configuration warnings.
  String get label => name;
}
