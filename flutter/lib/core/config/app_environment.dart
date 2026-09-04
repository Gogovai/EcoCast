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
/// **There is no silent production default.** When `APP_ENV` is absent (or
/// set to an unknown value) the app runs as [development] with placeholder
/// credentials (demo mode). It will NEVER silently connect to the production
/// Supabase project — production must always be requested explicitly.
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
