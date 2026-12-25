import 'package:ecocast/core/widgets/creator_check.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import 'admin_page_frame.dart';
import '../../core/widgets/skeleton.dart';
import 'admin_data.dart';
import 'admin_provider.dart';

/// User management: search, role changes, suspensions, verification review.
class AdminUsersPage extends ConsumerStatefulWidget {
  const AdminUsersPage({super.key});

  @override
  ConsumerState<AdminUsersPage> createState() => _AdminUsersPageState();
}

class _AdminUsersPageState extends ConsumerState<AdminUsersPage> {
  final TextEditingController _search = TextEditingController();
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      setState(
        () {},
      ); // re-read _search.text so build watches the new query key
      ref.invalidate(adminUsersProvider(value.trim()));
    });
  }

  Future<void> _run(String query, Future<void> Function() action) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await action();
      ref.invalidate(adminUsersProvider(query.trim()));
      // Approve/reject verification also mutates the queue — refresh it.
      ref.invalidate(adminVerificationQueueProvider);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Updated')));
    } catch (e) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Something went wrong. Please try again.')),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final query = _search.text.trim();
    final usersAsync = ref.watch(adminUsersProvider(query));
    final verificationAsync = ref.watch(adminVerificationQueueProvider);

    return AdminPageFrame(
      title: 'Users',
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        children: [
          TextField(
            controller: _search,
            onChanged: _onChanged,
            decoration: InputDecoration(
              hintText: 'Search by email, username or name…',
              prefixIcon: const Icon(Icons.search_rounded, size: 20),
              isDense: true,
              filled: true,
              fillColor: isDark
                  ? Colors.white.withValues(alpha: 0.06)
                  : AppColors.lightSurface,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppRadius.l),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.l),
          Text(
            'Verification requests',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.titleS,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: AppSpacing.m),
          verificationAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpacing.m),
              child: Column(
                children: [
                  SkeletonListRow(),
                  SkeletonListRow(),
                  SkeletonListRow(),
                ],
              ),
            ),
            error: (_, _) => _InlineError(
              isDark: isDark,
              onRetry: () => ref.invalidate(adminVerificationQueueProvider),
            ),
            data: (value) => value.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: AppSpacing.s),
                    child: Text(
                      'No pending verification requests.',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.body,
                        color: isDark
                            ? AppColors.darkTextSecondary
                            : AppColors.lightTextSecondary,
                      ),
                    ),
                  )
                : Column(
                    children: [
                      for (final u in value)
                        _VerificationCard(
                          user: u,
                          isDark: isDark,
                          onApprove: () => _run(
                            '',
                            () => ref
                                .read(adminRepositoryProvider)
                                .reviewVerification(u.id, approve: true),
                          ),
                          onReject: () => _run(
                            '',
                            () => ref
                                .read(adminRepositoryProvider)
                                .reviewVerification(u.id, approve: false),
                          ),
                        ),
                    ],
                  ),
          ),
          const SizedBox(height: AppSpacing.xl),
          Text(
            'All users',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.titleS,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: AppSpacing.m),
          usersAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpacing.m),
              child: Center(child: SkeletonBusy()),
            ),
            error: (_, _) => _InlineError(
              isDark: isDark,
              onRetry: () => ref.invalidate(adminUsersProvider(query)),
            ),
            data: (value) => value.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: AppSpacing.s),
                    child: Text(
                      'No users match.',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.body,
                        color: isDark
                            ? AppColors.darkTextSecondary
                            : AppColors.lightTextSecondary,
                      ),
                    ),
                  )
                : Column(
                    children: [
                      for (final u in value)
                        _UserCard(
                          user: u,
                          isDark: isDark,
                          onPromote: () => _run(
                            query,
                            () => ref
                                .read(adminRepositoryProvider)
                                .setUserRole(
                                  u.id,
                                  u.role == 'creator' ? 'listener' : 'creator',
                                ),
                          ),
                          onSuspend: () => _run(
                            query,
                            () => ref
                                .read(adminRepositoryProvider)
                                .setUserStatus(
                                  u.id,
                                  u.status == 'active' ? 'suspended' : 'active',
                                ),
                          ),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _InlineError extends StatelessWidget {
  const _InlineError({required this.isDark, required this.onRetry});
  final bool isDark;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.m),
      child: Row(
        children: [
          Icon(
            Icons.cloud_off_rounded,
            size: 18,
            color: AppColors.textSecondary,
          ),
          const SizedBox(width: AppSpacing.s),
          const Expanded(child: Text('Could not load')),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}

class _UserCard extends StatelessWidget {
  const _UserCard({
    required this.user,
    required this.isDark,
    required this.onPromote,
    required this.onSuspend,
  });

  final AdminUser user;
  final bool isDark;
  final VoidCallback onPromote;
  final VoidCallback onSuspend;

  @override
  Widget build(BuildContext context) {
    final text = AppColors.textPrimary;
    final muted = AppColors.textSecondary;
    final suspended = user.status != 'active';
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.s),
      padding: const EdgeInsets.all(AppSpacing.mPlus),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.05)
            : AppColors.lightSurface,
        borderRadius: BorderRadius.circular(AppRadius.l),
        border: Border.all(
          color: suspended
              ? AppColors.coral.withValues(alpha: 0.5)
              : isDark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.black.withValues(alpha: 0.05),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      user.displayName,
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.bodyL,
                        fontWeight: FontWeight.w800,
                        color: text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      user.email,
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.meta,
                        color: muted,
                      ),
                    ),
                  ],
                ),
              ),
              _Chip(
                label: user.role,
                color: user.role == 'creator'
                    ? AppColors.eco
                    : AppColors.indigo,
                isDark: isDark,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s),
          Wrap(
            spacing: AppSpacing.s,
            runSpacing: AppSpacing.s,
            children: [
              if (user.isVerified) CreatorCheck(user.id, size: 20),
              if (user.isAdmin)
                _Chip(
                  label: user.adminTier!,
                  color: AppColors.violet,
                  isDark: isDark,
                ),
              _Chip(
                label: suspended ? user.status : 'Active',
                color: suspended ? AppColors.coral : AppColors.eco,
                isDark: isDark,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s),
          AdminActionGroup(
            children: [
              TextButton.icon(
                onPressed: onPromote,
                icon: const Icon(Icons.swap_horiz_rounded, size: 16),
                label: Text(
                  user.role == 'creator' ? 'Make listener' : 'Make creator',
                ),
              ),
              TextButton.icon(
                onPressed: onSuspend,
                style: TextButton.styleFrom(
                  foregroundColor: suspended ? AppColors.eco : AppColors.coral,
                ),
                icon: Icon(
                  suspended
                      ? Icons.restore_rounded
                      : Icons.pause_circle_outline_rounded,
                  size: 16,
                ),
                label: Text(suspended ? 'Restore' : 'Suspend'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _VerificationCard extends StatelessWidget {
  const _VerificationCard({
    required this.user,
    required this.isDark,
    required this.onApprove,
    required this.onReject,
  });

  final AdminUser user;
  final bool isDark;
  final VoidCallback onApprove;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    final text = AppColors.textPrimary;
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.s),
      padding: const EdgeInsets.all(AppSpacing.mPlus),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.05)
            : AppColors.lightSurface,
        borderRadius: BorderRadius.circular(AppRadius.l),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  user.displayName,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.bodyL,
                    fontWeight: FontWeight.w800,
                    color: text,
                  ),
                ),
                Text(
                  user.email,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.meta,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: onReject,
            tooltip: 'Reject',
            icon: Icon(Icons.close_rounded, color: AppColors.coral),
          ),
          IconButton(
            onPressed: onApprove,
            tooltip: 'Approve',
            icon: Icon(Icons.check_rounded, color: AppColors.eco),
          ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.color, required this.isDark});
  final String label;
  final Color color;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.2 : 0.12),
        borderRadius: BorderRadius.circular(AppRadius.circle),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: AppTypography.micro,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}
