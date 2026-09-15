import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/admin/admin_broadcast_page.dart';
import '../../features/admin/admin_dashboard_page.dart';
import '../../features/admin/admin_financials_page.dart';
import '../../features/admin/admin_hub_page.dart';
import '../../features/admin/admin_moderation_page.dart';
import '../../features/admin/admin_users_page.dart';
import '../../features/auth/forgot_password_page.dart';
import '../../features/auth/oauth_callback_page.dart';
import '../../features/auth/reset_password_page.dart';
import '../../features/creator/creator_analytics_page.dart';
import '../../features/creator/creator_comments_page.dart';
import '../../features/creator/creator_followers_page.dart';
import '../../features/creator/creator_register_page.dart';
import '../../features/creator/creator_studio_page.dart';
import '../../features/creator/creator_verification_page.dart';
import '../../features/creator/episode_upload_page.dart';
import '../../features/creator/podcast_upload_page.dart';
import '../../features/creator/withdrawal_page.dart';
import '../../features/live/live_room_screen.dart';
import '../../features/settings/settings_subpages.dart';
import '../../features/splash/splash_page.dart';
import '../../features/wallet/wallet_page.dart';
import '../../repositories/authentication_repository.dart';
import '../../screens/auth_screen.dart';
import '../../screens/creator_profile_screen.dart';
import '../../screens/discover_screen.dart';
import '../../screens/main_shell.dart';
import '../../screens/notifications_screen.dart';
import '../../screens/playlist_detail_screen.dart';
import '../../screens/player_screen.dart';
import '../../screens/profile_screen.dart';
import '../../screens/podcast_details_screen.dart';
import '../../screens/search_screen.dart';
import '../../screens/settings_screen.dart';
import '../widgets/detail_scaffold.dart';
import 'app_routes.dart';
import 'app_transitions.dart';

/// The single application router (GoRouter).
///
/// The new EcoCast UI (five-tab shell + detail screens) is the primary
/// surface; the legacy feature pages (Creator Studio, Wallet, Uploads,
/// Admin…) remain registered so every capability the old app shipped stays
/// reachable. An auth redirect bounces signed-out users to the sign-in
/// screen and signed-in users into the shell.
final appRouterProvider = Provider<GoRouter>((ref) {
  // Auth snapshot read by the redirect. It is updated from the listener's
  // `next` value (never by re-reading providers inside the redirect), because
  // a redirect re-run can otherwise observe half-committed Riverpod state
  // right after a stream emission, causing a missed redirect. Note both the
  // initial read and the listener hand out AsyncValue<AppUser?> — always
  // compare `.value` against null, not the AsyncValue object itself.
  var isAuthenticated = ref.read(authUserProvider).value != null;
  // Role snapshot for gating creator-only routes (Studio, Analytics,
  // Withdrawals, Uploads). Re-read on every session emission, and stored
  // outside the redirect so listeners get redirected even when the user's
  // role changes without a full sign-out.
  var isCreator = ref.read(authUserProvider).value?.isCreator ?? false;

  // When an unauthenticated user hits a protected route (e.g. a deep link to
  // /live-room/123), store the path so we can redirect them there after login
  // instead of always dumping them on /home.
  String? pendingRedirectPath;

  // Password-recovery sessions (user arrived via a reset-email link) must be
  // forced onto `/reset-password` until a new password is chosen.
  final recoveryRefresh = ValueNotifier<bool>(ref.read(passwordRecoveryProvider));

  // Re-evaluate the auth redirect whenever the session changes, without
  // rebuilding the router (rebuilding would reset navigation state).
  final authRefresh = ValueNotifier<bool>(false);
  ref.listen(authUserProvider, (previous, next) {
    final user = next.value;
    final nowAuthenticated = user != null;
    final nowCreator = user?.isCreator ?? false;
    if (nowAuthenticated != isAuthenticated || nowCreator != isCreator) {
      isAuthenticated = nowAuthenticated;
      isCreator = nowCreator;
      authRefresh.value = !authRefresh.value;
    }
  });
  ref.listen(passwordRecoveryProvider, (previous, next) {
    if (next != recoveryRefresh.value) {
      recoveryRefresh.value = next;
    }
  });

  return GoRouter(
    // Flash screen first — the splash shows the EcoCast brand with the app's
    // exact colors, then hands off to the shell (signed in) or auth flow.
    initialLocation: AppRoutes.splash,
    refreshListenable: Listenable.merge([authRefresh, recoveryRefresh]),
    redirect: (context, state) {
      final location = state.matchedLocation;
      final recoveryPending = recoveryRefresh.value;
      // Splash is reachable for everyone (it decides where to go next); the
      // auth screens are for signed-out users only.
      final isAuthRoute = location == AppRoutes.login ||
          location == AppRoutes.register ||
          location == AppRoutes.forgotPassword ||
          location == AppRoutes.splash ||
          // OAuth callback must not bounce signed-out users to /login while
          // the SDK is still exchanging the provider code for a session.
          location == AppRoutes.callback;

      // Password-recovery session: the user must set a new password before
      // using anything else in the app.
      if (recoveryPending) {
        if (location != AppRoutes.resetPassword) {
          return AppRoutes.resetPassword;
        }
        if (location == AppRoutes.resetPassword) return null;
      }
      // Visiting the reset screen without a recovery session is invalid —
      // bounce to the appropriate landing (stale/expired links).
      if (location == AppRoutes.resetPassword) {
        return isAuthenticated ? AppRoutes.home : AppRoutes.login;
      }
      if (!isAuthenticated && !isAuthRoute) {
        // Preserve the deep link path so we can redirect after login.
        pendingRedirectPath = location;
        return AppRoutes.login;
      }
      if (isAuthenticated && isAuthRoute && location != AppRoutes.splash) {
        // After login, redirect to the preserved deep link path if available.
        final redirect = pendingRedirectPath;
        pendingRedirectPath = null;
        return redirect ?? AppRoutes.home;
      }
      // Creator-only routes: Studio, Analytics, Withdrawals, Uploads, and
      // creator comment/follower management. Listeners are bounced home (the
      // UI already offers “Become a Creator” from Settings).
      const creatorOnly = {
        AppRoutes.dashboard,
        AppRoutes.analytics,
        AppRoutes.withdrawal,
        AppRoutes.podcastUpload,
        AppRoutes.episodeUpload,
        AppRoutes.creatorComments,
        AppRoutes.creatorFollowers,
      };
      if (creatorOnly.contains(location) && !isCreator) {
        return AppRoutes.home;
      }
      return null;
    },
    routes: [
      // ── Flash screen (shows on every launch, then navigates away) ──
      GoRoute(
        path: AppRoutes.splash,
        pageBuilder: (_, state) => AppPageTransitions.fade(
          const SplashPage(),
          state.uri.toString(),
        ),
      ),

      // ── New UI shell (five tabs, managed by MainShell) ────────────
      GoRoute(path: '/', builder: (_, _) => const MainShell()),
      // `/home` is kept as an alias so legacy providers that watch the
      // router's current path (unread-notifications badge) keep working.
      GoRoute(path: AppRoutes.home, builder: (_, _) => const MainShell()),

      // ── Auth flow ────────────────────────────────────────────────
      GoRoute(
        path: AppRoutes.login,
        pageBuilder: (_, state) => AppPageTransitions.fade(
          const AuthScreen(initialMode: AuthMode.signIn),
          state.uri.toString(),
        ),
      ),
      GoRoute(
        path: AppRoutes.register,
        pageBuilder: (_, state) => AppPageTransitions.fade(
          const AuthScreen(initialMode: AuthMode.createAccount),
          state.uri.toString(),
        ),
      ),
      GoRoute(
        path: AppRoutes.forgotPassword,
        pageBuilder: (_, state) => AppPageTransitions.fade(
          const ForgotPasswordPage(),
          state.uri.toString(),
        ),
      ),
      GoRoute(
        path: AppRoutes.resetPassword,
        pageBuilder: (_, state) => AppPageTransitions.fade(
          const ResetPasswordPage(),
          state.uri.toString(),
        ),
      ),
      GoRoute(
        path: AppRoutes.callback,
        pageBuilder: (_, state) => AppPageTransitions.fade(
          const OAuthCallbackPage(),
          state.uri.toString(),
        ),
      ),

      // ── New UI detail stack ──────────────────────────────────────
      // Public creator profile — full-bleed hero with its own glass back
      // button, so it does not use the shared [DetailScaffold] wrapper.
      GoRoute(
        path: AppRoutes.publicProfile,
        pageBuilder: (_, state) => AppPageTransitions.slideRight(
          CreatorProfileScreen(
            username: state.pathParameters['username']!,
          ),
          state.uri.toString(),
        ),
      ),
      // Podcast detail — renders its own edge-to-edge hero with a glass back
      // button, so it does not use the shared [DetailScaffold] app bar.
      GoRoute(
        path: AppRoutes.podcast,
        pageBuilder: (_, state) => AppPageTransitions.slideRight(
          PodcastDetailsScreen(
            podcastId: int.parse(state.pathParameters['id']!),
          ),
          state.uri.toString(),
        ),
      ),
      // Playlist detail — wrapped in the shared detail scaffold.
      GoRoute(
        path: AppRoutes.playlist,
        pageBuilder: (_, state) => AppPageTransitions.slideRight(
          PlaylistDetailScreen(
            playlistId: int.parse(state.pathParameters['id']!),
          ),
          state.uri.toString(),
        ),
      ),
      // Full player — a full-bleed surface (glass header back button, no app
      // bar). The current episode comes from the shared player provider; an
      // optional `extra` (PlayerRouteArgs) starts the pushed episode.
      GoRoute(
        path: AppRoutes.player,
        pageBuilder: (_, state) => AppPageTransitions.slideUp(
          PlayerScreen(
            podcast: (state.extra as PlayerRouteArgs?)?.podcast,
            episode: (state.extra as PlayerRouteArgs?)?.episode,
          ),
          state.uri.toString(),
        ),
      ),
      // Live room — the room object travels in `extra`; deep links to
      // `/live-room/:id` resolve the room by id through the repository
      // (audit §15: the id used to be dropped, silently seeding a mock room).
      GoRoute(
        path: AppRoutes.liveRoom,
        pageBuilder: (_, state) => AppPageTransitions.slideUp(
          LiveRoomScreen(
            room: (state.extra as LiveRoomRouteArgs?)?.room,
            isHost: (state.extra as LiveRoomRouteArgs?)?.isHost ?? false,
          ),
          state.uri.toString(),
        ),
      ),
      GoRoute(
        path: '${AppRoutes.liveRoom}/:id',
        pageBuilder: (_, state) => AppPageTransitions.slideUp(
          LiveRoomScreen(
            roomId: int.tryParse(state.pathParameters['id'] ?? ''),
            isHost: (state.extra as LiveRoomDeepLinkArgs?)?.isHost ?? false,
          ),
          state.uri.toString(),
        ),
      ),
      // Universal search — slides up from the search pills; an optional
      // `extra` (String) pre-fills the query (trend chips / categories).
      // Discover with a pre-applied filter (Home “See All” buttons):
      // `/discover?filter=trending` → Trending Podcasts, `?filter=creators`
      // → Popular Creators. The tab inside the shell stays unfiltered.
      GoRoute(
        path: AppRoutes.discover,
        pageBuilder: (_, state) => AppPageTransitions.slideRight(
          DiscoverScreen(
            initialFilter: state.uri.queryParameters['filter'],
          ),
          state.uri.toString(),
        ),
      ),
      GoRoute(
        path: AppRoutes.search,
        pageBuilder: (_, state) => AppPageTransitions.slideUp(
          SearchScreen(initialQuery: state.extra as String?),
          state.uri.toString(),
        ),
      ),
      GoRoute(
        path: AppRoutes.notifications,
        pageBuilder: (_, state) => AppPageTransitions.slideRight(
          const NotificationsScreen(),
          state.uri.toString(),
        ),
      ),
      GoRoute(
        path: AppRoutes.settings,
        pageBuilder: (_, state) => AppPageTransitions.slideRight(
          const SettingsScreen(),
          state.uri.toString(),
        ),
      ),
      // The signed-in user's own profile, opened from the Home avatar (kept
      // distinct from the `/profile/<username>` public-profile route).
      GoRoute(
        path: AppRoutes.profile,
        pageBuilder: (_, state) => AppPageTransitions.slideRight(
          ProfileScreen(),
          state.uri.toString(),
        ),
      ),

      // ── Legacy feature pages (kept for full parity) ─────────────
      GoRoute(
        path: AppRoutes.wallet,
        pageBuilder: (_, state) => AppPageTransitions.slideRight(
          const DetailScaffold(title: 'Wallet', child: WalletPage()),
          state.uri.toString(),
        ),
      ),
      GoRoute(
        path: AppRoutes.settingsBlocked,
        pageBuilder: (_, state) => AppPageTransitions.slideRight(
          const BlockedUsersPage(),
          state.uri.toString(),
        ),
      ),
      GoRoute(
        path: AppRoutes.settingsSecurity,
        pageBuilder: (_, state) => AppPageTransitions.slideRight(
          const SecurityPage(),
          state.uri.toString(),
        ),
      ),
      GoRoute(
        path: AppRoutes.settingsData,
        pageBuilder: (_, state) => AppPageTransitions.slideRight(
          const DataManagementPage(),
          state.uri.toString(),
        ),
      ),
      GoRoute(
        path: AppRoutes.dashboard,
        pageBuilder: (_, state) => AppPageTransitions.slideRight(
          const DetailScaffold(title: 'Creator Studio', child: CreatorStudioPage()),
          state.uri.toString(),
        ),
      ),
      GoRoute(
        path: AppRoutes.podcastUpload,
        pageBuilder: (_, state) => AppPageTransitions.slideUp(
          const PodcastUploadPage(),
          state.uri.toString(),
        ),
      ),
      GoRoute(
        path: AppRoutes.episodeUpload,
        pageBuilder: (_, state) => AppPageTransitions.slideUp(
          const EpisodeUploadPage(),
          state.uri.toString(),
        ),
      ),
      GoRoute(
        path: AppRoutes.creatorRegister,
        pageBuilder: (_, state) => AppPageTransitions.slideRight(
          const DetailScaffold(
            title: 'Become a Creator',
            child: CreatorRegisterPage(),
          ),
          state.uri.toString(),
        ),
      ),
      GoRoute(
        path: AppRoutes.creatorVerification,
        pageBuilder: (_, state) => AppPageTransitions.slideRight(
          const DetailScaffold(
            title: 'Creator Verification',
            child: CreatorVerificationPage(),
          ),
          state.uri.toString(),
        ),
      ),
      GoRoute(
        path: AppRoutes.analytics,
        pageBuilder: (_, state) => AppPageTransitions.slideRight(
          const DetailScaffold(title: 'Analytics', child: CreatorAnalyticsPage()),
          state.uri.toString(),
        ),
      ),
      GoRoute(
        path: AppRoutes.withdrawal,
        pageBuilder: (_, state) => AppPageTransitions.slideRight(
          const DetailScaffold(title: 'Withdrawals', child: WithdrawalPage()),
          state.uri.toString(),
        ),
      ),
      // Comment moderation + follower management render their own app bars.
      GoRoute(
        path: AppRoutes.creatorComments,
        pageBuilder: (_, state) => AppPageTransitions.slideRight(
          const CreatorCommentsPage(),
          state.uri.toString(),
        ),
      ),
      GoRoute(
        path: AppRoutes.creatorFollowers,
        pageBuilder: (_, state) => AppPageTransitions.slideRight(
          const CreatorFollowersPage(),
          state.uri.toString(),
        ),
      ),
      // Admin Panel — all admin pages render their own glass app bars and
      // gate access through the permission providers inside the pages.
      GoRoute(
        path: AppRoutes.admin,
        pageBuilder: (_, state) => AppPageTransitions.slideRight(
          const AdminHubPage(),
          state.uri.toString(),
        ),
      ),
      GoRoute(
        path: AppRoutes.adminDashboard,
        pageBuilder: (_, state) => AppPageTransitions.slideRight(
          const AdminDashboardPage(),
          state.uri.toString(),
        ),
      ),
      GoRoute(
        path: AppRoutes.adminUsers,
        pageBuilder: (_, state) => AppPageTransitions.slideRight(
          const AdminUsersPage(),
          state.uri.toString(),
        ),
      ),
      GoRoute(
        path: AppRoutes.adminModeration,
        pageBuilder: (_, state) => AppPageTransitions.slideRight(
          const AdminModerationPage(),
          state.uri.toString(),
        ),
      ),
      GoRoute(
        path: AppRoutes.adminFinancials,
        pageBuilder: (_, state) => AppPageTransitions.slideRight(
          const AdminFinancialsPage(),
          state.uri.toString(),
        ),
      ),
      GoRoute(
        path: AppRoutes.adminBroadcast,
        pageBuilder: (_, state) => AppPageTransitions.slideRight(
          const AdminBroadcastPage(),
          state.uri.toString(),
        ),
      ),
    ],
  );
});
