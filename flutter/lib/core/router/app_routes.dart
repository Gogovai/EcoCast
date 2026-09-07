/// Central route inventory for the EcoCast navigation shell.
///
/// Mirrors the React screen set (`src/App.tsx` `Screen` type) and is the
/// single source of truth for route paths used across the app.
abstract final class AppRoutes {
  // Bootstrap / auth
  static const String splash = '/splash';
  static const String login = '/login';
  static const String register = '/register';
  static const String forgotPassword = '/forgot-password';
  static const String resetPassword = '/reset-password';
  /// OAuth redirect target — Supabase bounces Google/Apple sign-ins here
  /// (web: `/#/auth/callback`), where the SDK completes the PKCE exchange.
  static const String callback = '/auth/callback';

  // Main shell tabs
  static const String home = '/home';
  static const String discover = '/discover';
  static const String live = '/live';
  static const String library = '/library';
  static const String profile = '/profile';

  // Detail stack
  /// Public profile of any user (`/profile/<username>`).
  static const String publicProfile = '/profile/:username';
  static const String podcast = '/podcast/:id';
  static const String playlist = '/playlist/:id';
  static const String player = '/player';
  static const String liveRoom = '/live-room';
  /// Universal search overlay (opened from the Home search pill).
  static const String search = '/search';
  static const String notifications = '/notifications';
  static const String wallet = '/wallet';
  static const String settings = '/settings';
  static const String settingsBlocked = '/settings/blocked';
  static const String settingsSecurity = '/settings/security';
  static const String settingsData = '/settings/data';
  static const String dashboard = '/dashboard';

  // Admin Panel (Sprint 13)
  static const String admin = '/admin';
  static const String adminDashboard = '/admin/dashboard';
  static const String adminUsers = '/admin/users';
  static const String adminModeration = '/admin/moderation';
  static const String adminFinancials = '/admin/financials';
  static const String adminBroadcast = '/admin/broadcast';

  // Creator Center
  static const String creatorRegister = '/creator-register';
  static const String creatorVerification = '/creator-verification';
  static const String podcastUpload = '/podcast-upload';
  static const String episodeUpload = '/episode-upload';
  static const String analytics = '/analytics';
  static const String withdrawal = '/withdrawal';
  static const String creatorComments = '/creator-comments';
  static const String creatorFollowers = '/creator-followers';
  static const String recordingStudio = '/recording-studio';
  static const String coverArtCreator = '/cover-art-creator';
  static const String embeddablePlayer = '/embeddable-player';
  static const String listeningStats = '/listening-stats';
}
