import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/router/app_routes.dart';
import '../core/services/app_user.dart';
import '../data/ecocast.dart';
import '../features/settings/settings_provider.dart';
import '../repositories/authentication_repository.dart';
import '../repositories/settings_repository.dart';
import '../responsive/responsive.dart';
import '../providers/theme_mode_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/mini_player.dart';

const _speeds = ['0.75x', '1x', '1.5x', '2x'];

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  double _textScale = 3;

  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(settingsProvider.notifier).load());
  }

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

  @override
  Widget build(BuildContext context) {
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
                            color: AppColors.zinc300,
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
                        offlineMode: _settings.wifiOnly,
                        onOfflineChanged: (v) => _patch({'wifi_only': v}),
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
                        onPushEnabled: (v) => _patch({'push_enabled': v}),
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
                        onWeeklyDigest: (v) =>
                            _patch({'weekly_digest': v}),
                        onSystemAnnouncements: (v) =>
                            _patch({'system_announcements': v}),
                        onGifts: (v) => _patch({'gift_alerts': v}),
                      ),
                      const SizedBox(height: 20),
                      _SectionLabel('Appearance'),
                      _AppearanceCard(
                        textScale: _textScale,
                        onTextScale: (v) => setState(() => _textScale = v),
                      ),
                      const SizedBox(height: 20),
                      _SectionLabel('Creator'),
                      _CreatorSection(isCreator: _user?.isCreator == true),
                      const SizedBox(height: 20),
                      _SectionLabel('About'),
                      const _AboutCard(),
                      const SizedBox(height: 20),
                      _SectionLabel('Account'),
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
            const MiniPlayerOverlay(),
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
            subtitle: isCreator
                ? 'Balance, analytics and your studio'
                : 'Fill in your details and request approval to host live rooms and publish podcasts',
            trailing: isCreator
                ? const Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: AppColors.purpleLight,
                  )
                : const Icon(
                    Icons.workspace_premium_rounded,
                    size: 18,
                    color: AppColors.purpleLight,
                  ),
            onTap: () => isCreator
                ? context.push(AppRoutes.dashboard)
                : context.push(AppRoutes.creatorRegister),
          ),
          if (isCreator) ...[
            const SizedBox(height: 4),
            _SettingRow(
              title: 'Wallet',
              subtitle: 'Coins, earnings, packages and withdrawals',
              trailing: const Icon(
                Icons.account_balance_wallet_rounded,
                size: 18,
                color: AppColors.purpleLight,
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
            subtitle: 'Sign out of EchoCast on this device',
            trailing: const Icon(
              Icons.logout_rounded,
              size: 18,
              color: AppColors.red,
            ),
            onTap: () async {
              final confirmed = await showDialog<bool>(
                context: context,
                builder: (dialogContext) => AlertDialog(
                  backgroundColor: AppColors.zinc900,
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
                    style: TextStyle(color: AppColors.zinc400, fontSize: 13),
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
    final avatar = raw.trim().isEmpty
        ? '1494790108377-be9c29b29330'
        : raw;
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: AppColors.purple.withValues(alpha: 0.3),
        ),
      ),
      child: ClipOval(
        child: Image.network(
          avatarUrl(avatar, width: 100),
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) =>
              ColoredBox(color: AppColors.zinc900),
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
          fontSize: 10,
          fontWeight: FontWeight.w700,
          letterSpacing: 2.0,
          color: AppColors.zinc500,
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
                        color: AppColors.zinc900,
                        child: SizedBox(width: 64, height: 64),
                      )
                    : Image.network(
                        avatar,
                        width: 64,
                        height: 64,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) =>
                            ColoredBox(color: AppColors.zinc900),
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
                      email.isEmpty ? 'Signed in on EchoCast' : email,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.zinc500,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.purpleDark.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.edit_outlined,
                  size: 18,
                  color: AppColors.purpleLight,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(Icons.link, size: 20, color: AppColors.zinc500),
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
              Icon(Icons.chevron_right, size: 18, color: AppColors.zinc600),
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
                        color: AppColors.purpleLight,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: AppColors.zinc900.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      for (var i = 0; i < _speeds.length; i++)
                        Expanded(
                          child: GestureDetector(
                            onTap: () => onSpeedChanged(i),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              decoration: BoxDecoration(
                                color: i == speedIndex
                                    ? AppColors.purpleDark
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                _speeds[i],
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: i == speedIndex
                                      ? Colors.white
                                      : AppColors.zinc500,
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
          const Divider(height: 1, thickness: 1, color: Color(0x0DFFFFFF)),
          _SettingRow(
            title: 'Audio Quality',
            subtitle: 'Normal (96kbps)',
            trailing: Row(
              children: [
                Text(
                  'Change',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.zinc400,
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  Icons.keyboard_arrow_down,
                  size: 16,
                  color: AppColors.zinc400,
                ),
              ],
            ),
          ),
          const Divider(height: 1, thickness: 1, color: Color(0x0DFFFFFF)),
          _SettingRow(
            title: 'Autoplay Next Episode',
            trailing: _Toggle(active: autoplay, onChanged: onAutoplayChanged),
          ),
        ],
      ),
    );
  }
}

class _DownloadsCard extends StatelessWidget {
  const _DownloadsCard({required this.offlineMode, required this.onOfflineChanged});

  final bool offlineMode;
  final ValueChanged<bool> onOfflineChanged;

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      radius: 24,
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Storage Usage',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        '4.2 GB of 128 GB used',
                        style: TextStyle(
                          fontSize: 10,
                          color: AppColors.zinc500,
                        ),
                      ),
                    ],
                  ),
                  Text(
                    '3%',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.zinc300,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const ProgressBar(progress: 0.03, height: 8),
            ],
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Offline Mode',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              _Toggle(active: offlineMode, onChanged: onOfflineChanged),
            ],
          ),
          const SizedBox(height: 24),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
            ),
            child: Text(
              'Clear Cache (240MB)',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.zinc400,
              ),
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
            title: 'Push Notifications',
            subtitle: 'Master switch for device alerts',
            trailing: _Toggle(active: pushEnabled, onChanged: onPushEnabled),
          ),
          const Divider(height: 1, thickness: 1, color: Color(0x0DFFFFFF)),
          _SettingRow(
            title: 'New Episodes',
            trailing: _Toggle(active: newEpisodes, onChanged: onNewEpisodes),
          ),
          const Divider(height: 1, thickness: 1, color: Color(0x0DFFFFFF)),
          _SettingRow(
            title: 'New Followers',
            trailing: _Toggle(active: newFollowers, onChanged: onNewFollowers),
          ),
          const Divider(height: 1, thickness: 1, color: Color(0x0DFFFFFF)),
          _SettingRow(
            title: 'Comments & Replies',
            trailing: _Toggle(active: comments, onChanged: onComments),
          ),
          const Divider(height: 1, thickness: 1, color: Color(0x0DFFFFFF)),
          _SettingRow(
            title: 'Mentions',
            trailing: _Toggle(active: mentions, onChanged: onMentions),
          ),
          const Divider(height: 1, thickness: 1, color: Color(0x0DFFFFFF)),
          _SettingRow(
            title: 'Live Room Invites',
            trailing: _Toggle(active: liveInvites, onChanged: onLiveInvites),
          ),
          const Divider(height: 1, thickness: 1, color: Color(0x0DFFFFFF)),
          _SettingRow(
            title: 'Creator Uploads',
            trailing: _Toggle(active: creatorUploads, onChanged: onCreatorUploads),
          ),
          const Divider(height: 1, thickness: 1, color: Color(0x0DFFFFFF)),
          _SettingRow(
            title: 'Gifts & Coins',
            trailing: _Toggle(active: gifts, onChanged: onGifts),
          ),
          const Divider(height: 1, thickness: 1, color: Color(0x0DFFFFFF)),
          _SettingRow(
            title: 'Payments & Withdrawals',
            trailing: _Toggle(active: withdrawals, onChanged: onWithdrawals),
          ),
          const Divider(height: 1, thickness: 1, color: Color(0x0DFFFFFF)),
          _SettingRow(
            title: 'Account & Verification',
            trailing: _Toggle(active: verification, onChanged: onVerification),
          ),
          const Divider(height: 1, thickness: 1, color: Color(0x0DFFFFFF)),
          _SettingRow(
            title: 'System Announcements',
            trailing:
                _Toggle(active: systemAnnouncements, onChanged: onSystemAnnouncements),
          ),
          const Divider(height: 1, thickness: 1, color: Color(0x0DFFFFFF)),
          _SettingRow(
            title: 'Weekly Digest',
            trailing: _Toggle(active: weeklyDigest, onChanged: onWeeklyDigest),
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
              color: AppColors.zinc500,
            ),
            onTap: onBlockedUsers,
          ),
          const Divider(height: 1, thickness: 1, color: Color(0x0DFFFFFF)),
          _SettingRow(
            title: 'Security',
            subtitle: 'App lock, biometrics and sign-in',
            trailing: Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: AppColors.zinc500,
            ),
            onTap: onSecurity,
          ),
          const Divider(height: 1, thickness: 1, color: Color(0x0DFFFFFF)),
          _SettingRow(
            title: 'Data Management',
            subtitle: 'Export, clear history and storage',
            trailing: Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: AppColors.zinc500,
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
          const _ThemeModeSelector(),
          const SizedBox(height: 24),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'Text Scaling',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          Slider(
            value: textScale,
            min: 1,
            max: 5,
            divisions: 4,
            activeColor: AppColors.purple,
            inactiveColor: AppColors.zinc800,
            onChanged: onTextScale,
          ),
        ],
      ),
    );
  }
}

/// Dark / Light / System selector — live-wired to [themeModeProvider], so
/// tapping an option re-themes the whole app instantly and the choice
/// persists across restarts.
class _ThemeModeSelector extends ConsumerWidget {
  const _ThemeModeSelector();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(themeModeProvider);
    final notifier = ref.read(themeModeProvider.notifier);
    return Row(
      children: [
        Expanded(
          child: _ThemeOption(
            label: 'Dark',
            dark: true,
            selected: mode == ThemeMode.dark,
            onTap: notifier.setDark,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _ThemeOption(
            label: 'Light',
            dark: false,
            selected: mode == ThemeMode.light,
            onTap: notifier.setLight,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _ThemeOption(
            label: 'System',
            dark: null,
            selected: mode == ThemeMode.system,
            onTap: notifier.setSystem,
          ),
        ),
      ],
    );
  }
}

class _ThemeOption extends StatelessWidget {
  const _ThemeOption({
    required this.label,
    required this.dark,
    required this.selected,
    this.onTap,
  });

  final String label;

  /// null = system (gradient preview)
  final bool? dark;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      selected: selected,
      child: GestureDetector(
      onTap: onTap,
      child: Column(
      children: [
        AspectRatio(
          aspectRatio: 1,
          child: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: selected
                    ? AppColors.purple
                    : Colors.white.withValues(alpha: 0.05),
                width: selected ? 2 : 1,
              ),
              color: dark == false ? const Color(0xFFF4F4F5) : null,
              gradient: dark == null
                  ? LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [AppColors.background, Color(0xFFF4F4F5)],
                    )
                  : null,
            ),
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                color: dark == true
                    ? AppColors.zinc900.withValues(alpha: 0.5)
                    : (dark == false
                        ? const Color(0xFFD4D4D8)
                        : AppColors.zinc500.withValues(alpha: 0.2)),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          label,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w700,
            color: selected ? AppColors.purpleLight : AppColors.zinc500,
          ),
        ),
      ],
      ),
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
              '2.4.1 (Build 842)',
              style: TextStyle(fontSize: 12, color: AppColors.zinc500),
            ),
          ),
          const Divider(height: 1, thickness: 1, color: Color(0x0DFFFFFF)),
          _SettingRow(
            title: 'Terms of Service',
            trailing: Icon(Icons.open_in_new, size: 16, color: AppColors.zinc600),
            onTap: () => ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Opening Terms of Service')),
            ),
          ),
          const Divider(height: 1, thickness: 1, color: Color(0x0DFFFFFF)),
          _SettingRow(
            title: 'Privacy Policy',
            trailing: Icon(Icons.open_in_new, size: 16, color: AppColors.zinc600),
            onTap: () => ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Opening Privacy Policy')),
            ),
          ),
          const Divider(height: 1, thickness: 1, color: Color(0x0DFFFFFF)),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              'Contact Support',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.purpleLight.withValues(alpha: 0.9),
              ),
            ),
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
                        fontSize: 10,
                        color: AppColors.zinc500,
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
  const _Toggle({required this.active, required this.onChanged});

  final bool active;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => onChanged(!active),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 44,
        height: 24,
        decoration: BoxDecoration(
          color: active ? AppColors.purpleDark : AppColors.zinc800,
          borderRadius: BorderRadius.circular(999),
        ),
        child: AnimatedAlign(
          duration: const Duration(milliseconds: 200),
          alignment: active ? Alignment.centerRight : Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.all(2),
            child: Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                color: active ? Colors.white : AppColors.zinc500,
                shape: BoxShape.circle,
                boxShadow: const [
                  BoxShadow(color: Colors.black26, blurRadius: 2),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
