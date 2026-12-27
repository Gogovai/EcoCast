import 'package:go_router/go_router.dart';

import '../../core/router/app_routes.dart';

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import 'admin_page_frame.dart';
import 'admin_data.dart';
import 'admin_provider.dart';
import 'live_health.dart';

/// Platform KPIs + a 14-day growth chart, refreshable.
class AdminDashboardPage extends ConsumerWidget {
  const AdminDashboardPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final metricsAsync = ref.watch(adminMetricsProvider);

    return AdminPageFrame(
      title: 'Dashboard',
      child: RefreshIndicator(
        onRefresh: () => ref.refresh(adminMetricsProvider.future),
        child: switch (metricsAsync) {
          AsyncValue(:final error?) => _ErrorState(
            error: error,
            isDark: isDark,
            onRetry: () => ref.invalidate(adminMetricsProvider),
          ),
          AsyncValue(:final value?) => _MetricsView(
            metrics: value,
            isDark: isDark,
          ),
          _ => ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(AppSpacing.xl),
            children: [
              for (var i = 0; i < 4; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.m),
                  child: Container(
                    height: 96,
                    decoration: BoxDecoration(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.05)
                          : AppColors.lightSurface,
                      borderRadius: BorderRadius.circular(AppRadius.m),
                    ),
                  ),
                ),
            ],
          ),
        },
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({
    required this.error,
    required this.isDark,
    required this.onRetry,
  });
  final Object error;
  final bool isDark;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(AppSpacing.xl),
      children: [
        const SizedBox(height: AppSpacing.xl),
        Icon(Icons.cloud_off_rounded, size: 40, color: AppColors.textSecondary),
        const SizedBox(height: AppSpacing.m),
        Center(
          child: Text(
            'Could not load dashboard',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.body,
              color: AppColors.textPrimary,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.m),
        Center(
          child: FilledButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Retry'),
            style: FilledButton.styleFrom(backgroundColor: AppColors.eco),
          ),
        ),
      ],
    );
  }
}

class _MetricsView extends StatelessWidget {
  const _MetricsView({required this.metrics, required this.isDark});
  final AdminMetrics metrics;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final text = AppColors.textPrimary;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(AppSpacing.xl),
      children: [
        const LiveHealth(),
        const SizedBox(height: AppSpacing.m),
        _KpiRow(metrics: metrics, isDark: isDark),
        const SizedBox(height: AppSpacing.m),
        if (metrics.openReports > 0 || metrics.pendingWithdrawals > 0) ...[
          Text(
            'Needs review',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: text,
            ),
          ),
          const SizedBox(height: 10),
          if (metrics.pendingWithdrawals > 0)
            InkWell(
              onTap: () => context.push(AppRoutes.adminFinancials),
              child: _StatRow(
                label: 'Pending withdrawals',
                value: '${metrics.pendingWithdrawals}',
                icon: Icons.account_balance_wallet_rounded,
                color: AppColors.amber,
                isDark: isDark,
              ),
            ),
          if (metrics.openReports > 0)
            InkWell(
              onTap: () => context.push(AppRoutes.adminModeration),
              child: _StatRow(
                label: 'Open reports',
                value: '${metrics.openReports}',
                icon: Icons.report_gmailerrorred_rounded,
                color: AppColors.rose,
                isDark: isDark,
              ),
            ),
          const SizedBox(height: 12),
        ],
        _GrowthCard(metrics: metrics, isDark: isDark),
        const SizedBox(height: AppSpacing.m),
        Text(
          'Catalog',
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.titleS,
            fontWeight: FontWeight.w800,
            color: text,
          ),
        ),
        const SizedBox(height: AppSpacing.m),
        _StatRow(
          label: 'Creators',
          value: '${metrics.creators}',
          icon: Icons.mic_none_rounded,
          color: AppColors.eco,
          isDark: isDark,
        ),
        _StatRow(
          label: 'Podcasts',
          value: '${metrics.podcasts}',
          icon: Icons.podcasts_rounded,
          color: AppColors.indigo,
          isDark: isDark,
        ),
        _StatRow(
          label: 'Episodes',
          value: '${metrics.episodes}',
          icon: Icons.play_circle_rounded,
          color: AppColors.violet,
          isDark: isDark,
        ),
        _StatRow(
          label: 'Live rooms now',
          value: '${metrics.liveNow}',
          icon: Icons.sensors_rounded,
          color: AppColors.coral,
          isDark: isDark,
        ),
      ],
    );
  }
}

class _KpiRow extends StatelessWidget {
  const _KpiRow({required this.metrics, required this.isDark});
  final AdminMetrics metrics;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return AdminMetricPair(
      children: [
        _KpiCard(
          label: 'Active today',
          value: '${metrics.dau}',
          color: AppColors.eco,
          isDark: isDark,
        ),
        _KpiCard(
          label: 'New this week',
          value: '${metrics.newUsers7d}',
          color: AppColors.indigo,
          isDark: isDark,
        ),
      ],
    );
  }
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({
    required this.label,
    required this.value,
    required this.color,
    required this.isDark,
  });

  final String label;
  final String value;
  final Color color;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.mPlus),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.06)
            : AppColors.lightSurface,
        borderRadius: BorderRadius.circular(AppRadius.m),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.black.withValues(alpha: 0.05),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.meta,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: 28,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GrowthCard extends StatelessWidget {
  const _GrowthCard({required this.metrics, required this.isDark});
  final AdminMetrics metrics;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final text = AppColors.textPrimary;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.mPlus),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.06)
            : AppColors.lightSurface,
        borderRadius: BorderRadius.circular(AppRadius.m),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.black.withValues(alpha: 0.05),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'New users — last 14 days',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.titleS,
              fontWeight: FontWeight.w800,
              color: text,
            ),
          ),
          const SizedBox(height: AppSpacing.l),
          if (metrics.growth.isEmpty)
            Text(
              'No growth data yet.',
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.body,
                color: isDark
                    ? AppColors.darkTextSecondary
                    : AppColors.lightTextSecondary,
              ),
            )
          else
            _GrowthChart(points: metrics.growth, isDark: isDark),
        ],
      ),
    );
  }
}

/// Simple bar chart drawn with containers — no chart dependency.
class _GrowthChart extends StatelessWidget {
  const _GrowthChart({required this.points, required this.isDark});
  final List<GrowthPoint> points;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final maxV = math.max(1, points.map((p) => p.newUsers).reduce(math.max));
    return SizedBox(
      height: 100 + MediaQuery.textScalerOf(context).scale(20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final p in points)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Container(
                      height: (p.newUsers / maxV) * 86,
                      decoration: BoxDecoration(
                        color: AppColors.eco.withValues(alpha: 0.85),
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(3),
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${p.day.day}',
                      maxLines: 1,
                      overflow: TextOverflow.clip,
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.micro,
                        color: isDark
                            ? AppColors.darkTextSecondary
                            : AppColors.lightTextSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _StatRow extends StatelessWidget {
  const _StatRow({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    required this.isDark,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.s),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.mPlus,
          vertical: 12,
        ),
        decoration: BoxDecoration(
          color: isDark
              ? Colors.white.withValues(alpha: 0.05)
              : AppColors.lightSurface,
          borderRadius: BorderRadius.circular(AppRadius.l),
        ),
        child: Row(
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(width: AppSpacing.m),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.body,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            Expanded(
              child: Text(
                value,
                textAlign: TextAlign.end,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.bodyL,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
