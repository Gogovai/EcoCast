import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/detail_scaffold.dart';
import '../../../../core/widgets/skeleton.dart';
import '../admin_provider.dart' show adminDmcaNoticesProvider;
import '../../../repositories/dmca_repository.dart';

/// DMCA Notices admin page
class DMCAAdminPage extends ConsumerStatefulWidget {
  const DMCAAdminPage({super.key});

  @override
  ConsumerState<DMCAAdminPage> createState() => _DMCAAdminPageState();
}

class _DMCAAdminPageState extends ConsumerState<DMCAAdminPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  DmcaStatus? _statusFilter;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 6, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final noticesFuture = ref.watch(adminDmcaNoticesProvider.future);

    return DetailScaffold(
      title: 'DMCA Notices',
      child: Column(
        children: [
          // Status filter chips
          Container(
            height: 56,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _FilterChip(
                  label: 'All',
                  selected: _statusFilter == null,
                  onTap: () => setState(() => _statusFilter = null),
                ),
                const SizedBox(width: AppSpacing.s),
                for (final status in DmcaStatus.values)
                  Padding(
                    padding: const EdgeInsets.only(right: AppSpacing.s),
                    child: _FilterChip(
                      label: _formatStatus(status),
                      selected: _statusFilter == status,
                      onTap: () => setState(() => _statusFilter = status),
                    ),
                  ),
              ],
            ),
          ),

          // Notices list
          Expanded(
            child: FutureBuilder<List<DmcaNotice>>(
              future: noticesFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return _buildSkeleton(isDark);
                }
                if (snapshot.hasError) {
                  return _buildError(isDark, ref);
                }

                final notices = (snapshot.data ?? [])
                    .where(
                      (notice) =>
                          _statusFilter == null ||
                          notice.status == _statusFilter,
                    )
                    .toList();
                if (notices.isEmpty) {
                  return _buildEmpty(isDark, 'No DMCA notices');
                }

                return ListView(
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  children: [
                    Text(
                      '${notices.length} notice(s)',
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
                    for (final notice in notices)
                      _DMCACard(notice: notice, isDark: isDark),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSkeleton(bool isDark) => ListView(
    padding: const EdgeInsets.all(AppSpacing.xl),
    physics: const AlwaysScrollableScrollPhysics(),
    children: [
      const SizedBox(height: 56), // Filter bar space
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
          'Could not load DMCA notices',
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
      Icon(Icons.shield_rounded, size: 40, color: AppColors.ecoLight),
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

  String _formatStatus(DmcaStatus status) {
    return switch (status) {
      DmcaStatus.received => 'Received',
      DmcaStatus.underReview => 'Under Review',
      DmcaStatus.actionTaken => 'Action Taken',
      DmcaStatus.counterNotified => 'Counter-notified',
      DmcaStatus.restored => 'Restored',
      DmcaStatus.closed => 'Closed',
    };
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return FilterChip(
      label: Text(
        label,
        style: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: AppTypography.labelMedium,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
        ),
      ),
      selected: selected,
      onSelected: (_) => onTap(),
      backgroundColor: isDark
          ? Colors.white.withValues(alpha: 0.05)
          : AppColors.lightSurface,
      selectedColor: AppColors.eco.withValues(alpha: 0.15),
      checkmarkColor: AppColors.ecoLight,
      labelStyle: TextStyle(
        color: selected
            ? AppColors.ecoLight
            : (isDark
                  ? AppColors.darkTextSecondary
                  : AppColors.lightTextSecondary),
      ),
      side: BorderSide(
        color: selected
            ? AppColors.ecoLight
            : (isDark
                  ? Colors.white.withValues(alpha: 0.1)
                  : Colors.black.withValues(alpha: 0.05)),
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.badge),
      ),
    );
  }
}

class _DMCACard extends ConsumerWidget {
  const _DMCACard({required this.notice, required this.isDark});
  final DmcaNotice notice;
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
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.copyright_rounded,
                          size: 18,
                          color: AppColors.coral,
                        ),
                        const SizedBox(width: AppSpacing.s),
                        Text(
                          'DMCA Notice',
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: AppTypography.body,
                            fontWeight: FontWeight.w800,
                            color: text,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'From: ${notice.claimantName} (${notice.claimantEmail})',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.meta,
                        color: muted,
                      ),
                    ),
                  ],
                ),
              ),
              _DMCAStatusChip(status: notice.status),
            ],
          ),
          const SizedBox(height: AppSpacing.s),
          Text(
            notice.infringedWorkDescription,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.body,
              color: text,
            ),
          ),
          if (notice.infringingMaterialUrls.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.s),
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: notice.infringingMaterialUrls
                  .map(
                    (url) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.s,
                        vertical: AppSpacing.xxs,
                      ),
                      decoration: BoxDecoration(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.04)
                            : Colors.black.withValues(alpha: 0.03),
                        borderRadius: BorderRadius.circular(AppRadius.badge),
                      ),
                      child: Text(
                        url.length > 40 ? '${url.substring(0, 40)}…' : url,
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: AppTypography.micro,
                          color: muted,
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ],
          const SizedBox(height: AppSpacing.s),
          _DMCAActions(notice: notice),
        ],
      ),
    );
  }
}

class _DMCAStatusChip extends StatelessWidget {
  const _DMCAStatusChip({required this.status});
  final DmcaStatus status;

  @override
  Widget build(BuildContext context) {
    final (color, label) = switch (status) {
      DmcaStatus.received => (AppColors.warning, 'Received'),
      DmcaStatus.underReview => (AppColors.info, 'Under Review'),
      DmcaStatus.actionTaken => (AppColors.success, 'Action Taken'),
      DmcaStatus.counterNotified => (AppColors.info, 'Counter-notified'),
      DmcaStatus.restored => (AppColors.success, 'Restored'),
      DmcaStatus.closed => (AppColors.textTertiary, 'Closed'),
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

class _DMCAActions extends ConsumerWidget {
  const _DMCAActions({required this.notice});
  final DmcaNotice notice;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Wrap(
      spacing: AppSpacing.s,
      runSpacing: AppSpacing.s,
      children: [
        if (notice.status == DmcaStatus.received ||
            notice.status == DmcaStatus.underReview) ...[
          OutlinedButton.icon(
            onPressed: () => _updateStatus(ref, notice, DmcaStatus.underReview),
            icon: const Icon(Icons.visibility_rounded, size: 16),
            label: const Text('Review'),
          ),
          FilledButton.icon(
            onPressed: () => _takeAction(ref, notice),
            icon: const Icon(Icons.gavel_rounded, size: 16),
            label: const Text('Take Action'),
            style: FilledButton.styleFrom(backgroundColor: AppColors.coral),
          ),
        ],
        if (notice.status == DmcaStatus.counterNotified) ...[
          OutlinedButton.icon(
            onPressed: () => _restoreContent(ref, notice),
            icon: const Icon(Icons.restore_rounded, size: 16),
            label: const Text('Restore Content'),
            style: OutlinedButton.styleFrom(foregroundColor: AppColors.warning),
          ),
          FilledButton.icon(
            onPressed: () => _closeNotice(ref, notice),
            icon: const Icon(Icons.close_rounded, size: 16),
            label: const Text('Close'),
          ),
        ],
        if (notice.status == DmcaStatus.actionTaken) ...[
          OutlinedButton.icon(
            onPressed: () => _closeNotice(ref, notice),
            icon: const Icon(Icons.check_rounded, size: 16),
            label: const Text('Close'),
          ),
        ],
        OutlinedButton.icon(
          onPressed: () => _viewDetails(context, notice),
          icon: const Icon(Icons.open_in_new_rounded, size: 16),
          label: const Text('View Details'),
        ),
      ],
    );
  }

  Future<void> _updateStatus(
    WidgetRef ref,
    DmcaNotice notice,
    DmcaStatus status,
  ) async {
    try {
      await ref
          .read(dmcaRepositoryProvider)
          .updateNotice(
            noticeId: notice.noticeId,
            status: status,
            processedBy: 'admin',
          );
      ref.invalidate(adminDmcaNoticesProvider);
    } catch (e) {
      if (ref.context.mounted) {
        ScaffoldMessenger.of(
          ref.context,
        ).showSnackBar(SnackBar(content: Text('Failed: $e')));
      }
    }
  }

  Future<void> _takeAction(WidgetRef ref, DmcaNotice notice) async {
    final reason = await _showActionDialog(ref.context);
    if (reason == null || reason.isEmpty) return;

    try {
      await ref
          .read(dmcaRepositoryProvider)
          .updateNotice(
            noticeId: notice.noticeId,
            status: DmcaStatus.actionTaken,
            actionTaken: reason,
            processedBy: 'admin',
          );
      ref.invalidate(adminDmcaNoticesProvider);
    } catch (e) {
      if (ref.context.mounted) {
        ScaffoldMessenger.of(
          ref.context,
        ).showSnackBar(SnackBar(content: Text('Failed: $e')));
      }
    }
  }

  Future<void> _restoreContent(WidgetRef ref, DmcaNotice notice) async {
    final confirmed = await showDialog<bool>(
      context: ref.context,
      builder: (context) => AlertDialog(
        title: const Text('Restore Content?'),
        content: const Text(
          'This will restore the content that was removed. The claimant has 10-14 business days to file a lawsuit.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Restore'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      await ref
          .read(dmcaRepositoryProvider)
          .restoreContent(noticeId: notice.noticeId, restoredBy: 'admin');
      ref.invalidate(adminDmcaNoticesProvider);
    } catch (e) {
      if (ref.context.mounted) {
        ScaffoldMessenger.of(
          ref.context,
        ).showSnackBar(SnackBar(content: Text('Failed: $e')));
      }
    }
  }

  Future<void> _closeNotice(WidgetRef ref, DmcaNotice notice) async {
    try {
      await ref
          .read(dmcaRepositoryProvider)
          .updateNotice(
            noticeId: notice.noticeId,
            status: DmcaStatus.closed,
            processedBy: 'admin',
          );
      ref.invalidate(adminDmcaNoticesProvider);
    } catch (e) {
      if (ref.context.mounted) {
        ScaffoldMessenger.of(
          ref.context,
        ).showSnackBar(SnackBar(content: Text('Failed: $e')));
      }
    }
  }

  Future<void> _viewDetails(BuildContext context, DmcaNotice notice) async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _DMCADetailSheet(notice: notice),
    );
  }

  Future<String?> _showActionDialog(BuildContext context) async {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Action Taken'),
        content: TextField(
          controller: controller,
          maxLines: 3,
          decoration: const InputDecoration(
            hintText:
                'Describe action taken (e.g., removed episode, muted track, disabled account)',
          ),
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

class _DMCADetailSheet extends StatelessWidget {
  const _DMCADetailSheet({required this.notice});
  final DmcaNotice notice;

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
              'DMCA Notice Details',
              style: TextStyle(
                fontFamily: 'Plus Jakarta Sans',
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: AppSpacing.l),
            _DetailRow('Notice ID', notice.noticeId),
            _DetailRow('Status', notice.status.name),
            _DetailRow(
              'Claimant',
              '${notice.claimantName} (${notice.claimantEmail})',
            ),
            _DetailRow('Received', notice.receivedAt.toString()),
            if (notice.processedAt != null)
              _DetailRow('Processed', notice.processedAt.toString()),
            _DetailRow('Infringed Work', notice.infringedWorkDescription),
            _DetailRow(
              'Infringing URLs',
              notice.infringingMaterialUrls.join(', '),
            ),
            _DetailRow(
              'Good Faith Belief',
              notice.goodFaithBelief ? 'Yes' : 'No',
            ),
            _DetailRow(
              'Accuracy Statement',
              notice.accuracyStatement ? 'Yes' : 'No',
            ),
            _DetailRow(
              'Perjury Statement',
              notice.perjuryStatement ? 'Yes' : 'No',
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
