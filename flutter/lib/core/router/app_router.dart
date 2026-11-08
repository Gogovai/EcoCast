import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/admin/admin_broadcast_page.dart';
import '../../features/admin/creator_applications/creator_applications_admin_page.dart';
import '../../features/admin/admin_dashboard_page.dart';
import '../../features/admin/admin_financials_page.dart';
import '../../features/admin/admin_hub_page.dart';
import '../../features/admin/admin_moderation_hub.dart';
import '../../features/admin/admin_users_page.dart';
import '../../features/auth/forgot_password_page.dart';
import '../../features/auth/oauth_callback_page.dart';
import '../../features/auth/reset_password_page.dart';
import '../../features/auth/welcome_screen.dart';
import '../../features/auth/login_screen.dart';
import '../../features/auth/register_screen.dart';
import '../../screens/email_verification_page.dart';
import '../../screens/profile_setup_page.dart';
import '../../features/creator/creator_analytics_page.dart';
import '../../features/creator/creator_comments_page.dart';
import '../../features/creator/creator_followers_page.dart';
import '../../features/creator/creator_register_page.dart';
import '../../features/creator/creator_studio_page.dart';
import '../../features/creator/creator_verification_page.dart';
import '../../features/creator/episode_upload_page.dart';
import '../../features/creator/patron_program_page.dart';
import '../../features/ambient/ambient_page.dart';
import '../../features/audiobooks/audiobook_detail_page.dart';
import '../../features/audiobooks/audiobooks_page.dart';
import '../../features/community/community_page.dart';
import '../../features/creator/fan_club_page.dart';
import '../../features/creator/ad_marketplace_page.dart';
import '../../features/creator/live_recording_editor_page.dart';
import '../../features/creator/podcast_upload_page.dart';
import '../../features/creator/withdrawal_page.dart';
import '../../features/live/live_page.dart';
import '../../features/live/live_room_screen.dart';
import '../../features/settings/settings_subpages.dart';
import '../../features/share/shared_episode_page.dart';
import '../../features/onboarding/onboarding_page.dart';
import '../../features/splash/splash_page.dart';
import '../../features/wallet/wallet_page.dart';
import '../../repositories/authentication_repository.dart';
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

final appRouterProvider = Provider<GoRouter>((ref) {
  var isAuthenticated = ref.read(authUserProvider).value != null;
  var isCreator = ref.read(authUserProvider).value?.isCreator ?? false;
  var isStaff = ref.read(authUserProvider).value?.isStaff ?? false;
  String? pendingRedirectPath;
  final recoveryRefresh = ValueNotifier<bool>(
    ref.read(passwordRecoveryProvider),
  );
  final authRefresh = ValueNotifier<bool>(false);
  ref.listen(authUserProvider, (previous, next) {
    final user = next.value;
    final nowAuthenticated = user != null;
    final nowCreator = user?.isCreator ?? false;
    final nowStaff = user?.isStaff ?? false;
    if (nowAuthenticated != isAuthenticated ||
        nowCreator != isCreator ||
        nowStaff != isStaff) {
      isAuthenticated = nowAuthenticated;
      isCreator = nowCreator;
      isStaff = nowStaff;
      authRefresh.value = !authRefresh.value;
    }
  });
  ref.listen(passwordRecoveryProvider, (previous, next) {
    if (next != recoveryRefresh.value) recoveryRefresh.value = next;
  });

  return GoRouter(
    initialLocation: AppRoutes.splash,
    refreshListenable: Listenable.merge([authRefresh, recoveryRefresh]),
    redirect: (context, state) {
      final location = state.matchedLocation;
      final recoveryPending = recoveryRefresh.value;
      final isAuthRoute =
          location == AppRoutes.login ||
          location == AppRoutes.register ||
          location == AppRoutes.welcome ||
          location == AppRoutes.forgotPassword ||
          location == AppRoutes.emailVerification ||
          location == AppRoutes.splash ||
          location == AppRoutes.onboarding ||
          location == AppRoutes.callback;
      if (recoveryPending) {
        if (location != AppRoutes.resetPassword) return AppRoutes.resetPassword;
        return null;
      }
      if (location == AppRoutes.resetPassword) {
        return isAuthenticated ? AppRoutes.home : AppRoutes.welcome;
      }
      if (!isAuthenticated && !isAuthRoute) {
        // Keep the original in-app path and safe query (e.g. episode t=93)
        // across sign-in, never an arbitrary external redirect URL.
        pendingRedirectPath =
            state.uri.path + (state.uri.hasQuery ? '?${state.uri.query}' : '');
        return AppRoutes.welcome;
      }
      if (isAuthenticated && isAuthRoute && location != AppRoutes.splash) {
        final redirect = pendingRedirectPath;
        pendingRedirectPath = null;
        return redirect ?? AppRoutes.home;
      }
      const creatorOnly = {
        AppRoutes.dashboard,
        AppRoutes.analytics,
        AppRoutes.withdrawal,
        AppRoutes.podcastUpload,
        AppRoutes.episodeUpload,
        AppRoutes.liveRecordingEditor,
        AppRoutes.creatorComments,
        AppRoutes.creatorFollowers,
        AppRoutes.patronProgram,
        AppRoutes.adMarketplace,
        AppRoutes.fanClub,
      };
      if (creatorOnly.contains(location) && !isCreator) return AppRoutes.home;
      const adminOnly = {
        AppRoutes.admin,
        AppRoutes.adminDashboard,
        AppRoutes.adminUsers,
        AppRoutes.adminCreatorApplications,
        AppRoutes.adminModeration,
        AppRoutes.adminFinancials,
        AppRoutes.adminBroadcast,
      };
      if (adminOnly.contains(location) && !isStaff) return AppRoutes.home;
      return null;
    },
    routes: [
      GoRoute(
        path: AppRoutes.splash,
        pageBuilder: (_, state) =>
            AppPageTransitions.fade(const SplashPage(), state.uri.toString()),
      ),
      GoRoute(
        path: AppRoutes.onboarding,
        pageBuilder: (_, state) => AppPageTransitions.fade(
          const OnboardingPage(),
          state.uri.toString(),
        ),
      ),
      GoRoute(path: '/', builder: (_, _) => const MainShell()),
      GoRoute(path: AppRoutes.home, builder: (_, _) => const MainShell()),
      GoRoute(
        path: AppRoutes.welcome,
        pageBuilder: (_, state) => AppPageTransitions.fade(
          const WelcomeScreen(),
          state.uri.toString(),
        ),
      ),
      GoRoute(
        path: AppRoutes.login,
        pageBuilder: (_, state) =>
            AppPageTransitions.fade(const LoginScreen(), state.uri.toString()),
      ),
      GoRoute(
        path: AppRoutes.register,
        pageBuilder: (_, state) => AppPageTransitions.fade(
          const RegisterScreen(),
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
        path: AppRoutes.emailVerification,
        pageBuilder: (_, state) => AppPageTransitions.fade(
          EmailVerificationPage(email: state.extra as String? ?? ''),
          state.uri.toString(),
        ),
      ),
      GoRoute(
        path: AppRoutes.profileSetup,
        pageBuilder: (_, state) => AppPageTransitions.fade(
          const ProfileSetupPage(),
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
      GoRoute(
        path: AppRoutes.publicProfile,
        pageBuilder: (_, state) => AppPageTransitions.slideRight(
          CreatorProfileScreen(username: state.pathParameters['username']!),
          state.uri.toString(),
        ),
      ),
      GoRoute(
        path: AppRoutes.podcast,
        pageBuilder: (_, state) => AppPageTransitions.slideRight(
          PodcastDetailsScreen(
            podcastId: int.parse(state.pathParameters['id']!),
          ),
          state.uri.toString(),
        ),
      ),
      GoRoute(
        path: '/episode/:id',
        pageBuilder: (_, state) => AppPageTransitions.slideRight(
          SharedEpisodePage(
            publicId: int.tryParse(state.pathParameters['id'] ?? '') ?? 0,
            initialPositionSeconds:
                int.tryParse(state.uri.queryParameters['t'] ?? '') ?? 0,
          ),
          state.uri.toString(),
        ),
      ),
      GoRoute(
        path: AppRoutes.playlist,
        pageBuilder: (_, state) => AppPageTransitions.slideRight(
          PlaylistDetailScreen(
            playlistId: int.parse(state.pathParameters['id']!),
          ),
          state.uri.toString(),
        ),
      ),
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
      GoRoute(
        path: AppRoutes.discover,
        pageBuilder: (_, state) => AppPageTransitions.slideRight(
          DiscoverScreen(initialFilter: state.uri.queryParameters['filter']),
          state.uri.toString(),
        ),
      ),
      GoRoute(
        path: AppRoutes.live,
        pageBuilder: (_, state) => AppPageTransitions.slideRight(
          const LivePage(),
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
      GoRoute(
        path: AppRoutes.community,
        pageBuilder: (_, state) => AppPageTransitions.slideRight(
          const DetailScaffold(title: 'Community', child: CommunityPage()),
          state.uri.toString(),
        ),
      ),
      GoRoute(
        path: AppRoutes.fanClub,
        pageBuilder: (_, state) => AppPageTransitions.slideRight(
          const DetailScaffold(title: 'Fan Club', child: FanClubPage()),
          state.uri.toString(),
        ),
      ),
      GoRoute(
        path: AppRoutes.ambient,
        pageBuilder: (_, state) => AppPageTransitions.slideRight(
          const DetailScaffold(
            title: 'Ambient Relaxation',
            child: AmbientPage(),
          ),
          state.uri.toString(),
        ),
      ),
      GoRoute(
        path: AppRoutes.audiobooks,
        pageBuilder: (_, state) => AppPageTransitions.slideRight(
          const DetailScaffold(title: 'Audiobooks', child: AudiobooksPage()),
          state.uri.toString(),
        ),
      ),
      GoRoute(
        path: '${AppRoutes.audiobooks}/:id',
        pageBuilder: (_, state) => AppPageTransitions.slideRight(
          DetailScaffold(
            title: 'Audiobook',
            child: AudiobookDetailPage(
              audiobookId: state.pathParameters['id']!,
            ),
          ),
          state.uri.toString(),
        ),
      ),
      GoRoute(
        path: AppRoutes.profile,
        pageBuilder: (_, state) => AppPageTransitions.slideRight(
          ProfileScreen(),
          state.uri.toString(),
        ),
      ),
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
          const DetailScaffold(
            title: 'Creator Studio',
            child: CreatorStudioPage(),
          ),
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
        path: AppRoutes.liveRecordingEditor,
        pageBuilder: (_, state) => AppPageTransitions.slideUp(
          LiveRecordingEditorPage(
            episodeId: int.parse(state.pathParameters['id']!),
          ),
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
          const DetailScaffold(
            title: 'Analytics',
            child: CreatorAnalyticsPage(),
          ),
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
      GoRoute(
        path: AppRoutes.patronProgram,
        pageBuilder: (_, state) => AppPageTransitions.slideRight(
          const DetailScaffold(
            title: 'Patron Program',
            child: PatronProgramPage(),
          ),
          state.uri.toString(),
        ),
      ),
      GoRoute(
        path: AppRoutes.adMarketplace,
        pageBuilder: (_, state) => AppPageTransitions.slideRight(
          const DetailScaffold(
            title: 'Ad Marketplace',
            child: AdMarketplacePage(),
          ),
          state.uri.toString(),
        ),
      ),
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
        path: AppRoutes.adminCreatorApplications,
        pageBuilder: (_, state) => AppPageTransitions.slideRight(
          const CreatorApplicationsAdminPage(),
          state.uri.toString(),
        ),
      ),
      GoRoute(
        path: AppRoutes.adminModeration,
        pageBuilder: (_, state) => AppPageTransitions.slideRight(
          const AdminModerationHub(),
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
