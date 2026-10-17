import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/detail_scaffold.dart';
import '../../../core/widgets/skeleton.dart';
import '../../repositories/moderation_repository.dart' as moderation;
import 'admin_provider.dart';
import 'dmca/dmca_admin_page.dart';
import 'moderation/content_moderation_admin_page.dart';
import 'creator_applications/creator_applications_admin_page.dart';

/// Main admin moderation hub with tabs for different moderation queues.
class AdminModerationHub extends ConsumerStatefulWidget {
  const AdminModerationHub({super.key});

  @override
  ConsumerState<AdminModerationHub> createState() => _AdminModerationHubState();
}

class _AdminModerationHubState extends ConsumerState<AdminModerationHub>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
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
      title: 'Moderation Hub',
      child: Column(
        children: [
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
                Tab(text: 'Content Reports'),
                Tab(text: 'DMCA Notices'),
                Tab(text: 'Creator Applications'),
                Tab(text: 'Content Moderation'),
                Tab(text: 'Legal Acceptances'),
              ],
            ),
          ),

          // Tab views
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: const [
                _ContentReportsTab(),
                _DMCAAdminTab(),
                _CreatorApplicationsTab(),
                _ContentModerationTab(),
                _LegalAcceptancesTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// ──────────────────────────────────────────────────────────────────────────────
/// TAB 1: Content Reports (Listener-reported content)
/// ──────────────────────────────────────────────────────────────────────────────

class _ContentReportsTab extends ConsumerWidget {
  const _ContentReportsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final queueAsync = ref.watch(adminContentModerationQueueProvider);

    return RefreshIndicator(
      onRefresh: () => ref.refresh(adminContentModerationQueueProvider.future),
      child: queueAsync.when(
        loading: () => _buildSkeleton(isDark),
        error: (_, _) => _buildError(isDark, ref),
        data: (items) => items.isEmpty
            ? _buildEmpty(isDark, 'No content reports')
            : ListView(
                padding: const EdgeInsets.all(AppSpacing.xl),
                children: [
                  _buildHeader(isDark, '${items.length} reports'),
                  const SizedBox(height: AppSpacing.m),
                  for (final item in items)
                    _ReportCard(item: item, isDark: isDark),
                ],
              ),
      ),
    );
  }

  Widget _buildSkeleton(bool isDark) => ListView(
    padding: const EdgeInsets.all(AppSpacing.xl),
    physics: const AlwaysScrollableScrollPhysics(),
    children: [
      _buildHeader(isDark, 'Loading…'),
      const SizedBox(height: AppSpacing.m),
      for (var i = 0; i < 3; i++)
        const Padding(
          padding: EdgeInsets.only(bottom: AppSpacing.m),
          child: SkeletonBlock(height: 180, radius: AppRadius.group),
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
          'Could not load reports',
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.body,
            color: isDark
                ? AppColors.darkTextSecondary
                : AppColors.lightTextSecondary,
          ),
        ),
      ),
      const SizedBox(height: AppSpacing.m),
      Center(
        child: FilledButton.icon(
          onPressed: () => ref.invalidate(adminContentModerationQueueProvider),
          icon: const Icon(Icons.refresh_rounded, size: 18),
          label: const Text('Retry'),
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

  Widget _buildHeader(bool isDark, String subtitle) => Text(
    subtitle,
    style: TextStyle(
      fontFamily: AppTypography.fontFamily,
      fontSize: AppTypography.titleS,
      fontWeight: FontWeight.w800,
      color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
    ),
  );
}

class _ReportCard extends ConsumerWidget {
  const _ReportCard({required this.item, required this.isDark});
  final moderation.ModerationItem item;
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
              Icon(Icons.report_rounded, size: 18, color: AppColors.coral),
              const SizedBox(width: AppSpacing.s),
              Expanded(
                child: Text(
                  'Reported ${item.contentType.name}',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.body,
                    fontWeight: FontWeight.w800,
                    color: text,
                  ),
                ),
              ),
              _StatusChip(status: item.status, isDark: isDark),
            ],
          ),
          const SizedBox(height: AppSpacing.s),
          Text(
            item.title,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.body,
              color: text,
            ),
          ),
          if (item.submissionData['description'] != null) ...[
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
                '“${item.submissionData['description']}”',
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
                child: OutlinedButton.icon(
                  onPressed: () => _dismiss(ref, item),
                  icon: const Icon(Icons.clear_rounded, size: 16),
                  label: const Text('Dismiss'),
                ),
              ),
              const SizedBox(width: AppSpacing.s),
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => _resolve(ref, item),
                  icon: const Icon(Icons.check_rounded, size: 16),
                  label: const Text('Resolve'),
                ),
              ),
              const SizedBox(width: AppSpacing.s),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _escalate(ref, item),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.coral,
                  ),
                  icon: const Icon(Icons.flag_rounded, size: 16),
                  label: const Text('Escalate'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _dismiss(WidgetRef ref, moderation.ModerationItem item) async {
    try {
      await ref
          .read(moderationRepositoryProvider)
          .decideItem(
            queueId: item.queueId,
            decision: moderation.ModerationDecision.reject,
            reason: 'Dismissed by admin',
          );
      ref.invalidate(adminContentModerationQueueProvider);
    } catch (e) {
      if (ref.context.mounted) {
        ScaffoldMessenger.of(ref.context)
            .showSnackBar(SnackBar(content: Text('Failed: $e')));
      }
    }
  }

  Future<void> _resolve(WidgetRef ref, moderation.ModerationItem item) async {
    try {
      await ref
          .read(moderationRepositoryProvider)
          .decideItem(
            queueId: item.queueId,
            decision: moderation.ModerationDecision.approve,
            reason: 'Resolved by admin',
          );
      ref.invalidate(adminContentModerationQueueProvider);
    } catch (e) {
      if (ref.context.mounted) {
        ScaffoldMessenger.of(ref.context)
            .showSnackBar(SnackBar(content: Text('Failed: $e')));
      }
    }
  }

  Future<void> _escalate(WidgetRef ref, moderation.ModerationItem item) async {
    try {
      await ref
          .read(moderationRepositoryProvider)
          .decideItem(
            queueId: item.queueId,
            decision: moderation.ModerationDecision.requireChanges,
            reason: 'Escalated for review',
          );
      ref.invalidate(adminContentModerationQueueProvider);
    } catch (e) {
      if (ref.context.mounted) {
        ScaffoldMessenger.of(ref.context)
            .showSnackBar(SnackBar(content: Text('Failed: $e')));
      }
    }
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status, required this.isDark});
  final moderation.ModerationStatus status;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final (color, label) = switch (status) {
      moderation.ModerationStatus.pending => (AppColors.warning, 'Pending'),
      moderation.ModerationStatus.autoApproved => (
        AppColors.success,
        'Auto-approved',
      ),
      moderation.ModerationStatus.underReview => (
        AppColors.info,
        'Under Review',
      ),
      moderation.ModerationStatus.approved => (AppColors.success, 'Approved'),
      moderation.ModerationStatus.rejected => (AppColors.coral, 'Rejected'),
      moderation.ModerationStatus.requiresChanges => (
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

/// ──────────────────────────────────────────────────────────────────────────────
/// TAB 2: DMCA Notices
/// ──────────────────────────────────────────────────────────────────────────────

class _DMCAAdminTab extends ConsumerWidget {
  const _DMCAAdminTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return const DMCAAdminPage();
  }
}

/// ──────────────────────────────────────────────────────────────────────────────
/// TAB 3: Creator Applications
/// ──────────────────────────────────────────────────────────────────────────────

class _CreatorApplicationsTab extends ConsumerWidget {
  const _CreatorApplicationsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return const CreatorApplicationsAdminPage();
  }
}

/// ──────────────────────────────────────────────────────────────────────────────
/// TAB 4: Content Moderation Queue
/// ──────────────────────────────────────────────────────────────────────────────

class _ContentModerationTab extends ConsumerWidget {
  const _ContentModerationTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return const ContentModerationAdminPage();
  }
}

/// ──────────────────────────────────────────────────────────────────────────────
/// TAB 5: Legal Acceptances
/// ──────────────────────────────────────────────────────────────────────────────

class _LegalAcceptancesTab extends ConsumerWidget {
  const _LegalAcceptancesTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return FutureBuilder<Map<String, int>>(
      future: ref.read(legalRepositoryProvider).getAcceptanceStats(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return _buildSkeleton(isDark);
        }
        if (snapshot.hasError) {
          return _buildError(isDark, ref);
        }

        final stats = snapshot.data ?? {};
        return ListView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          children: [
            Text(
              'Legal Document Acceptances',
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
            Text(
              'Users who have accepted each document version',
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.body,
                color: isDark
                    ? AppColors.darkTextSecondary
                    : AppColors.lightTextSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            if (stats.isEmpty)
              Center(
                child: Text(
                  'No acceptance data yet',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.body,
                    color: isDark
                        ? AppColors.darkTextSecondary
                        : AppColors.lightTextSecondary,
                  ),
                ),
              )
            else
              for (final entry in stats.entries)
                _LegalStatCard(
                  document: entry.key,
                  count: entry.value,
                  isDark: isDark,
                ),
          ],
        );
      },
    );
  }

  Widget _buildSkeleton(bool isDark) => ListView(
    padding: const EdgeInsets.all(AppSpacing.xl),
    physics: const AlwaysScrollableScrollPhysics(),
    children: [
      const SkeletonBlock(height: 28, width: 200, radius: AppRadius.s),
      const SizedBox(height: AppSpacing.m),
      for (var i = 0; i < 5; i++)
        const Padding(
          padding: EdgeInsets.only(bottom: AppSpacing.m),
          child: SkeletonBlock(height: 80, radius: AppRadius.group),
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
          'Could not load acceptance stats',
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

class _LegalStatCard extends StatelessWidget {
  const _LegalStatCard({
    required this.document,
    required this.count,
    required this.isDark,
  });
  final String document;
  final int count;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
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
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppColors.eco.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(AppRadius.l),
            ),
            child: const Icon(
              Icons.description_rounded,
              color: AppColors.ecoLight,
              size: 22,
            ),
          ),
          const SizedBox(width: AppSpacing.mPlus),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  document,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.body,
                    fontWeight: FontWeight.w700,
                    color: text,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '$count acceptances',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.meta,
                    color: muted,
                  ),
                ),
              ],
            ),
          ),
          Text(
            count > 1000 ? '1K+' : count.toString(),
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.titleS,
              fontWeight: FontWeight.w800,
              color: AppColors.ecoLight,
            ),
          ),
        ],
      ),
    );
  }
}
