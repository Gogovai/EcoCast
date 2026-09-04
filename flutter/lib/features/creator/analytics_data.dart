library;

/// Comprehensive data models and mock data for Creator Analytics.
///
/// No backend — repository interfaces only. Ready for Supabase integration.

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

// ═══════════════════════════════════════════════════════════════════
// Data point types
// ═══════════════════════════════════════════════════════════════════

/// A single numeric data point with a label.
class AnalyticsDataPoint {
  const AnalyticsDataPoint({required this.label, required this.value});
  final String label;
  final double value;
}

/// A named, colored segment (for donuts / pie charts).
class AnalyticsSegment {
  const AnalyticsSegment({
    required this.label,
    required this.value,
    required this.color,
  });
  final String label;
  final double value;
  final Color color;

  double percentOf(double total) => total > 0 ? value / total : 0;
}

/// A stat card with icon, value, trend.
class AnalyticsStat {
  const AnalyticsStat({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    this.trend,
    this.trendUp = true,
  });
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final String? trend;
  final bool trendUp;
}

/// A ranked item (episode, supporter, etc.).
class RankedItem {
  const RankedItem({
    required this.rank,
    required this.title,
    required this.subtitle,
    required this.value,
    this.color,
    this.icon,
  });
  final int rank;
  final String title;
  final String subtitle;
  final String value;
  final Color? color;
  final IconData? icon;
}

/// Live session statistics.
class LiveStatsOverview {
  const LiveStatsOverview({
    required this.totalSessions,
    required this.totalHours,
    required this.peakListeners,
    required this.avgListeners,
    required this.totalReactions,
    this.trend,
  });
  final int totalSessions;
  final double totalHours;
  final int peakListeners;
  final int avgListeners;
  final int totalReactions;
  final String? trend;
}

// ═══════════════════════════════════════════════════════════════════
// Complete analytics dashboard data
// ═══════════════════════════════════════════════════════════════════

class CreatorAnalyticsDashboard {
  const CreatorAnalyticsDashboard({
    required this.summary,
    required this.dailyListeners,
    required this.weeklyListeners,
    required this.monthlyListeners,
    required this.revenue,
    required this.followersGrowth,
    required this.podcastPerformance,
    required this.topEpisodes,
    required this.liveStats,
    required this.avgListeningTime,
    required this.countries,
    required this.devices,
    required this.trafficSources,
    required this.topSupporters,
  });

  final List<AnalyticsStat> summary;
  final List<AnalyticsDataPoint> dailyListeners;
  final List<AnalyticsDataPoint> weeklyListeners;
  final List<AnalyticsDataPoint> monthlyListeners;
  final List<AnalyticsDataPoint> revenue;
  final List<AnalyticsDataPoint> followersGrowth;
  final List<AnalyticsDataPoint> podcastPerformance;
  final List<RankedItem> topEpisodes;
  final LiveStatsOverview liveStats;
  final List<AnalyticsDataPoint> avgListeningTime;
  final List<AnalyticsSegment> countries;
  final List<AnalyticsSegment> devices;
  final List<AnalyticsSegment> trafficSources;
  final List<RankedItem> topSupporters;
}

// ═══════════════════════════════════════════════════════════════════
// Mock data
// ═══════════════════════════════════════════════════════════════════

const _eco = AppColors.eco;
const _sky = AppColors.sky;
const _indigo = AppColors.indigo;
const _coral = AppColors.coral;
const _gold = AppColors.gold;
const _violet = AppColors.violet;
const _orange = AppColors.orange;
const _emerald = AppColors.emerald;

CreatorAnalyticsDashboard mockAnalyticsDashboard() {
  return CreatorAnalyticsDashboard(
    // ── Summary stats ──
    summary: const [
      AnalyticsStat(
        label: "Today's Listeners",
        value: '2,847',
        icon: Icons.people_rounded,
        color: _eco,
        trend: '+12%',
        trendUp: true,
      ),
      AnalyticsStat(
        label: 'Total Followers',
        value: '48.2K',
        icon: Icons.person_add_rounded,
        color: _sky,
        trend: '+340',
        trendUp: true,
      ),
      AnalyticsStat(
        label: 'Total Revenue',
        value: '\$12,480',
        icon: Icons.attach_money_rounded,
        color: _gold,
        trend: '+18%',
        trendUp: true,
      ),
      AnalyticsStat(
        label: 'Avg. Listen',
        value: '32 min',
        icon: Icons.timer_rounded,
        color: _indigo,
        trend: '+4 min',
        trendUp: true,
      ),
    ],

    // ── Daily listeners (last 24h, hourly) ──
    dailyListeners: List.generate(24, (i) {
      final base = [120, 98, 65, 42, 30, 25, 38, 85, 145, 198, 230, 260,
          245, 210, 195, 220, 255, 280, 310, 295, 240, 190, 160, 135];
      return AnalyticsDataPoint(
        label: '${i.toString().padLeft(2, '0')}:00',
        value: base[i].toDouble(),
      );
    }),

    // ── Weekly listeners (last 7 days) ──
    weeklyListeners: const [
      AnalyticsDataPoint(label: 'Mon', value: 2400),
      AnalyticsDataPoint(label: 'Tue', value: 2850),
      AnalyticsDataPoint(label: 'Wed', value: 2200),
      AnalyticsDataPoint(label: 'Thu', value: 3100),
      AnalyticsDataPoint(label: 'Fri', value: 3650),
      AnalyticsDataPoint(label: 'Sat', value: 2900),
      AnalyticsDataPoint(label: 'Sun', value: 2600),
    ],

    // ── Monthly listeners (last 12 months) ──
    monthlyListeners: const [
      AnalyticsDataPoint(label: 'Jan', value: 18200),
      AnalyticsDataPoint(label: 'Feb', value: 21400),
      AnalyticsDataPoint(label: 'Mar', value: 19800),
      AnalyticsDataPoint(label: 'Apr', value: 24600),
      AnalyticsDataPoint(label: 'May', value: 28900),
      AnalyticsDataPoint(label: 'Jun', value: 32100),
      AnalyticsDataPoint(label: 'Jul', value: 35400),
      AnalyticsDataPoint(label: 'Aug', value: 38200),
      AnalyticsDataPoint(label: 'Sep', value: 34800),
      AnalyticsDataPoint(label: 'Oct', value: 41200),
      AnalyticsDataPoint(label: 'Nov', value: 44600),
      AnalyticsDataPoint(label: 'Dec', value: 48200),
    ],

    // ── Revenue (last 6 months) ──
    revenue: const [
      AnalyticsDataPoint(label: 'Jul', value: 820),
      AnalyticsDataPoint(label: 'Aug', value: 1100),
      AnalyticsDataPoint(label: 'Sep', value: 980),
      AnalyticsDataPoint(label: 'Oct', value: 1450),
      AnalyticsDataPoint(label: 'Nov', value: 1680),
      AnalyticsDataPoint(label: 'Dec', value: 2100),
    ],

    // ── Followers growth (last 8 weeks) ──
    followersGrowth: const [
      AnalyticsDataPoint(label: 'W1', value: 38400),
      AnalyticsDataPoint(label: 'W2', value: 39200),
      AnalyticsDataPoint(label: 'W3', value: 40100),
      AnalyticsDataPoint(label: 'W4', value: 41800),
      AnalyticsDataPoint(label: 'W5', value: 43200),
      AnalyticsDataPoint(label: 'W6', value: 44900),
      AnalyticsDataPoint(label: 'W7', value: 46500),
      AnalyticsDataPoint(label: 'W8', value: 48200),
    ],

    // ── Podcast performance (by podcast) ──
    podcastPerformance: const [
      AnalyticsDataPoint(label: 'AI Frontiers', value: 124000),
      AnalyticsDataPoint(label: 'Tech Deep Dives', value: 87000),
      AnalyticsDataPoint(label: 'Startup Stories', value: 65000),
      AnalyticsDataPoint(label: 'Code & Coffee', value: 42000),
      AnalyticsDataPoint(label: 'Design Talks', value: 31000),
    ],

    // ── Top episodes ──
    topEpisodes: const [
      RankedItem(rank: 1, title: 'GPT-5 and What Comes Next', subtitle: 'AI Frontiers · Ep 42', value: '124K plays', color: _gold),
      RankedItem(rank: 2, title: 'Building AI Products in 2026', subtitle: 'AI Frontiers · Ep 38', value: '98K plays', color: _silver),
      RankedItem(rank: 3, title: 'The Ethics of Autonomous Systems', subtitle: 'AI Frontiers · Ep 35', value: '87K plays', color: _bronze),
      RankedItem(rank: 4, title: 'React Server Components Deep Dive', subtitle: 'Code & Coffee · Ep 22', value: '65K plays'),
      RankedItem(rank: 5, title: 'From Idea to Series A in 18 Months', subtitle: 'Startup Stories · Ep 15', value: '52K plays'),
    ],

    // ── Live stats ──
    liveStats: const LiveStatsOverview(
      totalSessions: 47,
      totalHours: 68.5,
      peakListeners: 1247,
      avgListeners: 342,
      totalReactions: 28400,
      trend: '+23%',
    ),

    // ── Average listening time (last 7 days) ──
    avgListeningTime: const [
      AnalyticsDataPoint(label: 'Mon', value: 28),
      AnalyticsDataPoint(label: 'Tue', value: 32),
      AnalyticsDataPoint(label: 'Wed', value: 26),
      AnalyticsDataPoint(label: 'Thu', value: 35),
      AnalyticsDataPoint(label: 'Fri', value: 38),
      AnalyticsDataPoint(label: 'Sat', value: 34),
      AnalyticsDataPoint(label: 'Sun', value: 30),
    ],

    // ── Countries ──
    countries: const [
      AnalyticsSegment(label: 'United States', value: 18500, color: _eco),
      AnalyticsSegment(label: 'United Kingdom', value: 8200, color: _sky),
      AnalyticsSegment(label: 'India', value: 6800, color: _orange),
      AnalyticsSegment(label: 'Germany', value: 4200, color: _indigo),
      AnalyticsSegment(label: 'Canada', value: 3100, color: _coral),
      AnalyticsSegment(label: 'Australia', value: 2400, color: _violet),
      AnalyticsSegment(label: 'Other', value: 5000, color: _gold),
    ],

    // ── Devices ──
    devices: const [
      AnalyticsSegment(label: 'iOS', value: 18200, color: _indigo),
      AnalyticsSegment(label: 'Android', value: 22400, color: _eco),
      AnalyticsSegment(label: 'Web', value: 5600, color: _sky),
      AnalyticsSegment(label: 'Desktop', value: 2000, color: _gold),
    ],

    // ── Traffic sources ──
    trafficSources: const [
      AnalyticsSegment(label: 'Direct', value: 14200, color: _eco),
      AnalyticsSegment(label: 'Search', value: 9800, color: _sky),
      AnalyticsSegment(label: 'Social Media', value: 7600, color: _coral),
      AnalyticsSegment(label: 'Email', value: 4200, color: _violet),
      AnalyticsSegment(label: 'Referrals', value: 3400, color: _gold),
      AnalyticsSegment(label: 'Embeds', value: 2200, color: _emerald),
    ],

    // ── Top supporters ──
    topSupporters: const [
      RankedItem(rank: 1, title: 'Priya Nair', subtitle: 'Gold supporter', value: '\$1,240', color: _gold, icon: Icons.workspace_premium_rounded),
      RankedItem(rank: 2, title: 'Marcus Reed', subtitle: 'Silver supporter', value: '\$860', color: Color(0xFFC0C0C0), icon: Icons.military_tech_rounded),
      RankedItem(rank: 3, title: 'Sofia Chen', subtitle: 'Bronze supporter', value: '\$620', color: Color(0xFFCD7F32), icon: Icons.emoji_events_rounded),
      RankedItem(rank: 4, title: 'James Wilson', subtitle: 'Supporter', value: '\$420', icon: Icons.favorite_rounded),
      RankedItem(rank: 5, title: 'Aisha Patel', subtitle: 'Supporter', value: '\$310', icon: Icons.favorite_rounded),
    ],
  );
}

const _silver = Color(0xFFC0C0C0);
const _bronze = Color(0xFFCD7F32);
