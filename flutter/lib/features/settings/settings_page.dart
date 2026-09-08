import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';


import '../../core/constants/app_constants.dart';
import '../../core/icons/icon_sizes.dart';
import '../../core/router/app_routes.dart';
import '../../core/services/app_lock_repository.dart';
import '../../core/services/app_user.dart' show UserRole;
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_shadows.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/avatar.dart';
import '../../core/widgets/sheet_chrome.dart';
import '../../core/widgets/surface_card.dart';

import '_appearance_selector.dart';
import '../../repositories/authentication_repository.dart';
import '../../repositories/creator_repository.dart';
import '../../repositories/settings_repository.dart';
import '../home/home_data.dart';
import '../profile/profile_data.dart';
import '../wallet/wallet_data.dart';
import '../wallet/wallet_provider.dart';
import '../wallet/wallet_sheets.dart';
import 'settings_provider.dart';

final _profileCreatorProvider = FutureProvider.autoDispose<Creator>((ref) {
  return ref.read(creatorRepositoryProvider).getProfile();
});

/// Settings — every toggle persists to Supabase via [settingsProvider]
/// (optimistic + debounced) or to local storage for device-level choices
/// (theme). Loading / error / retry states are handled; sensitive account
/// actions re-authenticate first.
class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  static const List<String> _languages = [
    'English', 'Español', 'Français', 'Deutsch', 'Português', '日本語', '中文',
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final notifier = ref.read(settingsProvider.notifier);
      if (ref.read(settingsProvider).isLoading) {
        notifier.load();
      }
      // Resolve the persisted pricing region (saved → device → US) so the
      // region row shows the right value without loading the whole wallet.
      ref.read(walletProvider.notifier).syncRegion();
    });
  }

  // ── Small helpers ────────────────────────────────────────────────────

  static void _toast(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }

  Future<void> _resendVerification() async {
    try {
      await ref.read(authenticationRepositoryProvider).resendEmailVerification();
      if (!mounted) return;
      _toast(context, 'Verification email sent.');
    } catch (_) {
      if (!mounted) return;
      _toast(context, 'Could not send the verification email.');
    }
  }

  Future<void> _openUrl(String url) async {
    final uri = Uri.parse(url);
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && mounted) {
      _toast(context, 'Could not open the link');
    }
  }

  void _openCreatorRegister() => context.push(AppRoutes.creatorRegister);
  void _openCreatorVerification() => context.push(AppRoutes.creatorVerification);
  void _openDashboard() => context.push(AppRoutes.dashboard);
  void _openAnalytics() => context.push(AppRoutes.analytics);
  void _openWallet() => context.push(AppRoutes.wallet);
  void _openWithdrawal() => context.push(AppRoutes.withdrawal);
  void _openProfile() => context.go(AppRoutes.profile);

  // ── Option sheet ─────────────────────────────────────────────────────

  void _showOptions(
    String title,
    List<String> options,
    String selected,
    ValueChanged<String> onSelect,
  ) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.4),
      builder: (sheetContext) => OptionSheet(
        title: title,
        options: options,
        selected: selected,
        onSelect: (label) {
          onSelect(label);
          Navigator.of(sheetContext).pop();
        },
      ),
    );
  }

  // ── Pricing region ──────────────────────────────────────────────────

  /// Display name of the region code (falls back to the US tier).
  String _regionName(String code) {
    for (final r in coinRegions) {
      if (r.code == code) return r.name;
    }
    return coinRegions.first.name;
  }

  /// Opens the shared region picker; the choice persists device-wide and
  /// re-prices coin purchases.
  Future<void> _pickRegion() async {
    final selected = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => RegionPickerSheet(
        currentCode: ref.read(walletProvider).countryCode,
      ),
    );
    if (selected == null || !mounted) return;
    await ref.read(walletProvider.notifier).setCountry(selected);
    if (mounted) _toast(context, 'Pricing region updated to ${_regionName(selected)}');
  }

  // ── Sign out ─────────────────────────────────────────────────────────

  Future<void> _confirmSignOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Theme.of(context).brightness == Brightness.dark
            ? AppColors.darkBackground
            : AppColors.lightSurface,
        title: const Text('Sign Out'),
        content: const Text('Are you sure you want to sign out?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(
              'Cancel',
              style: TextStyle(color: Theme.of(context).brightness == Brightness.dark
                  ? AppColors.darkTextSecondary
                  : AppColors.lightTextSecondary),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Sign Out', style: TextStyle(color: AppColors.coral)),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    await ref.read(authenticationRepositoryProvider).signOut();
    if (mounted) context.go(AppRoutes.login);
  }

  // ── Delete account (re-auth required) ────────────────────────────────

  Future<void> _confirmDeleteAccount() async {
    final passwordController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Theme.of(context).brightness == Brightness.dark
            ? AppColors.darkBackground
            : AppColors.lightSurface,
        title: const Text('Delete Account'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'This permanently deletes your account and all of your data. '
              'Enter your password to confirm — this cannot be undone.',
            ),
            const SizedBox(height: AppSpacing.m),
            TextField(
              controller: passwordController,
              obscureText: true,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Password',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(
              'Cancel',
              style: TextStyle(
                color: Theme.of(context).brightness == Brightness.dark
                    ? AppColors.darkTextSecondary
                    : AppColors.lightTextSecondary,
              ),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete', style: TextStyle(color: AppColors.coral)),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    // Re-authentication before the destructive call.
    final ok = await ref
        .read(settingsProvider.notifier)
        .reauthenticate(passwordController.text);
    if (!ok) {
      if (!mounted) return;
      _toast(context, 'Incorrect password — account was not deleted.');
      return;
    }
    try {
      await ref.read(authenticationRepositoryProvider).deleteAccount();
      if (!mounted) return;
      context.go(AppRoutes.login);
    } catch (e) {
      if (!mounted) return;
      _toast(context, 'Account could not be deleted. Please try again.');
    }
  }

  // ── Build ────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final text = AppColors.textPrimary;
    final muted =
        AppColors.textSecondary;

    final state = ref.watch(settingsProvider);
    final s = state.settings;
    final notifier = ref.read(settingsProvider.notifier);

    Widget body;
    if (state.isLoading) {
      body = const Center(
        child: CircularProgressIndicator(
          color: AppColors.accent,
          strokeWidth: 2.5,
        ),
      );
    } else if (state.error != null) {
      body = _buildErrorView(isDark, text, muted);
    } else {
      body = _buildSections(s, notifier, isDark, text, muted);
    }

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: AppConstants.phoneShellMaxWidth,
        ),
        child: RefreshIndicator(
          color: AppColors.accent,
          onRefresh: () => ref.read(settingsProvider.notifier).load(),
          child: body,
        ),
      ),
    );
  }

  Widget _buildErrorView(bool isDark, Color textPrimary, Color textSecondary) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        const SizedBox(height: 120),
        Icon(Icons.cloud_off_rounded, size: 44, color: textSecondary),
        const SizedBox(height: AppSpacing.m),
        Center(
          child: Text(
            'Unable to load your settings',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.body,
              fontWeight: FontWeight.w700,
              color: textPrimary,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Center(
          child: Text(
            'Check your connection and try again.',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.caption,
              color: textSecondary,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.l),
        Center(
          child: FilledButton.icon(
            onPressed: () => ref.read(settingsProvider.notifier).load(),
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Retry'),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.accent,
              foregroundColor: Colors.white,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSections(
    AppSettings s,
    SettingsNotifier notifier,
    bool isDark,
    Color text,
    Color muted,
  ) {
    final user = ref.watch(currentUserProvider);

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.s,
        AppSpacing.xl,
        AppSpacing.xxxl,
      ),
      children: [
        _buildProfileCard(isDark, text, muted),
        const SizedBox(height: AppSpacing.xxl),

        // ── Account ────────────────────────────────────────────
        _section('Account', [
          _row(
            icon: Icons.person_outline_rounded,
            color: AppColors.accent,
            label: 'Profile',
            onTap: _openProfile,
          ),
          _row(
            icon: Icons.alternate_email_rounded,
            color: AppColors.indigo,
            label: 'Username',
            value: user?.username?.isNotEmpty == true
                ? '@${user!.username}'
                : null,
            onTap: () => _promptUsername(notifier),
          ),
          _row(
            icon: Icons.mail_outline_rounded,
            color: AppColors.indigo,
            label: 'Email',
            value: user?.email ?? '—',
            onTap: () => _promptEmail(notifier),
          ),
          _row(
            icon: Icons.phone_iphone_rounded,
            color: AppColors.amber,
            label: 'Phone',
            value: user?.phone?.isNotEmpty == true ? user!.phone : 'Add',
            onTap: () => _promptPhone(notifier),
          ),
          _row(
            icon: Icons.verified_user_outlined,
            color: AppColors.violet,
            label: 'Verify Email',
            onTap: _resendVerification,
          ),
          _row(
            icon: Icons.language_rounded,
            color: AppColors.amber,
            label: 'Language',
            value: s.language,
            onTap: () => _showOptions(
              'Language',
              _languages,
              s.language,
              (label) => notifier.applyPatch({'language': label}),
            ),
          ),
          _row(
            icon: Icons.public_rounded,
            color: AppColors.sky,
            label: 'Pricing Region',
            value: _regionName(ref.watch(walletProvider).countryCode),
            onTap: _pickRegion,
          ),
        ]),

        // ── Privacy ────────────────────────────────────────────
        _section('Privacy', [
          _row(
            icon: Icons.lock_outline_rounded,
            color: AppColors.indigo,
            label: 'Private Account',
            trailing: _switch(s.privateAccount, (v) => notifier
                .applyPatch({'private_account': v})),
          ),
          _row(
            icon: Icons.visibility_outlined,
            color: AppColors.sky,
            label: 'Show Listening Activity',
            trailing:
                _switch(s.showActivity, (v) => notifier.applyPatch({'show_activity': v})),
          ),
          _row(
            icon: Icons.people_outline_rounded,
            color: AppColors.accent,
            label: 'Show Followers',
            trailing:
                _switch(s.showFollowers, (v) => notifier.applyPatch({'show_followers': v})),
          ),
          _row(
            icon: Icons.follow_the_signs_outlined,
            color: AppColors.evergreen,
            label: 'Show Following',
            trailing:
                _switch(s.showFollowing, (v) => notifier.applyPatch({'show_following': v})),
          ),
          _row(
            icon: Icons.forum_outlined,
            color: AppColors.rose,
            label: 'Allow Messages',
            trailing: _switch(
                s.allowMessages, (v) => notifier.applyPatch({'allow_messages': v})),
          ),
          _row(
            icon: Icons.playlist_play_rounded,
            color: AppColors.indigo,
            label: 'Hide My Playlists',
            trailing:
                _switch(s.hidePlaylists, (v) => notifier.applyPatch({'hide_playlists': v})),
          ),
          _row(
            icon: Icons.payments_outlined,
            color: AppColors.gold,
            label: 'Hide My Earnings',
            trailing:
                _switch(s.hideEarnings, (v) => notifier.applyPatch({'hide_earnings': v})),
          ),
          _row(
            icon: Icons.block_rounded,
            color: AppColors.coral,
            label: 'Blocked Users',
            onTap: () => context.push(AppRoutes.settingsBlocked),
          ),
        ]),

        // ── Notifications ──────────────────────────────────────
        _section('Notifications', [
          _row(
            icon: Icons.notifications_outlined,
            color: AppColors.accent,
            label: 'Push Notifications',
            trailing: _switch(
                s.pushEnabled, (v) => notifier.applyPatch({'push_enabled': v})),
          ),
          _row(
            icon: Icons.mark_email_read_outlined,
            color: AppColors.indigo,
            label: 'Email Notifications',
            trailing: _switch(s.emailNotifications,
                (v) => notifier.applyPatch({'email_notifications': v})),
          ),
          _row(
            icon: Icons.campaign_outlined,
            color: AppColors.amber,
            label: 'Marketing Emails',
            trailing: _switch(s.marketingEmails,
                (v) => notifier.applyPatch({'marketing_emails': v})),
          ),
          _row(
            icon: Icons.mic_none_rounded,
            color: AppColors.evergreen,
            label: 'New Episodes',
            trailing: _switch(s.newEpisodeAlerts,
                (v) => notifier.applyPatch({'new_episode_alerts': v})),
          ),
          _row(
            icon: Icons.person_add_alt_rounded,
            color: AppColors.accent,
            label: 'New Followers',
            trailing: _switch(s.newFollowerAlerts,
                (v) => notifier.applyPatch({'new_follower_alerts': v})),
          ),
          _row(
            icon: Icons.chat_bubble_outline_rounded,
            color: AppColors.sky,
            label: 'Comments',
            trailing: _switch(
                s.commentAlerts, (v) => notifier.applyPatch({'comment_alerts': v})),
          ),
          _row(
            icon: Icons.reply_outlined,
            color: AppColors.rose,
            label: 'Replies',
            trailing: _switch(
                s.replyAlerts, (v) => notifier.applyPatch({'reply_alerts': v})),
          ),
          _row(
            icon: Icons.alternate_email_rounded,
            color: AppColors.violet,
            label: 'Mentions',
            trailing: _switch(
                s.mentionAlerts, (v) => notifier.applyPatch({'mention_alerts': v})),
          ),
          _row(
            icon: Icons.radio_button_checked_rounded,
            color: AppColors.coral,
            label: 'Live Alerts',
            trailing:
                _switch(s.liveAlerts, (v) => notifier.applyPatch({'live_alerts': v})),
          ),
          _row(
            icon: Icons.upload_file_outlined,
            color: AppColors.indigo,
            label: 'Creator Uploads',
            trailing: _switch(s.creatorUploadAlerts,
                (v) => notifier.applyPatch({'creator_upload_alerts': v})),
          ),
          _row(
            icon: Icons.swap_vert_circle_outlined,
            color: AppColors.amber,
            label: 'Transactions',
            trailing: _switch(s.transactionAlerts,
                (v) => notifier.applyPatch({'transaction_alerts': v})),
          ),
          _row(
            icon: Icons.payments_outlined,
            color: AppColors.gold,
            label: 'Withdrawals',
            trailing: _switch(s.withdrawalAlerts,
                (v) => notifier.applyPatch({'withdrawal_alerts': v})),
          ),
          _row(
            icon: Icons.verified_outlined,
            color: AppColors.violet,
            label: 'Verification Updates',
            trailing: _switch(s.verificationAlerts,
                (v) => notifier.applyPatch({'verification_alerts': v})),
          ),
          _row(
            icon: Icons.card_giftcard_rounded,
            color: AppColors.gold,
            label: 'Gifts & Tips',
            trailing: _switch(
                s.giftAlerts, (v) => notifier.applyPatch({'gift_alerts': v})),
          ),
          _row(
            icon: Icons.calendar_month_outlined,
            color: AppColors.accent,
            label: 'Weekly Digest',
            trailing: _switch(s.weeklyDigest,
                (v) => notifier.applyPatch({'weekly_digest': v})),
          ),
          _row(
            icon: Icons.campaign_rounded,
            color: AppColors.sky,
            label: 'System Announcements',
            trailing: _switch(s.systemAnnouncements,
                (v) => notifier.applyPatch({'system_announcements': v})),
          ),
        ]),

        // ── Playback ───────────────────────────────────────────
        _section('Playback', [
          _row(
            icon: Icons.skip_next_rounded,
            color: AppColors.indigo,
            label: 'Autoplay Next Episode',
            trailing:
                _switch(s.autoplay, (v) => notifier.applyPatch({'autoplay': v})),
          ),
          _row(
            icon: Icons.swap_horiz_rounded,
            color: AppColors.rose,
            label: 'Crossfade',
            trailing:
                _switch(s.crossfade, (v) => notifier.applyPatch({'crossfade': v})),
          ),
          _row(
            icon: Icons.play_disabled_outlined,
            color: AppColors.violet,
            label: 'Gapless Playback',
            trailing: _switch(s.gaplessPlayback,
                (v) => notifier.applyPatch({'gapless_playback': v})),
          ),
          _row(
            icon: Icons.history_rounded,
            color: AppColors.amber,
            label: 'Remember Last Position',
            trailing: _switch(s.rememberPosition,
                (v) => notifier.applyPatch({'remember_position': v})),
          ),
          _row(
            icon: Icons.graphic_eq_rounded,
            color: AppColors.accent,
            label: 'Normalize Volume',
            trailing: _switch(s.normalizeVolume,
                (v) => notifier.applyPatch({'normalize_volume': v})),
          ),
          _row(
            icon: Icons.content_cut_rounded,
            color: AppColors.sky,
            label: 'Silence Trimming',
            trailing: _switch(s.silenceTrimming,
                (v) => notifier.applyPatch({'silence_trimming': v})),
          ),
          _row(
            icon: Icons.stream_rounded,
            color: AppColors.indigo,
            label: 'Streaming Quality',
            value: s.streamingQuality,
            onTap: () => _showOptions(
              'Streaming Quality',
              const ['Auto', 'Low', 'Standard', 'High'],
              s.streamingQuality,
              (label) => notifier.applyPatch({'streaming_quality': label}),
            ),
          ),
          _row(
            icon: Icons.wifi_rounded,
            color: AppColors.accent,
            label: 'Wi-Fi Only Streaming',
            trailing: _switch(s.wifiOnlyStreaming,
                (v) => notifier.applyPatch({'wifi_only_streaming': v})),
          ),
          _row(
            icon: Icons.speed_rounded,
            color: AppColors.violet,
            label: 'Playback Speed',
            value: s.playbackSpeed,
            onTap: () => _showOptions(
              'Playback Speed',
              const ['0.5×', '0.75×', '1.0×', '1.25×', '1.5×', '2.0×'],
              s.playbackSpeed,
              (label) => notifier.applyPatch({'playback_speed': label}),
            ),
          ),
          _row(
            icon: Icons.fast_forward_rounded,
            color: AppColors.amber,
            label: 'Skip Forward Duration',
            value: s.skipForward,
            onTap: () => _showOptions(
              'Skip Forward',
              const ['10s', '15s', '30s', '60s'],
              s.skipForward,
              (label) => notifier.applyPatch({'skip_forward': label}),
            ),
          ),
        ]),

        // ── Downloads ──────────────────────────────────────────
        _section('Downloads', [
          _row(
            icon: Icons.wifi_rounded,
            color: AppColors.sky,
            label: 'Download on Wi-Fi Only',
            trailing:
                _switch(s.wifiOnly, (v) => notifier.applyPatch({'wifi_only': v})),
          ),
          _row(
            icon: Icons.autorenew_rounded,
            color: AppColors.emerald,
            label: 'Auto-download New Episodes',
            trailing: _switch(s.autoDownload,
                (v) => notifier.applyPatch({'auto_download': v})),
          ),
          _row(
            icon: Icons.delete_sweep_outlined,
            color: AppColors.coral,
            label: 'Delete Finished Downloads',
            trailing: _switch(s.deleteFinishedDownloads,
                (v) => notifier.applyPatch({'delete_finished_downloads': v})),
          ),
          _row(
            icon: Icons.hd_rounded,
            color: AppColors.evergreen,
            label: 'Download Quality',
            value: s.downloadQuality,
            onTap: () => _showOptions(
              'Download Quality',
              const ['Low', 'Standard', 'High'],
              s.downloadQuality,
              (label) => notifier.applyPatch({'download_quality': label}),
            ),
          ),
          _row(
            icon: Icons.sd_storage_outlined,
            color: AppColors.indigo,
            label: 'Storage & Clear',
            onTap: () => context.push(AppRoutes.settingsData),
          ),
        ]),

        // ── Appearance ─────────────────────────────────────────
        _section('Appearance', [
          const AppearanceSelector(),
          _row(
            icon: Icons.palette_outlined,
            color: AppColors.rose,
            label: 'Accent Color',
            value: s.accentColor,
            onTap: () => _showOptions(
              'Accent Color',
              const ['eco', 'coral', 'violet', 'sky', 'gold'],
              s.accentColor,
              (label) => notifier.applyPatch({'accent_color': label}),
            ),
          ),
          _row(
            icon: Icons.auto_awesome_outlined,
            color: AppColors.violet,
            label: 'Dynamic Colors',
            trailing: _switch(s.dynamicColors,
                (v) => notifier.applyPatch({'dynamic_colors': v})),
          ),
          _row(
            icon: Icons.format_size_rounded,
            color: AppColors.indigo,
            label: 'Font Scale',
            value: s.fontScale,
            onTap: () => _showOptions(
              'Font Scale',
              const ['90%', '100%', '110%', '125%', '150%'],
              s.fontScale,
              (label) => notifier.applyPatch({'font_scale': label}),
            ),
          ),
          _row(
            icon: Icons.motion_photos_off_outlined,
            color: AppColors.sky,
            label: 'Reduce Motion',
            trailing: _switch(s.reduceMotion,
                (v) => notifier.applyPatch({'reduce_motion': v})),
          ),
          _row(
            icon: Icons.contrast_rounded,
            color: AppColors.amber,
            label: 'High Contrast',
            trailing: _switch(s.highContrast,
                (v) => notifier.applyPatch({'high_contrast': v})),
          ),
          _row(
            icon: Icons.space_dashboard_outlined,
            color: AppColors.accent,
            label: 'Compact Mode',
            trailing: _switch(s.compactMode,
                (v) => notifier.applyPatch({'compact_mode': v})),
          ),
        ]),

        // ── Creator Center (role-gated) ────────────────────────
        // Listener accounts see ONLY "Become a Creator"; the full creator
        // menu appears only once the backend confirms the account is a
        // creator (`users.role` via currentUserProvider) — never a local flag.
        if (user?.isCreator == true || user?.isStaff == true)
          _section('Creator Center', [
            _row(
              icon: Icons.dashboard_outlined,
              color: AppColors.indigo,
              label: 'Creator Dashboard',
              onTap: _openDashboard,
            ),
            _row(
              icon: Icons.verified_rounded,
              color: AppColors.violet,
              label: 'Creator Verification',
              onTap: _openCreatorVerification,
            ),
            _row(
              icon: Icons.insights_rounded,
              color: AppColors.evergreen,
              label: 'Analytics',
              onTap: _openAnalytics,
            ),
            _row(
              icon: Icons.account_balance_wallet_outlined,
              color: AppColors.gold,
              label: 'Wallet',
              onTap: _openWallet,
            ),
            _row(
              icon: Icons.payments_outlined,
              color: AppColors.coral,
              label: 'Withdrawals',
              onTap: _openWithdrawal,
            ),
          ])
        else
          _section('Creator Center', [
            _row(
              icon: Icons.mic_rounded,
              color: AppColors.accent,
              label: 'Become a Creator',
              badge: 'Activate',
              onTap: _openCreatorRegister,
            ),
          ]),

        // ── Admin Panel (Sprint 13, role-gated) ────────────────
        if (ref.watch(currentUserProvider)?.role == UserRole.admin ||
            ref.watch(currentUserProvider)?.role == UserRole.moderator)
          _section('Administration', [
            _row(
              icon: Icons.admin_panel_settings_rounded,
              color: AppColors.coral,
              label: 'Admin Panel',
              onTap: () => context.push(AppRoutes.admin),
            ),
          ]),

        // ── Security ───────────────────────────────────────────
        _section('Security', [
          _row(
            icon: Icons.password_rounded,
            color: AppColors.indigo,
            label: 'Change Password',
            onTap: () => context.push(AppRoutes.settingsSecurity),
          ),
          _row(
            icon: Icons.lock_outline_rounded,
            color: AppColors.amber,
            label: 'App Lock',
            value: s.appLockEnabled ? 'On' : null,
            trailing: _switch(s.appLockEnabled, (v) => _toggleAppLock(v)),
          ),
          _row(
            icon: Icons.fingerprint_rounded,
            color: AppColors.accent,
            label: 'Biometric Unlock',
            trailing: _switch(s.biometricEnabled,
                (v) => notifier.applyPatch({'biometric_enabled': v})),
          ),
          _row(
            icon: Icons.devices_rounded,
            color: AppColors.violet,
            label: 'Active Sessions',
            onTap: () => context.push(AppRoutes.settingsSecurity),
          ),
          _row(
            icon: Icons.logout_rounded,
            color: AppColors.coral,
            label: 'Log Out All Devices',
            onTap: () => context.push(AppRoutes.settingsSecurity),
          ),
        ]),

        // ── Connected Accounts ─────────────────────────────────
        _section('Connected Accounts', [
          _row(
            icon: Icons.g_mobiledata_rounded,
            color: AppColors.coral,
            label: 'Google',
            value: ref
                    .read(authenticationRepositoryProvider)
                    .connectedProviders
                    .contains('google')
                ? 'Connected'
                : null,
          ),
          _row(
            icon: Icons.apple_rounded,
            color: AppColors.darkTextPrimary,
            label: 'Apple',
            value: ref
                    .read(authenticationRepositoryProvider)
                    .connectedProviders
                    .contains('apple')
                ? 'Connected'
                : null,
          ),
        ]),

        // ── Data Management ────────────────────────────────────
        _section('Data', [
          _row(
            icon: Icons.download_outlined,
            color: AppColors.indigo,
            label: 'Export My Data',
            onTap: () => context.push(AppRoutes.settingsData),
          ),
          _row(
            icon: Icons.delete_sweep_outlined,
            color: AppColors.coral,
            label: 'Clear Search History',
            onTap: () => notifier.clearData('search_history').then((_) {
              if (mounted) _toast(context, 'Search history cleared');
            }),
          ),
          _row(
            icon: Icons.history_rounded,
            color: AppColors.amber,
            label: 'Clear Playback History',
            onTap: () => notifier.clearData('playback_history').then((_) {
              if (mounted) _toast(context, 'Playback history cleared');
            }),
          ),
          _row(
            icon: Icons.notifications_off_outlined,
            color: AppColors.sky,
            label: 'Clear Notifications',
            onTap: () => notifier.clearData('notifications').then((_) {
              if (mounted) _toast(context, 'Notifications cleared');
            }),
          ),
          _row(
            icon: Icons.cleaning_services_outlined,
            color: AppColors.accent,
            label: 'Reset to Defaults',
            onTap: () => _confirmReset(notifier),
          ),
        ]),

        // ── Accessibility ──────────────────────────────────────
        _section('Accessibility', [
          _row(
            icon: Icons.text_fields_rounded,
            color: AppColors.indigo,
            label: 'Large Text',
            trailing: _switch(
                s.largeText, (v) => notifier.applyPatch({'large_text': v})),
          ),
          _row(
            icon: Icons.record_voice_over_outlined,
            color: AppColors.accent,
            label: 'Screen Reader Labels',
            trailing: _switch(s.screenReaderLabels,
                (v) => notifier.applyPatch({'screen_reader_labels': v})),
          ),
          _row(
            icon: Icons.visibility_outlined,
            color: AppColors.amber,
            label: 'High Contrast',
            trailing: _switch(
                s.highContrast, (v) => notifier.applyPatch({'high_contrast': v})),
          ),
          _row(
            icon: Icons.palette_outlined,
            color: AppColors.violet,
            label: 'Color Blind Mode',
            trailing: _switch(s.colorBlindMode,
                (v) => notifier.applyPatch({'color_blind_mode': v})),
          ),
          _row(
            icon: Icons.zoom_out_map_rounded,
            color: AppColors.rose,
            label: 'Button Scaling',
            value: s.buttonScaling,
            onTap: () => _showOptions(
              'Button Scaling',
              const ['90%', '100%', '110%', '125%'],
              s.buttonScaling,
              (label) => notifier.applyPatch({'button_scaling': label}),
            ),
          ),
        ]),

        // ── About ──────────────────────────────────────────────
        _section('About', [
          _row(
            icon: Icons.info_outline_rounded,
            color: AppColors.accent,
            label: 'Version',
            value: '1.0.0',
            onTap: () => _toast(context, 'EchoCast 1.0.0'),
          ),
          _row(
            icon: Icons.description_outlined,
            color: AppColors.indigo,
            label: 'Terms of Service',
            onTap: () => _openUrl('https://ecocast.app/terms'),
          ),
          _row(
            icon: Icons.privacy_tip_outlined,
            color: AppColors.sky,
            label: 'Privacy Policy',
            onTap: () => _openUrl('https://ecocast.app/privacy'),
          ),
          _row(
            icon: Icons.people_outline_rounded,
            color: AppColors.violet,
            label: 'Community Guidelines',
            onTap: () => _openUrl('https://ecocast.app/guidelines'),
          ),
          _row(
            icon: Icons.star_outline_rounded,
            color: AppColors.amber,
            label: 'Rate EchoCast',
            onTap: () => _openUrl(
              'https://play.google.com/store/apps/details?id=com.ecocast.ecocast',
            ),
          ),
          _row(
            icon: Icons.ios_share_rounded,
            color: AppColors.accent,
            label: 'Share EchoCast',
            onTap: () => _toast(context, 'Share link copied'),
          ),
        ]),

        const SizedBox(height: AppSpacing.xxl),
        _buildDeleteAccountButton(),
        const SizedBox(height: AppSpacing.l),
        _buildSignOutButton(),
      ],
    );
  }

  // ── Account prompts (re-auth where required) ─────────────────────────

  Future<void> _promptUsername(SettingsNotifier notifier) async {
    final controller = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Theme.of(context).brightness == Brightness.dark
            ? AppColors.darkBackground
            : AppColors.lightSurface,
        title: const Text('Change Username'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Username',
            hintText: '3–24 characters',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (confirmed != true || !mounted) return;
    final result = await notifier.changeUsername(controller.text);
    if (!mounted) return;
    _toast(context, result.success
        ? 'Username updated'
        : (result.message ?? 'Could not change username.'));
  }

  Future<void> _promptEmail(SettingsNotifier notifier) async {
    final controller = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Theme.of(context).brightness == Brightness.dark
            ? AppColors.darkBackground
            : AppColors.lightSurface,
        title: const Text('Change Email'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(
            labelText: 'New email',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Send Verification'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (confirmed != true || !mounted) return;
    final result = await notifier.changeEmail(controller.text);
    if (!mounted) return;
    _toast(context, result.success
        ? 'Verification email sent to ${controller.text}'
        : (result.message ?? 'Could not change email.'));
  }

  Future<void> _promptPhone(SettingsNotifier notifier) async {
    final controller = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Theme.of(context).brightness == Brightness.dark
            ? AppColors.darkBackground
            : AppColors.lightSurface,
        title: const Text('Change Phone'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.phone,
          decoration: const InputDecoration(
            labelText: 'Phone number',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Send Code'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (confirmed != true || !mounted) return;
    final result = await notifier.changePhone(controller.text);
    if (!mounted) return;
    _toast(context, result.success
        ? 'Verification code sent'
        : (result.message ?? 'Could not change phone.'));
  }

  // ── App lock (PIN setup on first enable) ────────────────────────────

  /// Enables / disables app lock. Turning it on with no PIN stored opens a
  /// setup flow first; if the user cancels, the switch stays off. The PIN is
  /// kept in secure storage when the lock is disabled so re-enabling is
  /// instant.
  Future<void> _toggleAppLock(bool enabled) async {
    final repo = ref.read(appLockRepositoryProvider);
    final notifier = ref.read(settingsProvider.notifier);

    if (enabled) {
      if (!await repo.hasPin()) {
        final pin = await _promptCreatePin();
        if (pin == null || !mounted) return; // cancelled — switch stays off.
        await repo.setPin(pin);
        if (!mounted) return;
      }
      notifier.applyPatch({'app_lock_enabled': true});
      if (mounted) _toast(context, 'App lock is on');
      return;
    }

    final hasPin = await repo.hasPin();
    if (!mounted) return;
    if (hasPin) {
      // Confirm the user really wants to lift the lock.
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          backgroundColor: Theme.of(context).brightness == Brightness.dark
              ? AppColors.darkBackground
              : AppColors.lightSurface,
          title: const Text('Turn Off App Lock?'),
          content: const Text(
            'The app will no longer ask for a PIN when you open it.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Turn Off'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    notifier.applyPatch({'app_lock_enabled': false});
  }

  /// Two-step PIN creation dialog. Returns the PIN or null when cancelled.
  Future<String?> _promptCreatePin() {
    return showDialog<String>(
      context: context,
      builder: (dialogContext) => _CreatePinDialog(),
    );
  }

  Future<void> _confirmReset(SettingsNotifier notifier) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Theme.of(context).brightness == Brightness.dark
            ? AppColors.darkBackground
            : AppColors.lightSurface,
        title: const Text('Reset Settings'),
        content: const Text('Reset all preferences to their defaults?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await notifier.resetToDefaults();
    if (mounted) _toast(context, 'Settings reset');
  }

  // ── Delete account ───────────────────────────────────────────────────

  Widget _buildDeleteAccountButton() {
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: Material(
        color: Colors.transparent,
        child: Ink(
          decoration: BoxDecoration(
            color: AppColors.coral.withValues(alpha: 0x08 / 255),
            borderRadius: BorderRadius.circular(AppRadius.button),
            border: Border.all(
              color: AppColors.coral.withValues(alpha: 0x18 / 255),
            ),
          ),
          child: InkWell(
            onTap: _confirmDeleteAccount,
            borderRadius: BorderRadius.circular(AppRadius.button),
            child: const Center(
              child: Text(
                'Delete Account',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.button,
                  fontWeight: FontWeight.w700,
                  color: AppColors.coral,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ── Section chrome ───────────────────────────────────────────────────

  Widget _section(String title, List<Widget> rows) {
    final muted =
        AppColors.textSecondary;

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sPlus),
            child: Text(
              title.toUpperCase(),
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.micro,
                fontWeight: FontWeight.w700,
                letterSpacing: AppTypography.trackingWider,
                color: muted,
              ),
            ),
          ),
          _SectionCard(rows: rows),
        ],
      ),
    );
  }

  Widget _row({
    required IconData icon,
    required Color color,
    required String label,
    String? value,
    String? badge,
    Widget? trailing,
    VoidCallback? onTap,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final text = AppColors.textPrimary;
    final muted =
        AppColors.textSecondary;

    return _SettingRow(
      icon: icon,
      color: color,
      label: label,
      value: value,
      badge: badge,
      trailing: trailing,
      onTap: onTap,
      isDark: isDark,
      text: text,
      muted: muted,
    );
  }

  Widget _switch(bool value, ValueChanged<bool> onChanged) =>
      _SettingSwitch(value: value, onChanged: onChanged);

  // ── Profile card ─────────────────────────────────────────────────────

  Widget _buildProfileCard(bool isDark, Color text, Color muted) {
    final creatorAsync = ref.watch(_profileCreatorProvider);
    final creator = creatorAsync.asData?.value ?? mockProfileCreator;
    final user = ref.watch(currentUserProvider);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: _openProfile,
        borderRadius: BorderRadius.circular(AppRadius.group),
        child: Ink(
          padding: const EdgeInsets.all(AppSpacing.l),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadius.group),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.09)
                  : Colors.black.withValues(alpha: 0.07),
            ),
            boxShadow: isDark ? null : AppShadows.card,
          ),
          child: Row(
            children: [
              Avatar(photoId: creator.avatar, size: 56, ring: true),
              const SizedBox(width: AppSpacing.l),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      user?.fullName.isNotEmpty == true
                          ? user!.fullName
                          : creator.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.bodyL,
                        fontWeight: FontWeight.w700,
                        color: text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      user?.username?.isNotEmpty == true
                          ? '@${user!.username}'
                          : creator.handle,
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.meta,
                        fontWeight: FontWeight.w600,
                        color: AppColors.accent,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: muted,
                size: AppIconSizes.chevron,
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Sign out ─────────────────────────────────────────────────────────

  Widget _buildSignOutButton() {
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: Material(
        color: Colors.transparent,
        child: Ink(
          decoration: BoxDecoration(
            color: AppColors.coral.withValues(alpha: 0x12 / 255),
            borderRadius: BorderRadius.circular(AppRadius.button),
            border: Border.all(
              color: AppColors.coral.withValues(alpha: 0x30 / 255),
            ),
          ),
          child: InkWell(
            onTap: _confirmSignOut,
            borderRadius: BorderRadius.circular(AppRadius.button),
            child: const Center(
              child: Text(
                'Sign Out',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.button,
                  fontWeight: FontWeight.w700,
                  color: AppColors.coral,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Section card (grouped glass rows) ───────────────────────────────

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.rows});

  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      radius: AppRadius.l,
      child: Column(children: rows),
    );
  }
}

// ── Single setting row ──────────────────────────────────────────────

class _SettingRow extends StatelessWidget {
  const _SettingRow({
    required this.icon,
    required this.color,
    required this.label,
    required this.isDark,
    required this.text,
    required this.muted,
    this.value,
    this.badge,
    this.trailing,
    this.onTap,
  });

  final IconData icon;
  final Color color;
  final String label;
  final String? value;
  final String? badge;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool isDark;
  final Color text;
  final Color muted;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.06)
                  : Colors.black.withValues(alpha: 0.05),
            ),
          ),
        ),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.l,
              vertical: AppSpacing.m,
            ),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0x14 / 255),
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                  ),
                  child: Icon(icon, size: AppIconSizes.compact, color: color),
                ),
                const SizedBox(width: AppSpacing.mPlus),
                Expanded(
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: AppTypography.body,
                            fontWeight: FontWeight.w600,
                            color: text,
                          ),
                        ),
                      ),
                      if (badge != null) ...[
                        const SizedBox(width: AppSpacing.s),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.xsPlus,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.accent.withValues(alpha: 0x18 / 255),
                            borderRadius: BorderRadius.circular(AppRadius.s),
                            border: Border.all(
                              color: AppColors.accent.withValues(alpha: 0x30 / 255),
                            ),
                          ),
                          child: Text(
                            badge!,
                            style: const TextStyle(
                              fontFamily: AppTypography.fontFamily,
                              fontSize: AppTypography.micro,
                              fontWeight: FontWeight.w700,
                              color: AppColors.accent,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (value != null) ...[
                  const SizedBox(width: AppSpacing.s),
                  Text(
                    value!,
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.meta,
                      color: muted,
                    ),
                  ),
                ],
                if (trailing != null) ...[
                  const SizedBox(width: AppSpacing.s),
                  trailing!,
                ] else if (onTap != null) ...[
                  const SizedBox(width: AppSpacing.s),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: muted,
                    size: AppIconSizes.chevron,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Adaptive Material 3 switch ──────────────────────────────────────

class _SettingSwitch extends StatelessWidget {
  const _SettingSwitch({required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Transform.scale(
      scale: 0.85,
      child: Switch.adaptive(
        value: value,
        onChanged: onChanged,
        activeTrackColor: AppColors.accent,
        activeThumbColor: Colors.white,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );
  }
}

// ── App-lock PIN creation (two-step entry) ──────────────────────────

class _CreatePinDialog extends StatefulWidget {
  const _CreatePinDialog();

  @override
  State<_CreatePinDialog> createState() => _CreatePinDialogState();
}

class _CreatePinDialogState extends State<_CreatePinDialog> {
  static const int _pinLength = 4;

  final TextEditingController _controller = TextEditingController();
  final TextEditingController _confirmController = TextEditingController();
  bool _confirming = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  void _next() {
    final pin = _controller.text.trim();
    if (pin.length < _pinLength) {
      setState(() => _error = 'PIN must be $_pinLength digits');
      return;
    }
    if (!RegExp(r'^[0-9]+$').hasMatch(pin)) {
      setState(() => _error = 'Use digits only');
      return;
    }
    setState(() {
      _confirming = true;
      _error = null;
    });
  }

  void _confirm() {
    if (_confirmController.text.trim() != _controller.text.trim()) {
      setState(() => _error = "PINs don't match — try again");
      _confirmController.clear();
      return;
    }
    Navigator.of(context).pop(_controller.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final field = TextField(
      controller: _confirming ? _confirmController : _controller,
      autofocus: true,
      obscureText: true,
      keyboardType: TextInputType.number,
      maxLength: 8,
      decoration: InputDecoration(
        labelText: _confirming ? 'Confirm PIN' : 'New PIN',
        helperText: '$_pinLength digits',
        border: const OutlineInputBorder(),
      ),
    );

    return AlertDialog(
      backgroundColor: AppColors.background,
      title: Text(_confirming ? 'Confirm Your PIN' : 'Set App Lock PIN'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _confirming
                ? 'Enter the same PIN again to confirm.'
                : 'This PIN is required to open EchoCast whenever you return.'
                    ' It is stored securely on this device only.',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.caption,
              color: isDark
                  ? AppColors.darkTextSecondary
                  : AppColors.lightTextSecondary,
            ),
          ),
          const SizedBox(height: AppSpacing.m),
          field,
          if (_error != null) ...[
            const SizedBox(height: AppSpacing.s),
            Text(
              _error!,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.caption,
                fontWeight: FontWeight.w600,
                color: AppColors.coral,
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(null),
          child: Text(
            'Cancel',
            style: TextStyle(
              color: isDark
                  ? AppColors.darkTextSecondary
                  : AppColors.lightTextSecondary,
            ),
          ),
        ),
        TextButton(
          onPressed: _confirming ? _confirm : _next,
          child: Text(
            _confirming ? 'Set PIN' : 'Next',
            style: const TextStyle(color: AppColors.accent),
          ),
        ),
      ],
    );
  }
}


