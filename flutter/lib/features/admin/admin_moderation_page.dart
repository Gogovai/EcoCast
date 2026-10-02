import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/detail_scaffold.dart';
import '../../core/widgets/skeleton.dart';
import 'admin_data.dart';
import 'admin_provider.dart';

/// Moderation queue: open reports with resolve / remove / dismiss actions.
class AdminModerationPage extends ConsumerWidget {
  const AdminModerationPage({super.key});

  Future<void> _act(
    BuildContext context,
    WidgetRef ref,
    ModerationItem item,
    String action,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(adminRepositoryProvider)
          .resolveReport(item.id, item.kind, action);
      ref.invalidate(adminModerationQueueProvider);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('Report $action')));
    } catch (e) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('Failed: $e')));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final queueAsync = ref.watch(adminModerationQueueProvider);

    return DetailScaffold(
      title: 'Moderation',
      child: RefreshIndicator(
        onRefresh: () => ref.refresh(adminModerationQueueProvider.future),
        child: queueAsync.when(
          loading: () => const Padding(
            padding: EdgeInsets.all(AppSpacing.xl),
            child: Column(
              children: [
                SkeletonBlock(height: 100, radius: AppRadius.l),
                SizedBox(height: 12),
                SkeletonBlock(height: 100, radius: AppRadius.l),
                SizedBox(height: 12),
                SkeletonBlock(height: 100, radius: AppRadius.l),
              ],
            ),
          ),
          error: (_, _) => ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(AppSpacing.xl),
            children: [
              const SizedBox(height: AppSpacing.xl),
              Icon(
                Icons.cloud_off_rounded,
                size: 40,
                color: isDark
                    ? AppColors.darkTextSecondary
                    : AppColors.lightTextSecondary,
              ),
              const SizedBox(height: AppSpacing.m),
              const Center(child: Text('Could not load moderation queue')),
              const SizedBox(height: AppSpacing.m),
              Center(
                child: FilledButton.icon(
                  onPressed: () => ref.invalidate(adminModerationQueueProvider),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Retry'),
                  style: FilledButton.styleFrom(backgroundColor: AppColors.eco),
                ),
              ),
            ],
          ),
          data: (value) => value.isEmpty
              ? ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  children: [
                    const SizedBox(height: AppSpacing.xl),
                    Icon(Icons.shield_rounded, size: 40, color: AppColors.eco),
                    const SizedBox(height: AppSpacing.m),
                    Center(
                      child: Text(
                        'Queue clear — no open reports.',
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: AppTypography.body,
                          color: isDark
                              ? AppColors.darkTextSecondary
                              : AppColors.lightTextSecondary,
                        ),
                      ),
                    ),
                  ],
                )
              : ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  children: [
                    Text(
                      '${value.length} open report(s)',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.titleS,
                        fontWeight: FontWeight.w800,
                        color: isDark
                            ? AppColors.darkTextPrimary
                            : AppColors.lightTextPrimary,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.m),
                    for (final item in value)
                      _ReportCard(
                        item: item,
                        isDark: isDark,
                        onResolve: () => _act(context, ref, item, 'resolve'),
                        onRemove: () => _act(context, ref, item, 'remove'),
                        onDismiss: () => _act(context, ref, item, 'dismiss'),
                      ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _ReportCard extends StatelessWidget {
  const _ReportCard({
    required this.item,
    required this.isDark,
    required this.onResolve,
    required this.onRemove,
    required this.onDismiss,
  });

  final ModerationItem item;
  final bool isDark;
  final VoidCallback onResolve;
  final VoidCallback onRemove;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final text = AppColors.textPrimary;
    final muted = AppColors.textSecondary;
    final isUser = item.kind == 'user';
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.m),
      padding: const EdgeInsets.all(AppSpacing.mPlus),
      decoration: BoxDecoration(
        color: isDark ? Colors.white.withValues(alpha: 0.05) : AppColors.lightSurface,
        borderRadius: BorderRadius.circular(AppRadius.group),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.black.withValues(alpha: 0.05),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isUser ? Icons.person_off_rounded : Icons.chat_bubble_outline_rounded,
                size: 18,
                color: AppColors.coral,
              ),
              const SizedBox(width: AppSpacing.s),
              Expanded(
                child: Text(
                  isUser
                      ? 'Reported user: ${item.reportedName ?? item.reportedUsername ?? 'unknown'}'
                      : 'Reported ${item.contentType ?? 'comment'}',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.body,
                    fontWeight: FontWeight.w800,
                    color: text,
                  ),
                ),
              ),
              Text(
                item.reporterName ?? 'anon',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.micro,
                  color: muted,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s),
          Text(
            item.reason,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.body,
              color: text,
            ),
          ),
          if (item.contentPreview != null && item.contentPreview!.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.s),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppSpacing.m),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.04)
                    : Colors.black.withValues(alpha: 0.03),
                borderRadius: BorderRadius.circular(AppRadius.l),
              ),
              child: Text(
                '“${item.contentPreview}”',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.meta,
                  fontStyle: FontStyle.italic,
                  color: muted,
                ),
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.s),
          Row(
            children: [
              Expanded(
                child: TextButton.icon(
                  onPressed: onDismiss,
                  icon: const Icon(Icons.clear_rounded, size: 16),
                  label: const Text('Dismiss'),
                ),
              ),
              Expanded(
                child: TextButton.icon(
                  onPressed: onResolve,
                  icon: const Icon(Icons.check_rounded, size: 16),
                  label: const Text('Resolve'),
                ),
              ),
              if (!isUser)
                Expanded(
                  child: TextButton.icon(
                    onPressed: onRemove,
                    style: TextButton.styleFrom(foregroundColor: AppColors.coral),
                    icon: const Icon(Icons.delete_rounded, size: 16),
                    label: const Text('Remove'),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
