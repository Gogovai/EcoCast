import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/detail_scaffold.dart';
import '../../../../core/widgets/skeleton.dart';
import '../admin_provider.dart' show adminContentModerationQueueProvider;
import '../../../repositories/moderation_repository.dart';

/// Content Moderation admin page
class ContentModerationAdminPage extends ConsumerStatefulWidget {
  const ContentModerationAdminPage({super.key});

  @override
  ConsumerState<ContentModerationAdminPage> createState() =>
      _ContentModerationAdminPageState();
}

class _ContentModerationAdminPageState
    extends ConsumerState<ContentModerationAdminPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return DetailScaffold(
      title: 'Content Moderation',
      child: Column(
        children: [
          // Stats bar
          FutureBuilder<ModerationStats>(
            future: ref.read(moderationRepositoryProvider).getStats(),
            builder: (context, snapshot) {
              if (!snapshot.hasData) return const SizedBox.shrink();
              final stats = snapshot.data!;
              return Container(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: Row(
                  children: [
                    _StatChip(
                      label: 'Total',
                      value: stats.total.toString(),
                      color: AppColors.info,
                    ),
                    const SizedBox(width: AppSpacing.s),
                    _StatChip(
                      label: 'Pending',
                      value: stats.pendingCount.toString(),
                      color: AppColors.warning,
                    ),
                    const SizedBox(width: AppSpacing.s),
                    _StatChip(
                      label: 'Flagged',
                      value: stats.flaggedCount.toString(),
                      color: AppColors.coral,
                    ),
                    const SizedBox(width: AppSpacing.s),
                    _StatChip(
                      label: 'Review',
                      value: stats.underReviewCount.toString(),
                      color: AppColors.info,
                    ),
                  ],
                ),
              );
            },
          ),

          // Tab bar
          Container(
            color: isDark ? AppColors.surface : Colors.white,
            child: TabBar(
              controller: _tabController,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              labelColor: AppColors.ecoLight,
              unselectedLabelColor: isDark
                  ? AppColors.darkTextSecondary
                  : AppColors.lightTextSecondary,
              labelStyle: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.labelMedium,
                fontWeight: FontWeight.w700,
              ),
              unselectedLabelStyle: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.labelMedium,
                fontWeight: FontWeight.w600,
              ),
              indicatorColor: AppColors.ecoLight,
              indicatorWeight: 3,
              indicatorSize: TabBarIndicatorSize.label,
              dividerColor: Colors.transparent,
              tabs: const [
                Tab(text: 'All'),
                Tab(text: 'Podcasts'),
                Tab(text: 'Episodes'),
                Tab(text: 'Live Rooms'),
              ],
            ),
          ),

          // Tab views
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _ContentModerationList(typeFilter: null),
                _ContentModerationList(
                  typeFilter: ModerationContentType.podcast,
                ),
                _ContentModerationList(
                  typeFilter: ModerationContentType.episode,
                ),
                _ContentModerationList(
                  typeFilter: ModerationContentType.liveRoom,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatChip extends StatelessWidget {
  const _StatChip({
    required this.label,
    required this.value,
    required this.color,
  });
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.m),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(AppRadius.l),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.titleS,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.meta,
                color: isDark
                    ? AppColors.darkTextSecondary
                    : AppColors.lightTextSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ContentModerationList extends ConsumerWidget {
  const _ContentModerationList({required this.typeFilter});
  final ModerationContentType? typeFilter;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final queueFuture = ref.watch(adminContentModerationQueueProvider.future);

    return FutureBuilder<List<ModerationItem>>(
      future: queueFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return _buildSkeleton(isDark);
        }
        if (snapshot.hasError) {
          return _buildError(isDark, ref);
        }

        final items = (snapshot.data ?? [])
            .where(
              (item) => typeFilter == null || item.contentType == typeFilter,
            )
            .toList();
        if (items.isEmpty) {
          return _buildEmpty(isDark, 'No items in queue');
        }

        return ListView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          children: [
            Text(
              '${items.length} item(s)',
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
            for (final item in items)
              _ModerationItemCard(item: item, isDark: isDark),
          ],
        );
      },
    );
  }

  Widget _buildSkeleton(bool isDark) => ListView(
    padding: const EdgeInsets.all(AppSpacing.xl),
    physics: const AlwaysScrollableScrollPhysics(),
    children: [
      _StatChip(label: 'Total', value: '—', color: AppColors.info),
      const SizedBox(height: AppSpacing.m),
      for (var i = 0; i < 3; i++)
        const Padding(
          padding: EdgeInsets.only(bottom: AppSpacing.m),
          child: SkeletonBlock(height: 200, radius: AppRadius.group),
        ),
    ],
  );

  Widget _buildError(bool isDark, WidgetRef ref) => ListView(
    physics: const AlwaysScrollableScrollPhysics(),
    padding: const EdgeInsets.all(AppSpacing.xl),
    children: [
      const SizedBox(height: AppSpacing.xl),
      Icon(Icons.cloud_off_rounded, size: 40, color: AppColors.ecoLight),
      const SizedBox(height: AppSpacing.m),
      Center(
        child: Text(
          'Could not load moderation queue',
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
  );

  Widget _buildEmpty(bool isDark, String message) => ListView(
    physics: const AlwaysScrollableScrollPhysics(),
    padding: const EdgeInsets.all(AppSpacing.xl),
    children: [
      const SizedBox(height: AppSpacing.xl),
      Icon(Icons.check_circle_rounded, size: 40, color: AppColors.success),
      const SizedBox(height: AppSpacing.m),
      Center(
        child: Text(
          message,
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
  );
}

class _ModerationItemCard extends ConsumerWidget {
  const _ModerationItemCard({required this.item, required this.isDark});
  final ModerationItem item;
  final bool isDark;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = AppColors.textPrimary;
    final muted = AppColors.textSecondary;

    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.m),
      padding: const EdgeInsets.all(AppSpacing.mPlus),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.05)
            : AppColors.lightSurface,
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
              _ContentTypeIcon(type: item.contentType),
              const SizedBox(width: AppSpacing.s),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          item.title,
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: AppTypography.body,
                            fontWeight: FontWeight.w800,
                            color: text,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.s),
                        _ModerationStatusChip(status: item.status),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${item.contentType.name} • ${item.creatorId.substring(0, 8)}…',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.meta,
                        color: muted,
                      ),
                    ),
                  ],
                ),
              ),
              _PriorityChip(priority: item.priority),
            ],
          ),
          const SizedBox(height: AppSpacing.s),
          if (item.autoScreeningStatus == AutoScreeningStatus.flagged) ...[
            Container(
              padding: const EdgeInsets.all(AppSpacing.s),
              decoration: BoxDecoration(
                color: AppColors.warning.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(AppRadius.l),
                border: Border.all(
                  color: AppColors.warning.withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.warning_rounded,
                    size: 16,
                    color: AppColors.warning,
                  ),
                  const SizedBox(width: AppSpacing.s),
                  Expanded(
                    child: Text(
                      'Auto-screening flagged this content',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.meta,
                        fontWeight: FontWeight.w600,
                        color: AppColors.warning,
                      ),
                    ),
                  ),
                  if (item.autoScreeningResults != null)
                    TextButton(
                      onPressed: () => _showAutoScreeningDetails(context, item),
                      child: Text(
                        'Details',
                        style: TextStyle(color: AppColors.warning),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.s),
          ],
          if (item.autoScreeningResults != null &&
              item.autoScreeningResults!['details'] != null) ...[
            Container(
              padding: const EdgeInsets.all(AppSpacing.s),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.04)
                    : Colors.black.withValues(alpha: 0.03),
                borderRadius: BorderRadius.circular(AppRadius.l),
              ),
              child: Text(
                item.autoScreeningResults!['details'] as String? ??
                    'No details',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.meta,
                  fontStyle: FontStyle.italic,
                  color: muted,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.s),
          ],
          Row(
            children: [
              if (item.status == ModerationStatus.pending ||
                  item.status == ModerationStatus.underReview) ...[
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => _claimAndApprove(ref, item),
                    icon: const Icon(Icons.check_rounded, size: 16),
                    label: const Text('Approve'),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.success,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.s),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _reject(ref, item),
                    icon: const Icon(Icons.close_rounded, size: 16),
                    label: const Text('Reject'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.coral,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.s),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _requireChanges(ref, item),
                    icon: const Icon(Icons.edit_rounded, size: 16),
                    label: const Text('Changes'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.warning,
                    ),
                  ),
                ),
              ] else if (item.status == ModerationStatus.underReview &&
                  item.assignedTo != null) ...[
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _unclaim(ref, item),
                    icon: const Icon(Icons.assignment_return_rounded, size: 16),
                    label: const Text('Unclaim'),
                  ),
                ),
              ],
              const SizedBox(width: AppSpacing.s),
              OutlinedButton.icon(
                onPressed: () => _viewDetails(context, item),
                icon: const Icon(Icons.open_in_new_rounded, size: 16),
                label: const Text('Details'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _claimAndApprove(WidgetRef ref, ModerationItem item) async {
    try {
      await ref
          .read(moderationRepositoryProvider)
          .claimItem(item.queueId, 'admin');
      await ref
          .read(moderationRepositoryProvider)
          .decideItem(
            queueId: item.queueId,
            decision: ModerationDecision.approve,
            reason: 'Approved by admin',
            reviewedBy: 'admin',
          );
      ref.invalidate(adminContentModerationQueueProvider);
    } catch (e) {
      if (ref.context.mounted) {
        ScaffoldMessenger.of(
          ref.context,
        ).showSnackBar(SnackBar(content: Text('Failed: $e')));
      }
    }
  }

  Future<void> _reject(WidgetRef ref, ModerationItem item) async {
    final reason = await _showReasonDialog(ref.context);
    if (reason == null || reason.isEmpty) return;

    try {
      await ref
          .read(moderationRepositoryProvider)
          .claimItem(item.queueId, 'admin');
      await ref
          .read(moderationRepositoryProvider)
          .decideItem(
            queueId: item.queueId,
            decision: ModerationDecision.reject,
            reason: reason,
            reviewedBy: 'admin',
          );
      ref.invalidate(adminContentModerationQueueProvider);
    } catch (e) {
      if (ref.context.mounted) {
        ScaffoldMessenger.of(
          ref.context,
        ).showSnackBar(SnackBar(content: Text('Failed: $e')));
      }
    }
  }

  Future<void> _requireChanges(WidgetRef ref, ModerationItem item) async {
    final reason = await _showReasonDialog(ref.context);
    if (reason == null || reason.isEmpty) return;

    try {
      await ref
          .read(moderationRepositoryProvider)
          .claimItem(item.queueId, 'admin');
      await ref
          .read(moderationRepositoryProvider)
          .decideItem(
            queueId: item.queueId,
            decision: ModerationDecision.requireChanges,
            reason: reason,
            reviewedBy: 'admin',
          );
      ref.invalidate(adminContentModerationQueueProvider);
    } catch (e) {
      if (ref.context.mounted) {
        ScaffoldMessenger.of(
          ref.context,
        ).showSnackBar(SnackBar(content: Text('Failed: $e')));
      }
    }
  }

  Future<void> _unclaim(WidgetRef ref, ModerationItem item) async {
    try {
      // Reset to pending
      await ref
          .read(moderationRepositoryProvider)
          .updateAutoScreening(
            queueId: item.queueId,
            status: item.autoScreeningStatus,
            results: item.autoScreeningResults,
          );
      ref.invalidate(adminContentModerationQueueProvider);
    } catch (e) {
      if (ref.context.mounted) {
        ScaffoldMessenger.of(
          ref.context,
        ).showSnackBar(SnackBar(content: Text('Failed: $e')));
      }
    }
  }

  Future<void> _viewDetails(BuildContext context, ModerationItem item) async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _ModerationDetailSheet(item: item),
    );
  }

  Future<void> _showAutoScreeningDetails(
    BuildContext context,
    ModerationItem item,
  ) async {
    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Auto-Screening Results'),
        content: SingleChildScrollView(
          child: Text(
            item.autoScreeningResults.toString(),
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<String?> _showReasonDialog(BuildContext context) async {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reason'),
        content: TextField(
          controller: controller,
          maxLines: 3,
          decoration: const InputDecoration(hintText: 'Enter reason...'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('Submit'),
          ),
        ],
      ),
    );
  }
}

class _ContentTypeIcon extends StatelessWidget {
  const _ContentTypeIcon({required this.type});
  final ModerationContentType type;

  @override
  Widget build(BuildContext context) {
    final (icon, color) = switch (type) {
      ModerationContentType.podcast => (Icons.mic_rounded, AppColors.indigo),
      ModerationContentType.episode => (
        Icons.play_circle_rounded,
        AppColors.success,
      ),
      ModerationContentType.liveRoom => (Icons.mic_rounded, AppColors.coral),
    };
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(AppRadius.l),
      ),
      child: Icon(icon, color: color, size: 18),
    );
  }
}

class _ModerationStatusChip extends StatelessWidget {
  const _ModerationStatusChip({required this.status});
  final ModerationStatus status;

  @override
  Widget build(BuildContext context) {
    final (color, label) = switch (status) {
      ModerationStatus.pending => (AppColors.warning, 'Pending'),
      ModerationStatus.autoApproved => (AppColors.success, 'Auto-approved'),
      ModerationStatus.underReview => (AppColors.info, 'Under Review'),
      ModerationStatus.approved => (AppColors.success, 'Approved'),
      ModerationStatus.rejected => (AppColors.coral, 'Rejected'),
      ModerationStatus.requiresChanges => (
        AppColors.warning,
        'Changes Required',
      ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s,
        vertical: AppSpacing.xxs,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(AppRadius.badge),
        border: Border.all(color: color.withValues(alpha: 0.3)),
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

class _PriorityChip extends StatelessWidget {
  const _PriorityChip({required this.priority});
  final ModerationPriority priority;

  @override
  Widget build(BuildContext context) {
    final (color, label) = switch (priority) {
      ModerationPriority.low => (AppColors.textTertiary, 'Low'),
      ModerationPriority.normal => (AppColors.info, 'Normal'),
      ModerationPriority.high => (AppColors.warning, 'High'),
      ModerationPriority.urgent => (AppColors.coral, 'Urgent'),
    };

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s,
        vertical: AppSpacing.xxs,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(AppRadius.badge),
        border: Border.all(color: color.withValues(alpha: 0.3)),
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

class _ModerationDetailSheet extends StatelessWidget {
  const _ModerationDetailSheet({required this.item});
  final ModerationItem item;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      decoration: BoxDecoration(
        color: isDark ? AppColors.surface : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      padding: EdgeInsets.only(
        left: AppSpacing.xl,
        right: AppSpacing.xl,
        top: AppSpacing.xl,
        bottom: MediaQuery.of(context).viewInsets.bottom + AppSpacing.xl,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.25)
                      : Colors.black.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.l),
            Text(
              'Moderation Details',
              style: TextStyle(
                fontFamily: 'Plus Jakarta Sans',
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: AppSpacing.l),
            _DetailRow('Queue ID', item.queueId),
            _DetailRow('Content Type', item.contentType.name),
            _DetailRow('Content ID', item.contentId),
            _DetailRow('Creator ID', item.creatorId),
            _DetailRow('Title', item.title),
            _DetailRow('Status', item.status.name),
            _DetailRow('Priority', item.priority.name),
            _DetailRow('Auto-Screening', item.autoScreeningStatus.name),
            _DetailRow('Submitted', item.submittedAt.toString()),
            if (item.autoScreenedAt != null)
              _DetailRow('Auto-Screened', item.autoScreenedAt.toString()),
            if (item.reviewedAt != null)
              _DetailRow('Reviewed', item.reviewedAt.toString()),
            if (item.reviewedBy != null)
              _DetailRow('Reviewed By', item.reviewedBy!),
            if (item.decision != null)
              _DetailRow('Decision', item.decision!.name),
            if (item.decisionReason != null)
              _DetailRow('Reason', item.decisionReason!),
            const SizedBox(height: AppSpacing.l),
            Text(
              'Submission Data',
              style: TextStyle(
                fontFamily: 'Plus Jakarta Sans',
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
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
                item.submissionData.toString(),
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Close'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.s),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 140,
            child: Text(
              label,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: isDark
                    ? AppColors.textTertiary
                    : AppColors.textSecondary,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 13,
                color: AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
