import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'pending_live_link_stub.dart'
    if (dart.library.js_interop) 'pending_live_link_web.dart' as pending_live;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/admin/admin_access_gate.dart';
import '../../features/admin/admin_broadcast_page.dart';
import '../../features/admin/admin_provider.dart';
import '../../features/admin/creator_applications/creator_applications_admin_page.dart';
import '../../features/admin/admin_dashboard_page.dart';
import '../../features/admin/admin_financials_page.dart';
import '../../features/admin/admin_hub_page.dart';
import '../../features/admin/admin_moderation_hub.dart';
import '../../features/admin/admin_moderation_page.dart';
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
import '../config/supabase_config.dart';
import '../share/content_key.dart';
import 'app_routes.dart';
import 'app_transitions.dart';

GoRoute _adminRoute(
  String path,
  String title,
  AdminTier minimum,
  Widget Function(AdminTier) builder,
) => GoRoute(
  path: path,
  pageBuilder: (_, state) => instantPage(
    AdminAccessGate(title: title, minimum: minimum, builder: builder),
    state.uri.toString(),
  ),
);

final appRouterProvider = Provider<GoRouter>((ref) {
  final initialAuth = ref.read(authUserProvider);
  var isAuthenticated = initialAuth.value != null ||
      (initialAuth.isLoading && ref.read(authenticationRepositoryProvider).isAuthenticated);
  var isCreator = ref.read(authUserProvider).value?.isCreator ?? false;
  String? pendingRedirectPath;
  var reloadRoom = pending_live.takeReload(ref.read(currentUserProvider)?.id);
  final recoveryRefresh = ValueNotifier<bool>(ref.read(passwordRecoveryProvider));
  final authRefresh = ValueNotifier<bool>(false);
  ref.listen(authUserProvider, (previous, next) {
    // A transient refresh error is not a sign-out. Keep the current route
    // while the auth client still holds the session; an explicit signed-out
    // event continues through the normal redirect below.
    if ((next.hasError || next.isLoading) && next.value == null &&
        ref.read(authenticationRepositoryProvider).isAuthenticated) {
      return;
    }
    final user = next.value;
    final nowAuthenticated = user != null || ref.read(authenticationRepositoryProvider).isAuthenticated;
    final nowCreator = user?.isCreator ?? false;
    if (nowAuthenticated != isAuthenticated || nowCreator != isCreator) {
      isAuthenticated = nowAuthenticated;
      isCreator = nowCreator;
      authRefresh.value = !authRefresh.value;
    }
  });
  // The SDK has already established the session when it emits this event.
  // Public and live-room routes can open while account details are fetched.
  final sessionSubscription = SupabaseConfig.tryResolveClient()?.auth.onAuthStateChange.listen(
    (event) {
      if (event.event != AuthChangeEvent.signedIn || event.session == null ||
          isAuthenticated || ref.read(passwordRecoveryProvider)) return;
      isAuthenticated = true;
      authRefresh.value = !authRefresh.value;
    },
    onError: (Object _) {
      // The repository handles auth transport errors and session recovery.
    },
  );
  ref.onDispose(() => unawaited(sessionSubscription?.cancel()));
  ref.listen(passwordRecoveryProvider, (previous, next) {
    if (next != recoveryRefresh.value) recoveryRefresh.value = next;
  });

  return GoRouter(
    initialLocation: AppRoutes.splash,
    refreshListenable: Listenable.merge([authRefresh, recoveryRefresh]),
    redirect: (context, state) {
      final location = state.matchedLocation;
      final recoveryPending = recoveryRefresh.value;
      final resume = reloadRoom;
      reloadRoom = null;
      if (resume != null && isAuthenticated && !recoveryPending &&
          !state.uri.hasQuery && !state.uri.hasFragment &&
          const {'/', AppRoutes.splash, AppRoutes.home, AppRoutes.discover,
            AppRoutes.live, AppRoutes.liveRoom}.contains(location)) {
        return resume;
      }
      final isAuthRoute = location == AppRoutes.login ||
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
      final entry = location == '/' || location == AppRoutes.home;
      if (!isAuthenticated && !isAuthRoute) {
        // OAuth may return to the origin before session restoration.
        if (entry || state.uri.hasAuthority || state.uri.path.startsWith('//')) {
          return AppRoutes.welcome;
        }
        // Keep the original in-app path and safe query (e.g. episode t=93)
        // across sign-in, never an arbitrary external redirect URL.
        pendingRedirectPath = state.uri.path.startsWith('/live-room/')
            ? state.uri.path
            : state.uri.path +
                (state.uri.hasQuery ? '?${state.uri.query}' : '');
        pending_live.remember(pendingRedirectPath!);
        return AppRoutes.welcome;
      }
      if (isAuthenticated && (isAuthRoute || entry)) {
        final savedRoom = pending_live.take();
        final redirect = pendingRedirectPath ?? savedRoom;
        pendingRedirectPath = null;
        if (redirect != null && redirect != state.uri.toString()) return redirect;
        if (entry || location == AppRoutes.splash) return null;
        return AppRoutes.home;
      }
      final parts = state.uri.pathSegments;
      if (parts.length == 2 && ContentKey.tables.containsKey(parts.first) &&
          parts.last.startsWith('s_')) {
        return _resolveSharedContent(state.uri);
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
      return null;
    },
    routes: [
      GoRoute(path: AppRoutes.splash, pageBuilder: (_, state) => instantPage(const SplashPage(), state.uri.toString())),
      GoRoute(path: AppRoutes.onboarding, pageBuilder: (_, state) => instantPage(const OnboardingPage(), state.uri.toString())),
      GoRoute(path: '/', builder: (_, _) => const MainShell()),
      GoRoute(path: AppRoutes.home, builder: (_, _) => const MainShell()),
      GoRoute(path: AppRoutes.welcome, pageBuilder: (_, state) => instantPage(const WelcomeScreen(), state.uri.toString())),
      GoRoute(path: AppRoutes.login, pageBuilder: (_, state) => instantPage(const LoginScreen(), state.uri.toString())),
      GoRoute(path: AppRoutes.register, pageBuilder: (_, state) => instantPage(const RegisterScreen(), state.uri.toString())),
      GoRoute(path: AppRoutes.forgotPassword, pageBuilder: (_, state) => instantPage(const ForgotPasswordPage(), state.uri.toString())),
      GoRoute(path: AppRoutes.resetPassword, pageBuilder: (_, state) => instantPage(const ResetPasswordPage(), state.uri.toString())),
      GoRoute(path: AppRoutes.emailVerification, pageBuilder: (_, state) => instantPage(EmailVerificationPage(email: state.extra as String? ?? ''), state.uri.toString())),
      GoRoute(path: AppRoutes.profileSetup, pageBuilder: (_, state) => instantPage(const ProfileSetupPage(), state.uri.toString())),
      GoRoute(path: AppRoutes.callback, pageBuilder: (_, state) => instantPage(const OAuthCallbackPage(), state.uri.toString())),
      GoRoute(path: AppRoutes.publicProfile, pageBuilder: (_, state) => instantPage(CreatorProfileScreen(username: ContentKey.profileHandle(state.pathParameters['username']!)), state.uri.toString())),
      GoRoute(
        path: AppRoutes.podcast,
        pageBuilder: (_, state) {
          final id = int.tryParse(state.pathParameters['id'] ?? '');
          return instantPage(
            id == null || id <= 0
                ? const Scaffold(body: Center(child: Text('Invalid podcast link')))
                : PodcastDetailsScreen(podcastId: id),
            state.uri.toString(),
          );
        },
      ),
      GoRoute(path: '/episode/:id', pageBuilder: (_, state) => instantPage(SharedEpisodePage(publicId: int.tryParse(state.pathParameters['id'] ?? '') ?? 0, initialPositionSeconds: int.tryParse(state.uri.queryParameters['t'] ?? '') ?? 0), state.uri.toString())),
      GoRoute(
        path: AppRoutes.playlist,
        pageBuilder: (_, state) {
          final id = int.tryParse(state.pathParameters['id'] ?? '');
          return instantPage(
            id == null || id <= 0
                ? const Scaffold(body: Center(child: Text('Invalid playlist link')))
                : PlaylistDetailScreen(playlistId: id),
            state.uri.toString(),
          );
        },
      ),
      GoRoute(path: AppRoutes.player, pageBuilder: (_, state) => instantPage(PlayerScreen(podcast: (state.extra as PlayerRouteArgs?)?.podcast, episode: (state.extra as PlayerRouteArgs?)?.episode), state.uri.toString())),
      GoRoute(path: AppRoutes.liveRoom, pageBuilder: (_, state) => instantPage(LiveRoomScreen(room: (state.extra as LiveRoomRouteArgs?)?.room, isHost: (state.extra as LiveRoomRouteArgs?)?.isHost ?? false), state.uri.toString())),
      GoRoute(path: '${AppRoutes.liveRoom}/:id', pageBuilder: (_, state) => instantPage(LiveRoomScreen(roomId: int.tryParse(state.pathParameters['id'] ?? '') ?? 0, isHost: (state.extra as LiveRoomDeepLinkArgs?)?.isHost ?? false), state.uri.toString())),
      GoRoute(path: AppRoutes.discover, pageBuilder: (_, state) => instantPage(DiscoverScreen(initialFilter: state.uri.queryParameters['filter']), state.uri.toString())),
      GoRoute(path: AppRoutes.live, pageBuilder: (_, state) => instantPage(const LivePage(), state.uri.toString())),
      GoRoute(path: AppRoutes.search, pageBuilder: (_, state) => instantPage(SearchScreen(initialQuery: state.extra as String?), state.uri.toString())),
      GoRoute(path: AppRoutes.notifications, pageBuilder: (_, state) => instantPage(const NotificationsScreen(), state.uri.toString())),
      GoRoute(path: AppRoutes.settings, pageBuilder: (_, state) => instantPage(const SettingsScreen(), state.uri.toString())),
      GoRoute(path: AppRoutes.community, pageBuilder: (_, state) => instantPage(const DetailScaffold(title: 'Community', child: CommunityPage()), state.uri.toString())),
      GoRoute(path: AppRoutes.communityPost, pageBuilder: (_, state) => instantPage(DetailScaffold(title: 'Community Post', child: CommunityPage(postId: state.pathParameters['id'])), state.uri.toString())),
      GoRoute(path: AppRoutes.fanClub, pageBuilder: (_, state) => instantPage(const DetailScaffold(title: 'Fan Club', child: FanClubPage()), state.uri.toString())),
      GoRoute(path: AppRoutes.ambient, pageBuilder: (_, state) => instantPage(const DetailScaffold(title: 'Ambient Relaxation', child: AmbientPage()), state.uri.toString())),
      GoRoute(path: AppRoutes.audiobooks, pageBuilder: (_, state) => instantPage(const DetailScaffold(title: 'Audiobooks', child: AudiobooksPage()), state.uri.toString())),
      GoRoute(path: '${AppRoutes.audiobooks}/:id', pageBuilder: (_, state) => instantPage(DetailScaffold(title: 'Audiobook', child: AudiobookDetailPage(audiobookId: state.pathParameters['id']!)), state.uri.toString())),
      GoRoute(path: AppRoutes.profile, pageBuilder: (_, state) => instantPage(ProfileScreen(), state.uri.toString())),
      GoRoute(path: AppRoutes.wallet, pageBuilder: (_, state) => instantPage(const DetailScaffold(title: 'Wallet', child: WalletPage()), state.uri.toString())),
      GoRoute(path: AppRoutes.settingsBlocked, pageBuilder: (_, state) => instantPage(const BlockedUsersPage(), state.uri.toString())),
      GoRoute(path: AppRoutes.settingsSecurity, pageBuilder: (_, state) => instantPage(const SecurityPage(), state.uri.toString())),
      GoRoute(path: AppRoutes.settingsData, pageBuilder: (_, state) => instantPage(const DataManagementPage(), state.uri.toString())),
      GoRoute(path: AppRoutes.dashboard, pageBuilder: (_, state) => instantPage(const DetailScaffold(title: 'Creator Studio', child: CreatorStudioPage()), state.uri.toString())),
      GoRoute(path: AppRoutes.podcastUpload, pageBuilder: (_, state) => instantPage(const PodcastUploadPage(), state.uri.toString())),
      GoRoute(path: AppRoutes.episodeUpload, pageBuilder: (_, state) => instantPage(const EpisodeUploadPage(), state.uri.toString())),
      GoRoute(
        path: AppRoutes.liveRecordingEditor,
        pageBuilder: (_, state) {
          final id = int.tryParse(state.pathParameters['id'] ?? '');
          return instantPage(
            id == null || id <= 0
                ? const Scaffold(body: Center(child: Text('Invalid recording link')))
                : LiveRecordingEditorPage(episodeId: id),
            state.uri.toString(),
          );
        },
      ),
      GoRoute(path: AppRoutes.creatorRegister, pageBuilder: (_, state) => instantPage(const DetailScaffold(title: 'Become a Creator', child: CreatorRegisterPage()), state.uri.toString())),
      GoRoute(path: AppRoutes.creatorVerification, pageBuilder: (_, state) => instantPage(const DetailScaffold(title: 'Creator Verification', child: CreatorVerificationPage()), state.uri.toString())),
      GoRoute(path: AppRoutes.analytics, pageBuilder: (_, state) => instantPage(const DetailScaffold(title: 'Analytics', child: CreatorAnalyticsPage()), state.uri.toString())),
      GoRoute(path: AppRoutes.withdrawal, pageBuilder: (_, state) => instantPage(const DetailScaffold(title: 'Withdrawals', child: WithdrawalPage()), state.uri.toString())),
      GoRoute(path: AppRoutes.creatorComments, pageBuilder: (_, state) => instantPage(const CreatorCommentsPage(), state.uri.toString())),
      GoRoute(path: AppRoutes.creatorFollowers, pageBuilder: (_, state) => instantPage(const CreatorFollowersPage(), state.uri.toString())),
      GoRoute(path: AppRoutes.patronProgram, pageBuilder: (_, state) => instantPage(const DetailScaffold(title: 'Patron Program', child: PatronProgramPage()), state.uri.toString())),
      GoRoute(path: AppRoutes.adMarketplace, pageBuilder: (_, state) => instantPage(const DetailScaffold(title: 'Ad Marketplace', child: AdMarketplacePage()), state.uri.toString())),
      _adminRoute(AppRoutes.admin, 'Admin Panel', AdminTier.moderator, (tier) => AdminHubPage(tier: tier)),
      _adminRoute(AppRoutes.adminDashboard, 'Dashboard', AdminTier.admin, (_) => const AdminDashboardPage()),
      _adminRoute(AppRoutes.adminUsers, 'Users', AdminTier.admin, (_) => const AdminUsersPage()),
      _adminRoute(AppRoutes.adminCreatorApplications, 'Creator Applications', AdminTier.moderator, (_) => const CreatorApplicationsAdminPage()),
      _adminRoute(AppRoutes.adminModeration, 'Moderation', AdminTier.moderator, (tier) =>
          tier.allows(AdminTier.admin) ? const AdminModerationHub() : const AdminModerationPage()),
      _adminRoute(AppRoutes.adminFinancials, 'Financials', AdminTier.admin, (_) => const AdminFinancialsPage()),
      _adminRoute(AppRoutes.adminBroadcast, 'Broadcast', AdminTier.superAdmin, (_) => const AdminBroadcastPage()),
    ],
  );
});

// Resolve with the signed-in client's RLS, then reuse normal page access checks.
Future<String> _resolveSharedContent(Uri uri) async {
  final kind = uri.pathSegments.first;
  final uuid = ContentKey.uuidFor(uri.pathSegments.last);
  final client = SupabaseConfig.tryResolveClient();
  final fallback = kind == 'live-room' ? AppRoutes.live : AppRoutes.home;
  if (uuid == null || client == null) return fallback;
  try {
    var query = client.from(ContentKey.tables[kind]!).select('"PublicId"').eq(ContentKey.idColumn(kind), uuid);
    if (kind == 'playlist') query = query.eq('is_public', true);
    if (kind == 'live-room') query = query.eq('Status', 'live');
    if (kind == 'podcast') query = query.eq('IsPublic', true).eq('Status', 'published');
    if (kind == 'episode') query = query.eq('IsPublished', true).eq('Status', 'published');
    final row = await query.maybeSingle();
    final id = ContentKey.remember(kind, row?['PublicId'], uuid);
    if (id == null || id <= 0) return fallback;
    final seconds = int.tryParse(uri.queryParameters['t'] ?? '');
    final suffix = kind == 'episode' && seconds != null && seconds > 0 &&
        seconds < 1000000000 ? '?t=$seconds' : '';
    return '/$kind/$id$suffix';
  } catch (_) {
    return fallback;
  }
}
