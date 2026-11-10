library;

/// Creator Analytics — premium dashboard with 12 chart types.
///
/// All charts use CustomPainter (no external packages).
/// Glass design, responsive layout, premium Material 3 styling.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/animations/app_animations.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/theme/app_typography.dart';
import 'analytics_data.dart';
import 'creator_analytics_provider.dart';
import 'widgets/analytics_charts.dart';

class CreatorAnalyticsPage extends ConsumerStatefulWidget {
  const CreatorAnalyticsPage({super.key});

  @override
  ConsumerState<CreatorAnalyticsPage> createState() =>
      _CreatorAnalyticsPageState();
}

class _CreatorAnalyticsPageState extends ConsumerState<CreatorAnalyticsPage> {
  @override
  void initState() {
    super.initState();
    // Trigger data load after first frame
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(creatorAnalyticsProvider.notifier).load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(creatorAnalyticsProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textPrimary = AppColors.textPrimary;
    final textSecondary = AppColors.textSecondary;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded, color: textPrimary),
          onPressed: () => context.pop(),
        ),
        title: Text(
          'Analytics',
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.titleS,
            fontWeight: FontWeight.w700,
            color: textPrimary,
          ),
        ),
        centerTitle: true,
      ),
      body: state.isLoading
          ? _buildLoading(isDark)
          : state.error != null && state.dashboard == null
          ? _buildError(isDark, textPrimary, textSecondary)
          : state.dashboard == null
          ? _buildEmpty(isDark, textPrimary)
          : RefreshIndicator(
              onRefresh: () =>
                  ref.read(creatorAnalyticsProvider.notifier).load(),
              color: AppColors.eco,
              backgroundColor: AppColors.surface,
              child: _buildContent(
                context,
                isDark,
                state.dashboard!,
                textPrimary,
                textSecondary,
              ),
            ),
    );
  }

  Widget _buildError(bool isDark, Color textPrimary, Color textSecondary) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cloud_off_rounded, size: 44, color: textSecondary),
            const SizedBox(height: AppSpacing.m),
            Text(
              'Unable to load analytics',
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.body,
                fontWeight: FontWeight.w700,
                color: textPrimary,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Check your connection and try again.',
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.caption,
                color: textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.l),
            FilledButton.icon(
              onPressed: () =>
                  ref.read(creatorAnalyticsProvider.notifier).load(),
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Retry'),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.eco,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoading(bool isDark) {
    return ListView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: const [
        SkeletonBlock(width: 180, height: 22),
        SizedBox(height: 20),
        Row(
          children: [
            Expanded(child: SkeletonBlock(height: 80, radius: AppRadius.l)),
            SizedBox(width: 12),
            Expanded(child: SkeletonBlock(height: 80, radius: AppRadius.l)),
          ],
        ),
        SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: SkeletonBlock(height: 80, radius: AppRadius.l)),
            SizedBox(width: 12),
            Expanded(child: SkeletonBlock(height: 80, radius: AppRadius.l)),
          ],
        ),
        SizedBox(height: 24),
        SkeletonBlock(height: 200, radius: AppRadius.l),
      ],
    );
  }

  Widget _buildEmpty(bool isDark, Color textPrimary) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.analytics_rounded,
            size: 64,
            color: textPrimary.withValues(alpha: 0.2),
          ),
          const SizedBox(height: AppSpacing.l),
          Text(
            'No analytics data yet',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.bodyL,
              fontWeight: FontWeight.w600,
              color: textPrimary.withValues(alpha: 0.4),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContent(
    BuildContext context,
    bool isDark,
    CreatorAnalyticsDashboard data,
    Color textPrimary,
    Color textSecondary,
  ) {
    return CustomScrollView(
      physics: const BouncingScrollPhysics(),
      slivers: [
        // Time range selector
        SliverToBoxAdapter(child: _buildRangeSelector(isDark, textPrimary)),

        // Summary stats
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
          sliver: SliverToBoxAdapter(
            child: _buildSummaryStats(data.summary, isDark, textPrimary),
          ),
        ),

        const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.m)),

        // Chart sections render only when their series has data — the chart
        // painters assume non-empty points, and unbacked sections are empty.
        _chartCard(
          show: data.dailyListeners.isNotEmpty,
          title: 'Daily Listeners',
          subtitle: 'Last 24 hours, hourly',
          child: LineChart(
            data: data.dailyListeners,
            color: AppColors.eco,
            fill: true,
            height: 200,
            animSeed: data,
          ),
        ),
        _chartCard(
          show: data.weeklyListeners.isNotEmpty,
          title: 'Weekly Listeners',
          subtitle: 'Last 7 days',
          child: BarChart(
            data: data.weeklyListeners,
            color: AppColors.sky,
            height: 180,
            animSeed: data,
          ),
        ),
        _chartCard(
          show: data.monthlyListeners.isNotEmpty,
          title: 'Monthly Listeners',
          subtitle: 'Last 12 months',
          child: LineChart(
            data: data.monthlyListeners,
            color: AppColors.indigo,
            fill: true,
            height: 200,
            showDots: false,
            animSeed: data,
          ),
        ),
        _chartCard(
          show: data.revenue.isNotEmpty,
          title: 'Earning credits',
          subtitle: 'Coin credits · last 6 months',
          child: BarChart(
            data: data.revenue,
            color: AppColors.gold,
            height: 180,
            animSeed: data,
          ),
        ),
        _chartCard(
          show: data.followersGrowth.isNotEmpty,
          title: 'Followers Growth',
          subtitle: 'Last 8 weeks',
          child: LineChart(
            data: data.followersGrowth,
            color: AppColors.rose,
            fill: true,
            height: 180,
            animSeed: data,
          ),
        ),
        _chartCard(
          show: data.podcastPerformance.isNotEmpty,
          title: 'Podcast Performance',
          subtitle: 'Total plays by show',
          child: HorizontalBarChart(
            animSeed: data,
            segments: [
              for (final p in data.podcastPerformance)
                AnalyticsSegment(
                  label: p.label,
                  value: p.value,
                  color: [
                    AppColors.eco,
                    AppColors.sky,
                    AppColors.indigo,
                    AppColors.coral,
                    AppColors.violet,
                  ][data.podcastPerformance.indexOf(p) % 5],
                ),
            ],
          ),
        ),
        _chartCard(
          show: data.topEpisodes.isNotEmpty,
          title: 'Top Episodes',
          subtitle: 'All time',
          child: RankedList(items: data.topEpisodes),
        ),

        // Episode Comparison
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
          sliver: SliverToBoxAdapter(
            child: _buildEpisodeComparison(
              data.episodeComparison,
              isDark,
              textPrimary,
              textSecondary,
            ),
          ),
        ),

        // Live Statistics (always present — zeroed values when no data)
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
          sliver: SliverToBoxAdapter(
            child: _buildLiveStats(
              data.liveStats,
              isDark,
              textPrimary,
              textSecondary,
            ),
          ),
        ),

        // ── Engagement Intel ──
        if (data.engagementIntel != null)
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
            sliver: SliverToBoxAdapter(
              child: _buildEngagementIntel(
                data.engagementIntel!,
                isDark,
                textPrimary,
                textSecondary,
              ),
            ),
          ),

        _chartCard(
          show: data.avgListeningTime.isNotEmpty,
          title: 'Avg. Listening Time',
          subtitle: 'Minutes per session',
          child: BarChart(
            data: data.avgListeningTime,
            color: AppColors.violet,
            height: 160,
            animSeed: data,
          ),
        ),

        // Countries + Devices side by side (each guarded individually)
        if (data.countries.isNotEmpty || data.devices.isNotEmpty)
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
            sliver: SliverToBoxAdapter(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (data.countries.isNotEmpty)
                    Expanded(
                      child: ChartCard(
                        title: 'Countries',
                        subtitle: 'Listener locations',
                        child: _buildCountriesChart(
                          data,
                          data.countries,
                          textPrimary,
                          textSecondary,
                        ),
                      ),
                    ),
                  if (data.countries.isNotEmpty && data.devices.isNotEmpty)
                    const SizedBox(width: AppSpacing.m),
                  if (data.devices.isNotEmpty)
                    Expanded(
                      child: ChartCard(
                        title: 'Devices',
                        subtitle: 'Platform breakdown',
                        child: _buildDevicesChart(
                          data,
                          data.devices,
                          textPrimary,
                          textSecondary,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        _chartCard(
          show: data.trafficSources.isNotEmpty,
          title: 'Traffic Sources',
          subtitle: 'How listeners find you',
          child: HorizontalBarChart(
            animSeed: data,
            segments: data.trafficSources,
          ),
        ),
        _chartCard(
          show: data.topSupporters.isNotEmpty,
          title: 'Top Supporters',
          subtitle: 'All time contributors',
          child: RankedList(items: data.topSupporters),
        ),

        // Bottom padding
        const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.xxxl)),
      ],
    );
  }

  /// A chart card that collapses to nothing when [show] is false — sections
  /// without backend data degrade gracefully instead of crashing the
  /// CustomPainter charts (which assume non-empty points).
  Widget _chartCard({
    required bool show,
    required String title,
    required String subtitle,
    required Widget child,
  }) {
    if (!show) return const SliverToBoxAdapter(child: SizedBox.shrink());
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
      sliver: SliverToBoxAdapter(
        child: ChartCard(title: title, subtitle: subtitle, child: child),
      ),
    );
  }

  // ── Range Selector ──────────────────────────────────────────────

  Widget _buildRangeSelector(bool isDark, Color textPrimary) {
    final ranges = ['daily', 'weekly', 'monthly'];
    final state = ref.watch(creatorAnalyticsProvider);

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        0,
        AppSpacing.xl,
        AppSpacing.l,
      ),
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.xxs),
        decoration: BoxDecoration(
          color: AppColors.surfaceSoft,
          borderRadius: BorderRadius.circular(AppRadius.m),
        ),
        child: Row(
          children: ranges.map((range) {
            final isSelected = range == state.selectedRange;
            return Expanded(
              child: GestureDetector(
                onTap: () => ref
                    .read(creatorAnalyticsProvider.notifier)
                    .selectRange(range),
                child: AnimatedContainer(
                  duration: AppAnimations.press,
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.s),
                  decoration: BoxDecoration(
                    color: isSelected ? AppColors.eco : Colors.transparent,
                    borderRadius: BorderRadius.circular(AppRadius.s - 2),
                  ),
                  child: Center(
                    child: Text(
                      range[0].toUpperCase() + range.substring(1),
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.meta,
                        fontWeight: FontWeight.w700,
                        color: isSelected
                            ? Colors.white
                            : textPrimary.withValues(alpha: 0.5),
                      ),
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  // ── Summary Stats ───────────────────────────────────────────────

  Widget _buildSummaryStats(
    List<AnalyticsStat> stats,
    bool isDark,
    Color textPrimary,
  ) {
    final textSecondary = AppColors.textSecondary;
    return SizedBox(
      height: 120,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: stats.length,
        separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.s),
        itemBuilder: (_, i) {
          final stat = stats[i];
          return Container(
            width: 140,
            padding: const EdgeInsets.all(AppSpacing.m),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(AppRadius.l),
              border: Border.all(color: AppColors.surfaceHover),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(stat.icon, size: 18, color: stat.color),
                const SizedBox(height: AppSpacing.xs),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      stat.value,
                      maxLines: 1,
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.titleS,
                        fontWeight: FontWeight.w800,
                        color: textPrimary,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        stat.label,
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: AppTypography.micro,
                          color: textSecondary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (stat.trend != null) ...[
                      const SizedBox(width: 4),
                      Icon(
                        stat.trendUp
                            ? Icons.trending_up_rounded
                            : Icons.trending_down_rounded,
                        size: 10,
                        color: stat.trendUp ? AppColors.eco : AppColors.coral,
                      ),
                    ],
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  // ── Live Stats ──────────────────────────────────────────────────

  Widget _buildLiveStats(
    LiveStatsOverview stats,
    bool isDark,
    Color textPrimary,
    Color textSecondary,
  ) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: AppSpacing.l),
      padding: const EdgeInsets.all(AppSpacing.l),
      decoration: BoxDecoration(
        color: AppColors.darkCard,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(color: AppColors.coral.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.s,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: AppColors.coral.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(AppRadius.s),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.circle, size: 6, color: AppColors.coral),
                    SizedBox(width: 4),
                    Text(
                      'LIVE STATS',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.micro,
                        fontWeight: FontWeight.w800,
                        color: AppColors.coral,
                        letterSpacing: AppTypography.trackingWider,
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              if (stats.trend != null)
                Text(
                  stats.trend!,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.meta,
                    fontWeight: FontWeight.w700,
                    color: AppColors.eco,
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.l),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: AppSpacing.m,
            crossAxisSpacing: AppSpacing.m,
            childAspectRatio: 2.2,
            children: [
              _buildLiveStatTile(
                'Sessions',
                '${stats.totalSessions}',
                Icons.record_voice_over_rounded,
                AppColors.coral,
              ),
              _buildLiveStatTile(
                'Hours',
                '${stats.totalHours.toStringAsFixed(1)}h',
                Icons.timer_rounded,
                AppColors.indigo,
              ),
              _buildLiveStatTile(
                'Peak Listeners',
                '${stats.peakListeners}',
                Icons.people_rounded,
                AppColors.eco,
              ),
              _buildLiveStatTile(
                'Reactions',
                _formatNum(stats.totalReactions),
                Icons.favorite_rounded,
                AppColors.rose,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLiveStatTile(
    String label,
    String value,
    IconData icon,
    Color color,
  ) {
    return Row(
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(AppRadius.s),
          ),
          child: Icon(icon, size: 16, color: color),
        ),
        const SizedBox(width: AppSpacing.s),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              value,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.body,
                fontWeight: FontWeight.w800,
                color: AppColors.darkTextPrimary,
              ),
            ),
            Text(
              label,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.micro,
                color: AppColors.darkTextSecondary,
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ── Engagement Intel ─────────────────────────────────────────────

  Widget _buildEngagementIntel(
    EngagementIntel intel,
    bool isDark,
    Color textPrimary,
    Color textSecondary,
  ) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: AppSpacing.l),
      padding: const EdgeInsets.all(AppSpacing.l),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.black.withValues(alpha: 0.06),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.s,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: AppColors.violet.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(AppRadius.s),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.insights_rounded,
                      size: 12,
                      color: AppColors.violet,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'ENGAGEMENT INTEL',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.micro,
                        fontWeight: FontWeight.w800,
                        color: AppColors.violet,
                        letterSpacing: AppTypography.trackingWider,
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              Text(
                '${intel.summary.totalEngagementEvents} events',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.meta,
                  color: textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.l),

          // Summary row: avg completion rate
          Row(
            children: [
              _buildEngagementStat(
                'Avg Completion',
                '${intel.summary.avgCompletionRate.toStringAsFixed(1)}%',
                AppColors.eco,
              ),
              const SizedBox(width: AppSpacing.m),
              _buildEngagementStat(
                'Episodes',
                '${intel.episodes.length}',
                AppColors.sky,
              ),
            ],
          ),

          if (intel.episodes.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.l),
            Text(
              'Per-Episode Completion',
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.meta,
                fontWeight: FontWeight.w700,
                color: textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.s),
            ...intel.episodes
                .take(8)
                .map(
                  (ep) => _buildEpisodeEngagementRow(
                    ep,
                    textPrimary,
                    textSecondary,
                  ),
                ),
          ],

          // Top pause points across all episodes
          if (intel.episodes.any((e) => e.pausePoints.isNotEmpty)) ...[
            const SizedBox(height: AppSpacing.l),
            Text(
              'Top Skip/Pause Points',
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.meta,
                fontWeight: FontWeight.w700,
                color: textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.s),
            _buildPausePointsHeatmap(intel.episodes, textPrimary),
          ],
        ],
      ),
    );
  }

  Widget _buildEngagementStat(String label, String value, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.m),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(AppRadius.m),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              value,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.titleM,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.micro,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEpisodeEngagementRow(
    EngagementEpisode ep,
    Color textPrimary,
    Color textSecondary,
  ) {
    final completionPct = ep.completionRate;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.s),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Text(
              ep.episodeTitle,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.meta,
                color: textPrimary,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: AppSpacing.s),
          // Completion bar
          Expanded(
            flex: 2,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                // Progress bar
                ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearProgressIndicator(
                    value: completionPct / 100.0,
                    backgroundColor: Colors.white.withValues(alpha: 0.08),
                    valueColor: AlwaysStoppedAnimation<Color>(
                      completionPct >= 70
                          ? AppColors.eco
                          : completionPct >= 40
                          ? AppColors.gold
                          : AppColors.coral,
                    ),
                    minHeight: 4,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${completionPct.toStringAsFixed(0)}% · ${ep.totalListeners} listeners',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.micro - 1,
                    color: textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPausePointsHeatmap(
    List<EngagementEpisode> episodes,
    Color textPrimary,
  ) {
    // Collect all pause points across episodes, bucket into minutes.
    final Map<int, int> minuteBuckets = {};
    for (final ep in episodes) {
      for (final minute in ep.pausePoints) {
        final bucket = (minute ~/ 5) * 5; // bucket into 5-min intervals
        minuteBuckets[bucket] = (minuteBuckets[bucket] ?? 0) + 1;
      }
    }
    if (minuteBuckets.isEmpty) return const SizedBox.shrink();

    final sorted = minuteBuckets.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    final maxCount = sorted.map((e) => e.value).reduce((a, b) => a > b ? a : b);

    return SizedBox(
      height: 60,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: sorted.take(12).map((entry) {
          final fraction = maxCount > 0 ? entry.value / maxCount : 0.0;
          final barHeight = 8.0 + (fraction * 40.0);
          return Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 1),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(
                    '${entry.value}',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: 8,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Container(
                    height: barHeight,
                    decoration: BoxDecoration(
                      color: AppColors.violet.withValues(
                        alpha: 0.4 + fraction * 0.6,
                      ),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${entry.key}m',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: 8,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  // ── Episode Comparison ─────────────────────────────────────────

  Widget _buildEpisodeComparison(
    EpisodeComparison comparison,
    bool isDark,
    Color textPrimary,
    Color textSecondary,
  ) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: AppSpacing.l),
      padding: const EdgeInsets.all(AppSpacing.l),
      decoration: BoxDecoration(
        color: AppColors.darkCard,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(color: AppColors.eco.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.s,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: AppColors.eco.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(AppRadius.s),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.compare_arrows_rounded,
                      size: 10,
                      color: AppColors.eco,
                    ),
                    SizedBox(width: 4),
                    Text(
                      'EPISODE COMPARISON',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.micro,
                        fontWeight: FontWeight.w800,
                        color: AppColors.eco,
                        letterSpacing: AppTypography.trackingWider,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.l),
          // Column headers
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.s),
            child: Row(
              children: [
                const SizedBox(width: 100),
                const Spacer(),
                _comparisonHeader('Latest'),
                const SizedBox(width: AppSpacing.m),
                _comparisonHeader('Avg 10'),
                const SizedBox(width: AppSpacing.m),
                _comparisonHeader('Avg 50'),
              ],
            ),
          ),
          const Divider(height: 1, color: AppColors.divider),
          // Metric rows
          for (int i = 0; i < comparison.metrics.length; i++) ...[
            _buildComparisonRow(
              comparison.metrics[i],
              i,
              textPrimary,
              textSecondary,
            ),
            if (i < comparison.metrics.length - 1)
              const Divider(height: 1, color: AppColors.divider, indent: 0),
          ],
        ],
      ),
    );
  }

  Widget _comparisonHeader(String label) {
    return SizedBox(
      width: 52,
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: AppTypography.micro,
          fontWeight: FontWeight.w700,
          color: AppColors.darkTextSecondary,
        ),
      ),
    );
  }

  Widget _buildComparisonRow(
    EpisodeComparisonMetric metric,
    int index,
    Color textPrimary,
    Color textSecondary,
  ) {
    final colors = [
      AppColors.eco,
      AppColors.sky,
      AppColors.indigo,
      AppColors.coral,
    ];
    final color = colors[index % colors.length];

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.s),
      child: Row(
        children: [
          SizedBox(
            width: 100,
            child: Text(
              metric.label,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.caption,
                fontWeight: FontWeight.w600,
                color: AppColors.darkTextPrimary,
              ),
            ),
          ),
          const Spacer(),
          _comparisonValue(metric.latest, color),
          const SizedBox(width: AppSpacing.m),
          _comparisonValue(metric.avg10, AppColors.darkTextSecondary),
          const SizedBox(width: AppSpacing.m),
          _comparisonValue(metric.avg50, AppColors.darkTextSecondary),
        ],
      ),
    );
  }

  Widget _comparisonValue(String value, Color color) {
    return SizedBox(
      width: 52,
      child: Text(
        value,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: AppTypography.caption,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }

  // ── Countries Chart ─────────────────────────────────────────────

  Widget _buildCountriesChart(
    CreatorAnalyticsDashboard data,
    List<AnalyticsSegment> countries,
    Color textPrimary,
    Color textSecondary,
  ) {
    final total = countries.fold<double>(0, (s, c) => s + c.value);

    return Column(
      children: [
        DonutChart(
          segments: countries,
          size: 120,
          strokeWidth: 18,
          centerLabel: 'countries',
          centerValue: '${countries.length}',
          animSeed: data,
        ),
        const SizedBox(height: AppSpacing.m),
        ...countries.take(4).map((c) {
          final pct = (c.percentOf(total) * 100).toStringAsFixed(0);
          return Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.xxs),
            child: Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: c.color,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    c.label,
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.micro,
                      color: textSecondary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Text(
                  '$pct%',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.micro,
                    fontWeight: FontWeight.w700,
                    color: textPrimary,
                  ),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  // ── Devices Chart ───────────────────────────────────────────────

  Widget _buildDevicesChart(
    CreatorAnalyticsDashboard data,
    List<AnalyticsSegment> devices,
    Color textPrimary,
    Color textSecondary,
  ) {
    final total = devices.fold<double>(0, (s, d) => s + d.value);

    return Column(
      children: [
        DonutChart(
          segments: devices,
          size: 120,
          strokeWidth: 18,
          centerLabel: 'devices',
          centerValue: '${devices.length}',
          animSeed: data,
        ),
        const SizedBox(height: AppSpacing.m),
        ...devices.map((d) {
          final pct = (d.percentOf(total) * 100).toStringAsFixed(0);
          return Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.xxs),
            child: Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: d.color,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    d.label,
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.micro,
                      color: textSecondary,
                    ),
                  ),
                ),
                Text(
                  '$pct%',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.micro,
                    fontWeight: FontWeight.w700,
                    color: textPrimary,
                  ),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  String _formatNum(int n) {
    if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M';
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}K';
    return n.toString();
  }
}
