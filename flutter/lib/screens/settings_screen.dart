import '../core/widgets/skeleton.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:share_plus/share_plus.dart';

import '../core/router/app_routes.dart';
import '../core/services/fcm_service.dart';
import '../core/services/app_user.dart';
import '../data/ecocast.dart';
import '../features/admin/admin_provider.dart';
import '../features/settings/settings_provider.dart';
import '../repositories/authentication_repository.dart';
import '../repositories/offline_cache_repository.dart';
import '../repositories/settings_repository.dart';
import '../responsive/responsive.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../features/home/widgets/mini_player.dart';
import '../features/player/player_provider.dart';

const _speeds = ['0.5×', '0.75×', '1.0×', '1.25×', '1.5×', '2.0×'];

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _clearingCache = false;

  /// Current persisted snapshot (loaded via [settingsProvider]).
  AppSettings get _settings => ref.watch(settingsProvider).settings;

  /// Signed-in user (null in demo mode before sign-in).
  AppUser? get _user => ref.watch(currentUserProvider);

  /// Index into [_speeds] matching the persisted playback speed.
  int get _speedIndex {
    final idx = _speeds.indexOf(_settings.playbackSpeed);
    return idx == -1 ? 2 : idx;
  }

  /// Optimistically persists a settings patch through the shared notifier.
  void _patch(Map<String, dynamic> patch) =>
      ref.read(settingsProvider.notifier).applyPatch(patch);

  Future<void> _clearTemporaryCache() async {
    if (_clearingCache) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Clear temporary cache?'),
        content: const Text(
          'This removes cached browsing data. Downloads and listening history '
          'will be kept.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Clear cache'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _clearingCache = true);
    try {
      final cache = ref.read(offlineCacheRepositoryProvider);
      await Future.wait([
        cache.clearArea(CacheArea.home),
        cache.clearArea(CacheArea.discover),
        cache.clearArea(CacheArea.podcast),
        cache.clearArea(CacheArea.episodes),
        cache.clearArea(CacheArea.profile),
      ]);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Temporary cache cleared'),
            behavior: SnackBarBehavior.floating,
          ),
        );
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'settings',
          context: ErrorDescription('while clearing the temporary cache'),
        ),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Could not clear the temporary cache. Try again.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
    } finally {
      if (mounted) setState(() => _clearingCache = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final adminAccess = ref.watch(adminTierProvider);
    final showAdmin =
        !adminAccess.isLoading &&
        !adminAccess.hasError &&
        AdminTier.fromDatabase(adminAccess.value) != null;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        child: ResponsiveFrame(
          maxWidth: AppResponsive.maxColumnWidth,
          child: Stack(
            children: [
              Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            GlassIconButton(
                              icon: Icons.chevron_left,
                              iconSize: 24,
                              color: AppColors.textSecondary,
                              onTap: () => Navigator.of(context).pop(),
                            ),
                            const SizedBox(width: 16),
                            Text(
                              'Settings',
                              style: TextStyle(
                                fontFamily: AppFonts.display,
                                fontSize: 24,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.5,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ],
                        ),
                        _SettingsAvatar(),
                      ],
                    ),
                  ),
                  // SingleChildScrollView + Column (not a lazy ListView) so
                  // every settings section is always built — the Creator entry
                  // must exist in the tree even when it sits below the fold.
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 150),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _SectionLabel('Account'),
                          _AccountCard(
                            name: _user?.displayName ?? 'Your account',
                            email: _user?.email ?? '',
                            avatarUrl: _user == null
                                ? ''
                                : (_user!.avatarUrl ?? ''),
                          ),
                          if (showAdmin &&
                              AdminTier.fromDatabase(adminAccess.value)!
                                  .allows(AdminTier.admin)) ...[
                            const SizedBox(height: 12),
                            GlassPanel(
                              radius: 24,
                              child: _SettingRow(
                                title: 'Admin dashboard',
                                subtitle: 'View platform activity',
                                trailing: const Icon(Icons.dashboard_outlined),
                                onTap: () =>
                                    context.push(AppRoutes.adminDashboard),
                              ),
                            ),
                          ],
                          if (showAdmin) ...[
                            const SizedBox(height: 12),
                            GlassPanel(
                              radius: 24,
                              child: _SettingRow(
                                title: 'Admin Panel',
                                subtitle: 'Manage EcoCast',
                                trailing: const Icon(
                                  Icons.admin_panel_settings_outlined,
                                ),
                                onTap: () => context.push(AppRoutes.admin),
                              ),
                            ),
                          ],
                          const SizedBox(height: 20),
                          _SectionLabel('Privacy & Security'),
                          _PrivacyCard(
                            onBlockedUsers: () =>
                                context.push(AppRoutes.settingsBlocked),
                            onSecurity: () =>
                                context.push(AppRoutes.settingsSecurity),
                            onDataManagement: () =>
                                context.push(AppRoutes.settingsData),
                          ),
                          const SizedBox(height: 20),
                          _SectionLabel('Playback'),
                          _PlaybackCard(
                            speedIndex: _speedIndex,
                            onSpeedChanged: (i) =>
                                _patch({'playback_speed': _speeds[i]}),
                            autoplay: _settings.autoplay,
                            onAutoplayChanged: (v) => _patch({'autoplay': v}),
                          ),
                          const SizedBox(height: 20),
                          _SectionLabel('Downloads & Storage'),
                          _DownloadsCard(
                            wifiOnly: _settings.wifiOnly,
                            onWifiOnlyChanged: (v) => _patch({'wifi_only': v}),
                            clearingCache: _clearingCache,
                            onClearCache: _clearTemporaryCache,
                          ),
                          const SizedBox(height: 20),
                          _SectionLabel('Notifications'),
                          _NotificationsCard(
                            pushEnabled: _settings.pushEnabled,
                            newEpisodes: _settings.newEpisodeAlerts,
                            newFollowers: _settings.newFollowerAlerts,
                            comments: _settings.commentAlerts,
                            replies: _settings.replyAlerts,
                            mentions: _settings.mentionAlerts,
                            liveInvites: _settings.liveAlerts,
                            creatorUploads: _settings.creatorUploadAlerts,
                            transactions: _settings.transactionAlerts,
                            withdrawals: _settings.withdrawalAlerts,
                            verification: _settings.verificationAlerts,
                            weeklyDigest: _settings.weeklyDigest,
                            systemAnnouncements: _settings.systemAnnouncements,
                            gifts: _settings.giftAlerts,
                            onPushEnabled: (v) {
                              // The browser may require notification permission
                              // to be requested directly from this user gesture.
                              if (v) {
                                unawaited(
                                  ref
                                      .read(fcmServiceProvider)
                                      .requestPermissionAndRegister()
                                      .then<void>((_) {}),
                                );
                              }
                              _patch({'push_enabled': v});
                            },
                            onNewEpisodes: (v) =>
                                _patch({'new_episode_alerts': v}),
                            onNewFollowers: (v) =>
                                _patch({'new_follower_alerts': v}),
                            onComments: (v) => _patch({'comment_alerts': v}),
                            onReplies: (v) => _patch({'reply_alerts': v}),
                            onMentions: (v) => _patch({'mention_alerts': v}),
                            onLiveInvites: (v) => _patch({'live_alerts': v}),
                            onCreatorUploads: (v) =>
                                _patch({'creator_upload_alerts': v}),
                            onTransactions: (v) =>
                                _patch({'transaction_alerts': v}),
                            onWithdrawals: (v) =>
                                _patch({'withdrawal_alerts': v}),
                            onVerification: (v) =>
                                _patch({'verification_alerts': v}),
                            onWeeklyDigest: (v) => _patch({'weekly_digest': v}),
                            onSystemAnnouncements: (v) =>
                                _patch({'system_announcements': v}),
                            onGifts: (v) => _patch({'gift_alerts': v}),
                          ),
                          const SizedBox(height: 20),
                          _SectionLabel('Appearance'),
                          _AppearanceCard(
                            textScale:
                                ((double.tryParse(
                                              _settings.fontScale.replaceAll(
                                                '%',
                                                '',
                                              ),
                                            ) ??
                                            100) /
                                        100)
                                    .clamp(0.8, 1.4)
                                    .toDouble(),
                            onTextScale: (v) =>
                                _patch({'font_scale': '${(v * 100).round()}%'}),
                          ),
                          const SizedBox(height: 20),
                          _SectionLabel('Creator'),
                          _CreatorSection(isCreator: _user?.isCreator == true),
                          const SizedBox(height: 20),
                          _SectionLabel('About'),
                          const _AboutCard(),
                          const SizedBox(height: 20),
                          _LogoutRow(
                            onLogout: () async {
                              await ref
                                  .read(authUserProvider.notifier)
                                  .signOut();
                              if (context.mounted) context.go(AppRoutes.login);
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: MiniPlayer(
                  onOpen: () => context.push(AppRoutes.player),
                  onClose: () => ref.read(playerProvider.notifier).stop(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Creator section in Settings — creators get the dashboard; listeners get
/// a "Become a Creator" entry that opens the request flow.
class _CreatorSection extends StatelessWidget {
  const _CreatorSection({required this.isCreator});

  final bool isCreator;

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      radius: 24,
      child: Column(
        children: [
          _SettingRow(
            title: isCreator ? 'Creator Dashboard' : 'Become a Creator',
            subtitle: isCreator ? 'Balance, analytics and your studio' : 'Fill in your details and request approval to host live rooms and publish podcasts',
            trailing: isCreator
                ? const Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: AppColors.evergreenBright,
                  )
                : const Icon(
                    Icons.workspace_premium_rounded,
                    size: 18,
                    color: AppColors.evergreenBright,
                  ),
            onTap: () => isCreator
                ? context.push(AppRoutes.dashboard)
                : context.push(AppRoutes.creatorRegister),
          ),
          if (isCreator) ...[
            const SizedBox(height: 4),
            _SettingRow(
              title: 'Wallet',
              subtitle: 'Balance and payments',
              trailing: const Icon(
                Icons.account_balance_wallet_rounded,
                size: 18,
                color: AppColors.evergreenBright,
              ),
              onTap: () => context.push(AppRoutes.wallet),
            ),
          ],
        ],
      ),
    );
  }
}

class _LogoutRow extends StatelessWidget {
  const _LogoutRow({required this.onLogout});

  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      radius: 24,
      child: Column(
        children: [
          _SettingRow(
            title: 'Logout',
            subtitle: 'Sign out of EcoCast on this device',
            trailing: const Icon(
              Icons.logout_rounded,
              size: 18,
              color: AppColors.red,
            ),
            onTap: () async {
              final confirmed = await showDialog<bool>(
                context: context,
                builder: (dialogContext) => AlertDialog(
                  backgroundColor: AppColors.surfaceElevated,
                  title: Text(
                    'Log out?',
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  content: Text(
                    'You will need to sign in again to access your account.',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(dialogContext).pop(false),
                      child: const Text('Cancel'),
                    ),
                    TextButton(
                      onPressed: () => Navigator.of(dialogContext).pop(true),
                      child: const Text(
                        'Logout',
                        style: TextStyle(
                          color: AppColors.red,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              );
              if (confirmed == true) onLogout();
            },
          ),
        ],
      ),
    );
  }
}

class _SettingsAvatar extends ConsumerWidget {
  const _SettingsAvatar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    final raw = user?.avatarUrl ?? '';
    final avatar = raw.trim().isEmpty ? '1494790108377-be9c29b29330' : raw;
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.evergreen.withValues(alpha: 0.3)),
      ),
      child: ClipOval(
        child: Image.network(
          avatarUrl(avatar, width: 100),
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => ColoredBox(color: AppColors.surfaceSubtle),
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
      child: Text(
        label.toUpperCase(),
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          letterSpacing: 2.0,
          color: AppColors.textTertiary,
        ),
      ),
    );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({
    required this.name,
    required this.email,
    required this.avatarUrl,
  });

  final String name;
  final String email;
  final String avatarUrl;

  @override
  Widget build(BuildContext context) {
    final avatar = avatarUrl.trim().isEmpty
        ? ''
        : artworkUrl(avatarUrl, width: 128);
    return GlassPanel(
      radius: 24,
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: avatar.isEmpty
                    ? ColoredBox(
                        color: AppColors.surfaceSubtle,
                        child: SizedBox(width: 64, height: 64),
                      )
                    : Image.network(
                        avatar,
                        width: 64,
                        height: 64,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) =>
                            ColoredBox(color: AppColors.surfaceSubtle),
                      ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      email.isEmpty ? 'Signed in on EcoCast' : email,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textTertiary,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.evergreen.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.edit_outlined,
                  size: 18,
                  color: AppColors.evergreenBright,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(Icons.link, size: 20, color: AppColors.textTertiary),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Connected Accounts',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              Icon(Icons.chevron_right, size: 18, color: AppColors.textDim),
            ],
          ),
        ],
      ),
    );
  }
}

class _PlaybackCard extends StatelessWidget {
  const _PlaybackCard({
    required this.speedIndex,
    required this.onSpeedChanged,
    required this.autoplay,
    required this.onAutoplayChanged,
  });

  final int speedIndex;
  final ValueChanged<int> onSpeedChanged;
  final bool autoplay;
  final ValueChanged<bool> onAutoplayChanged;

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      radius: 24,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Playback Speed',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    Text(
                      _speeds[speedIndex],
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.evergreenBright,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceSubtle.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      for (var i = 0; i < _speeds.length; i++)
                        Expanded(
                          child: GestureDetector(
                            onTap: () => onSpeedChanged(i),
                            child: Semantics(
                              button: true,
                              selected: i == speedIndex,
                              label: 'Playback speed ${_speeds[i]}',
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: i == speedIndex
                                      ? AppColors.evergreen
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  _speeds[i],
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: i == speedIndex
                                        ? Colors.white
                                        : AppColors.textTertiary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, thickness: 1, color: AppColors.divider),
          _SettingRow(
            title: 'Play next episode',
            trailing: _Toggle(
              active: autoplay,
              label: 'Autoplay next episode',
              onChanged: onAutoplayChanged,
            ),
          ),
        ],
      ),
    );
  }
}

class _DownloadsCard extends StatelessWidget {
  const _DownloadsCard({
    required this.wifiOnly,
    required this.onWifiOnlyChanged,
    required this.clearingCache,
    required this.onClearCache,
  });

  final bool wifiOnly;
  final ValueChanged<bool> onWifiOnlyChanged;
  final bool clearingCache;
  final VoidCallback onClearCache;

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      radius: 24,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Clear cached browsing data without removing downloads or listening history.',
            style: TextStyle(
              fontSize: 14,
              height: 1.4,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 24),
          _SettingRow(
            title: 'Download over Wi-Fi only',
            subtitle: 'Avoid using mobile data for downloads',
            trailing: _Toggle(
              active: wifiOnly,
              label: 'Download over Wi-Fi only',
              onChanged: onWifiOnlyChanged,
            ),
          ),
          const SizedBox(height: 24),
          OutlinedButton.icon(
            onPressed: clearingCache ? null : onClearCache,
            icon: clearingCache
                ? const SizedBox.square(dimension: 18, child: SkeletonBusy())
                : const Icon(Icons.delete_sweep_outlined),
            label: Text(
              clearingCache ? 'Clearing cache' : 'Clear temporary cache',
            ),
          ),
        ],
      ),
    );
  }
}

class _NotificationsCard extends StatelessWidget {
  const _NotificationsCard({
    required this.pushEnabled,
    required this.newEpisodes,
    required this.newFollowers,
    required this.comments,
    required this.replies,
    required this.mentions,
    required this.liveInvites,
    required this.creatorUploads,
    required this.transactions,
    required this.withdrawals,
    required this.verification,
    required this.weeklyDigest,
    required this.systemAnnouncements,
    required this.gifts,
    required this.onPushEnabled,
    required this.onNewEpisodes,
    required this.onNewFollowers,
    required this.onComments,
    required this.onReplies,
    required this.onMentions,
    required this.onLiveInvites,
    required this.onCreatorUploads,
    required this.onTransactions,
    required this.onWithdrawals,
    required this.onVerification,
    required this.onWeeklyDigest,
    required this.onSystemAnnouncements,
    required this.onGifts,
  });

  final bool pushEnabled;
  final bool newEpisodes;
  final bool newFollowers;
  final bool comments;
  final bool replies;
  final bool mentions;
  final bool liveInvites;
  final bool creatorUploads;
  final bool transactions;
  final bool withdrawals;
  final bool verification;
  final bool weeklyDigest;
  final bool systemAnnouncements;
  final bool gifts;
  final ValueChanged<bool> onPushEnabled;
  final ValueChanged<bool> onNewEpisodes;
  final ValueChanged<bool> onNewFollowers;
  final ValueChanged<bool> onComments;
  final ValueChanged<bool> onReplies;
  final ValueChanged<bool> onMentions;
  final ValueChanged<bool> onLiveInvites;
  final ValueChanged<bool> onCreatorUploads;
  final ValueChanged<bool> onTransactions;
  final ValueChanged<bool> onWithdrawals;
  final ValueChanged<bool> onVerification;
  final ValueChanged<bool> onWeeklyDigest;
  final ValueChanged<bool> onSystemAnnouncements;
  final ValueChanged<bool> onGifts;

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      radius: 24,
      child: Column(
        children: [
          _SettingRow(
            title: 'Push notifications',

            trailing: _Toggle(
              active: pushEnabled,
              label: 'Push notifications',
              onChanged: onPushEnabled,
            ),
          ),
          Divider(height: 1, thickness: 1, color: AppColors.divider),
          ExpansionTile(
            maintainState: false,
            shape: const Border(),
            collapsedShape: const Border(),
            title: const Text(
              'Choose alerts',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
            children: [
              _SettingRow(
                title: 'New Episodes',
                trailing: _Toggle(
                  active: newEpisodes,
                  label: 'New episodes',
                  onChanged: onNewEpisodes,
                ),
              ),
              Divider(height: 1, thickness: 1, color: AppColors.divider),
              _SettingRow(
                title: 'New Followers',
                trailing: _Toggle(
                  active: newFollowers,
                  label: 'New followers',
                  onChanged: onNewFollowers,
                ),
              ),
              Divider(height: 1, thickness: 1, color: AppColors.divider),
              _SettingRow(
                title: 'Comment and reply alerts',
                trailing: _Toggle(
                  active: comments,
                  label: 'Comments and replies',
                  onChanged: onComments,
                ),
              ),
              Divider(height: 1, thickness: 1, color: AppColors.divider),
              _SettingRow(
                title: 'Mentions',
                trailing: _Toggle(
                  active: mentions,
                  label: 'Mentions',
                  onChanged: onMentions,
                ),
              ),
              Divider(height: 1, thickness: 1, color: AppColors.divider),
              _SettingRow(
                title: 'Live Room Invites',
                trailing: _Toggle(
                  active: liveInvites,
                  label: 'Live room invites',
                  onChanged: onLiveInvites,
                ),
              ),
              Divider(height: 1, thickness: 1, color: AppColors.divider),
              _SettingRow(
                title: 'Creator Uploads',
                trailing: _Toggle(
                  active: creatorUploads,
                  label: 'Creator uploads',
                  onChanged: onCreatorUploads,
                ),
              ),
              Divider(height: 1, thickness: 1, color: AppColors.divider),
              _SettingRow(
                title: 'Gifts & Coins',
                trailing: _Toggle(
                  active: gifts,
                  label: 'Gifts and coins',
                  onChanged: onGifts,
                ),
              ),
              Divider(height: 1, thickness: 1, color: AppColors.divider),
              _SettingRow(
                title: 'Payments & Withdrawals',
                trailing: _Toggle(
                  active: withdrawals,
                  label: 'Payments and withdrawals',
                  onChanged: onWithdrawals,
                ),
              ),
              Divider(height: 1, thickness: 1, color: AppColors.divider),
              _SettingRow(
                title: 'Account & Verification',
                trailing: _Toggle(
                  active: verification,
                  label: 'Account and verification',
                  onChanged: onVerification,
                ),
              ),
              Divider(height: 1, thickness: 1, color: AppColors.divider),
              _SettingRow(
                title: 'System Announcements',
                trailing: _Toggle(
                  active: systemAnnouncements,
                  label: 'System announcements',
                  onChanged: onSystemAnnouncements,
                ),
              ),
              Divider(height: 1, thickness: 1, color: AppColors.divider),
              _SettingRow(
                title: 'Weekly Digest',
                trailing: _Toggle(
                  active: weeklyDigest,
                  label: 'Weekly digest',
                  onChanged: onWeeklyDigest,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Privacy & Security entries — wires the Blocked Users / Security / Data
/// Management subpages that the router already registers but Settings never
/// surfaced (audit §13: orphaned `/settings/blocked|security|data`).
class _PrivacyCard extends StatelessWidget {
  const _PrivacyCard({
    required this.onBlockedUsers,
    required this.onSecurity,
    required this.onDataManagement,
  });

  final VoidCallback onBlockedUsers;
  final VoidCallback onSecurity;
  final VoidCallback onDataManagement;

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      radius: 24,
      child: Column(
        children: [
          _SettingRow(
            title: 'Blocked Users',
            subtitle: 'Manage who cannot interact with you',
            trailing: Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: AppColors.textTertiary,
            ),
            onTap: onBlockedUsers,
          ),
          Divider(height: 1, thickness: 1, color: AppColors.divider),
          _SettingRow(
            title: 'Security',
            subtitle: 'App lock, biometrics and sign-in',
            trailing: Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: AppColors.textTertiary,
            ),
            onTap: onSecurity,
          ),
          Divider(height: 1, thickness: 1, color: AppColors.divider),
          _SettingRow(
            title: 'Data Management',
            subtitle: 'Export, clear history and storage',
            trailing: Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: AppColors.textTertiary,
            ),
            onTap: onDataManagement,
          ),
        ],
      ),
    );
  }
}

class _AppearanceCard extends StatelessWidget {
  const _AppearanceCard({required this.textScale, required this.onTextScale});

  final double textScale;
  final ValueChanged<double> onTextScale;

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      radius: 24,
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Text size',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              Text(
                '${(textScale * 100).round()}%',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.evergreenBright,
                ),
              ),
            ],
          ),
          Slider(
            value: textScale,
            min: 0.8,
            max: 1.4,
            divisions: 6,
            semanticFormatterCallback: (value) =>
                '${(value * 100).round()} percent',
            activeColor: AppColors.evergreen,
            inactiveColor: AppColors.border,
            onChanged: onTextScale,
          ),
        ],
      ),
    );
  }
}

Future<void> _shareEcoCastApp(BuildContext context) async {
  try {
    await SharePlus.instance.share(
      ShareParams(
        text: 'Discover podcasts, live audio and creators on EcoCast.\nhttps://ecocast.vercel.app',
        subject: 'Join me on EcoCast',
      ),
    );
  } catch (_) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Could not open sharing. Please try again.'),
      ),
    );
  }
}

class _AboutCard extends StatelessWidget {
  const _AboutCard();

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      radius: 24,
      child: Column(
        children: [
          _SettingRow(
            title: 'Version',
            trailing: Text(
              '1.0.0',
              style: TextStyle(fontSize: 12, color: AppColors.textDim),
            ),
          ),
          Divider(height: 1, thickness: 1, color: AppColors.divider),
          _SettingRow(
            title: 'Share EcoCast',
            subtitle: 'Invite someone to use the app',
            trailing: Icon(
              Icons.ios_share_rounded,
              size: 18,
              color: AppColors.evergreenBright,
            ),
            onTap: () => _shareEcoCastApp(context),
          ),
          Divider(height: 1, thickness: 1, color: AppColors.divider),
          _SettingRow(
            title: 'Terms of Service',
            trailing: Icon(
              Icons.open_in_new,
              size: 16,
              color: AppColors.textDim,
            ),
            onTap: () => launchUrl(
              Uri.parse('https://ecocast.vercel.app/terms.html'),
              mode: LaunchMode.externalApplication,
            ),
          ),
          Divider(height: 1, thickness: 1, color: AppColors.divider),
          _SettingRow(
            title: 'Privacy Policy',
            trailing: Icon(
              Icons.open_in_new,
              size: 16,
              color: AppColors.textDim,
            ),
            onTap: () => launchUrl(
              Uri.parse('https://ecocast.vercel.app/privacy.html'),
              mode: LaunchMode.externalApplication,
            ),
          ),
          Divider(height: 1, thickness: 1, color: AppColors.divider),
          _SettingRow(
            title: 'Request account deletion',
            trailing: const Icon(Icons.open_in_new, size: 16),
            onTap: () => launchUrl(
              Uri.parse(
                'https://ecocast.vercel.app/privacy.html#delete-account',
              ),
              mode: LaunchMode.externalApplication,
            ),
          ),
          _SettingRow(
            title: 'Contact Support',
            trailing: const Icon(Icons.email_outlined, size: 16),
            onTap: () =>
                launchUrl(Uri.parse('mailto:gogovisamuel622@gmail.com')),
          ),
        ],
      ),
    );
  }
}

class _SettingRow extends StatelessWidget {
  const _SettingRow({
    required this.title,
    this.subtitle,
    required this.trailing,
    this.onTap,
  });

  final String title;
  final String? subtitle;
  final Widget trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textTertiary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 12),
            trailing,
          ],
        ),
      ),
    );
  }
}

class _Toggle extends StatelessWidget {
  const _Toggle({
    required this.active,
    required this.label,
    required this.onChanged,
  });

  final bool active;
  final String label;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      toggled: active,
      child: Switch.adaptive(
        value: active,
        onChanged: onChanged,
        materialTapTargetSize: MaterialTapTargetSize.padded,
      ),
    );
  }
}
