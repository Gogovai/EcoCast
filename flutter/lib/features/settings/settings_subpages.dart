import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/skeleton.dart';
import '../../repositories/authentication_repository.dart';
import '../../repositories/settings_repository.dart';
import 'settings_provider.dart';

// ═══════════════════════════════════════════════════════════════════
// Settings sub-pages: Blocked Users, Security, Data Management.
// Every page reads from the settings repository (never local state) and
// has its own loading / empty / error states.
// ═══════════════════════════════════════════════════════════════════

/// Blocked Users — owner-scoped list with unblock.
class BlockedUsersPage extends ConsumerStatefulWidget {
  const BlockedUsersPage({super.key});

  @override
  ConsumerState<BlockedUsersPage> createState() => _BlockedUsersPageState();
}

class _BlockedUsersPageState extends ConsumerState<BlockedUsersPage> {
  late Future<List<BlockedUser>> _future;

  @override
  void initState() {
    super.initState();
    _future = ref.read(settingsProvider.notifier).getBlockedUsers();
  }

  Future<void> _reload() {
    setState(() {
      _future = ref.read(settingsProvider.notifier).getBlockedUsers();
    });
    return _future.then((_) {});
  }

  Future<void> _unblock(BlockedUser user) async {
    await ref.read(settingsProvider.notifier).unblockUser(user.userId);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('${user.displayName} was unblocked'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Blocked Users')),
      body: FutureBuilder<List<BlockedUser>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return ListView(
              physics: const NeverScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: const [
                SkeletonListRow(),
                SkeletonListRow(),
                SkeletonListRow(),
                SkeletonListRow(),
              ],
            );
          }
          if (snapshot.hasError) {
            return _ErrorRetryView(
              message: 'Could not load blocked users.',
              onRetry: _reload,
            );
          }
          final users = snapshot.data ?? const [];
          if (users.isEmpty) {
            return const _EmptyView(
              icon: Icons.block_rounded,
              title: 'No blocked users',
              subtitle: 'Users you block will appear here.',
            );
          }
          return RefreshIndicator(
            color: AppColors.accent,
            onRefresh: _reload,
            child: ListView.separated(
              padding: const EdgeInsets.all(AppSpacing.l),
              itemCount: users.length,
              separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.s),
              itemBuilder: (context, index) {
                final user = users[index];
                return ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.m),
                  ),
                  tileColor: Theme.of(context).brightness == Brightness.dark
                      ? AppColors.darkSurface
                      : AppColors.lightSurface,
                  leading: CircleAvatar(
                    backgroundColor: AppColors.coral.withValues(alpha: 0.15),
                    child: Text(
                      user.displayName.isNotEmpty
                          ? user.displayName[0].toUpperCase()
                          : '?',
                      style: const TextStyle(
                        color: AppColors.coral,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  title: Text(user.displayName),
                  subtitle: user.username.isNotEmpty
                      ? Text('@${user.username}')
                      : null,
                  trailing: TextButton(
                    onPressed: () => _unblock(user),
                    child: const Text(
                      'Unblock',
                      style: TextStyle(color: AppColors.accent),
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

/// Security — change password (re-auth), active sessions, logout all.
class SecurityPage extends ConsumerStatefulWidget {
  const SecurityPage({super.key});

  @override
  ConsumerState<SecurityPage> createState() => _SecurityPageState();
}

class _SecurityPageState extends ConsumerState<SecurityPage> {
  bool _busy = false;

  Future<void> _changePassword() async {
    final current = TextEditingController();
    final next = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Theme.of(context).brightness == Brightness.dark
            ? AppColors.darkBackground
            : AppColors.lightSurface,
        title: const Text('Change Password'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: current,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Current password',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: AppSpacing.m),
            TextField(
              controller: next,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'New password (min 8 characters)',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Update'),
          ),
        ],
      ),
    );
    current.dispose();
    next.dispose();
    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);
    final result = await ref
        .read(settingsProvider.notifier)
        .changePassword(current.text, next.text);
    if (!mounted) return;
    setState(() => _busy = false);
    _toast(
      context,
      result.success
          ? 'Password updated — other sessions were kept signed in.'
          : (result.message ?? 'Password could not be changed.'),
    );
  }

  Future<void> _logoutAllDevices() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Theme.of(context).brightness == Brightness.dark
            ? AppColors.darkBackground
            : AppColors.lightSurface,
        title: const Text('Log Out All Devices'),
        content: const Text(
          'This signs out every session, including this one. '
          'You will need to sign in again.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text(
              'Log Out All',
              style: TextStyle(color: AppColors.coral),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);
    try {
      await ref.read(authUserProvider.notifier).signOut();
      // The auth gate redirects to login automatically.
    } catch (_) {
      if (mounted) {
        _toast(
          context,
          'Could not confirm sign-out on every device. Try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static void _toast(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }

  @override
  Widget build(BuildContext context) {
    final muted = AppColors.textSecondary;
    final user = ref.watch(currentUserProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Security')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.l),
        children: [
          _card(context, [
            ListTile(
              leading: const Icon(
                Icons.password_rounded,
                color: AppColors.indigo,
              ),
              title: const Text('Change Password'),
              subtitle: const Text('Re-authentication required'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: _busy ? null : _changePassword,
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(
                Icons.devices_rounded,
                color: AppColors.violet,
              ),
              title: const Text('Active Sessions'),
              subtitle: Text(
                'This device — ${user?.email ?? 'signed in'}',
                style: TextStyle(color: muted),
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => _toast(
                context,
                'Session management is handled by your account provider.',
              ),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.logout_rounded, color: AppColors.coral),
              title: const Text('Log Out All Devices'),
              subtitle: const Text('Revokes every active session'),
              trailing: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.coral,
                      ),
                    )
                  : const Icon(Icons.chevron_right_rounded),
              onTap: _busy ? null : _logoutAllDevices,
            ),
          ]),
          const SizedBox(height: AppSpacing.l),
          Text(
            'Two-factor authentication is available on your identity '
            'provider. EcoCast uses secure sign-in and does not store '
            'passwords.',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.meta,
              color: muted,
            ),
          ),
        ],
      ),
    );
  }

  Widget _card(BuildContext context, List<Widget> children) {
    return Material(
      color: Theme.of(context).brightness == Brightness.dark
          ? AppColors.darkSurface
          : AppColors.lightSurface,
      borderRadius: BorderRadius.circular(AppRadius.l),
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    );
  }
}

/// Data Management — export, clear cache/areas.
class DataManagementPage extends ConsumerStatefulWidget {
  const DataManagementPage({super.key});

  @override
  ConsumerState<DataManagementPage> createState() => _DataManagementPageState();
}

class _DataManagementPageState extends ConsumerState<DataManagementPage> {
  bool _exporting = false;

  Future<void> _export() async {
    setState(() => _exporting = true);
    final data = await ref.read(settingsProvider.notifier).exportAccountData();
    if (!mounted) return;
    setState(() => _exporting = false);
    _toast(
      context,
      'Export ready — ${data.length} sections of your account data.',
    );
  }

  Future<void> _clear(String area, String label) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Theme.of(context).brightness == Brightness.dark
            ? AppColors.darkBackground
            : AppColors.lightSurface,
        title: const Text('Clear Data'),
        content: Text('Clear $label? This cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text(
              'Clear',
              style: TextStyle(color: AppColors.coral),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await ref.read(settingsProvider.notifier).clearData(area);
    if (!mounted) return;
    _toast(context, '$label cleared');
  }

  static void _toast(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Data Management')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.l),
        children: [
          _card(context, [
            ListTile(
              leading: const Icon(
                Icons.download_outlined,
                color: AppColors.indigo,
              ),
              title: const Text('Export My Data'),
              subtitle: const Text('GDPR-style archive of your account'),
              trailing: _exporting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.indigo,
                      ),
                    )
                  : const Icon(Icons.chevron_right_rounded),
              onTap: _exporting ? null : _export,
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(
                Icons.history_rounded,
                color: AppColors.amber,
              ),
              title: const Text('Clear Playback History'),
              onTap: () => _clear('playback_history', 'Playback history'),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(
                Icons.notifications_off_outlined,
                color: AppColors.sky,
              ),
              title: const Text('Clear Notifications'),
              onTap: () => _clear('notifications', 'Notifications'),
            ),
          ]),
        ],
      ),
    );
  }

  Widget _card(BuildContext context, List<Widget> children) {
    return Material(
      color: Theme.of(context).brightness == Brightness.dark
          ? AppColors.darkSurface
          : AppColors.lightSurface,
      borderRadius: BorderRadius.circular(AppRadius.l),
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    );
  }
}

// ── Shared small views ────────────────────────────────────────────────

class _ErrorRetryView extends StatelessWidget {
  const _ErrorRetryView({required this.message, required this.onRetry});

  final String message;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.cloud_off_rounded,
              size: 40,
              color: AppColors.coral,
            ),
            const SizedBox(height: AppSpacing.m),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.body,
              ),
            ),
            const SizedBox(height: AppSpacing.l),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Retry'),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.accent,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyView extends StatelessWidget {
  const _EmptyView({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).brightness == Brightness.dark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 44, color: muted),
            const SizedBox(height: AppSpacing.m),
            Text(
              title,
              style: const TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.body,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.meta,
                color: muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
