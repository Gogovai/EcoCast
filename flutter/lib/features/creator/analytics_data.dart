library;

/// Data models for Creator Analytics.
///
/// No backend — repository interfaces only. Ready for Supabase integration.

import 'package:flutter/material.dart';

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
// Engagement Intel
// ═══════════════════════════════════════════════════════════════════

/// Per-episode engagement data from the `get_engagement_intel` RPC.
class EngagementEpisode {
  const EngagementEpisode({
    required this.episodeId,
    required this.episodeTitle,
    required this.totalListeners,
    required this.avgConsumptionPct,
    required this.completionRate,
    required this.avgListenSeconds,
    required this.skipForwardCount,
    required this.skipBackwardCount,
    required this.pausePoints,
  });

  final String episodeId;
  final String episodeTitle;
  final int totalListeners;
  final double avgConsumptionPct;
  final double completionRate;
  final double avgListenSeconds;
  final int skipForwardCount;
  final int skipBackwardCount;
  final List<int> pausePoints;
}

/// Aggregate engagement summary.
class EngagementSummary {
  const EngagementSummary({
    required this.avgCompletionRate,
    required this.totalEngagementEvents,
  });

  final double avgCompletionRate;
  final int totalEngagementEvents;
}

/// Full engagement intel payload.
class EngagementIntel {
  const EngagementIntel({
    required this.episodes,
    required this.summary,
  });

  final List<EngagementEpisode> episodes;
  final EngagementSummary summary;
}

/// A single metric in the episode comparison section.
class EpisodeComparisonMetric {
  const EpisodeComparisonMetric({
    required this.label,
    required this.latest,
    required this.avg10,
    required this.avg50,
  });

  final String label;
  final String latest;
  final String avg10;
  final String avg50;
}

/// Episode comparison data (latest vs avg of last 10 vs avg of last 50).
class EpisodeComparison {
  const EpisodeComparison({
    required this.metrics,
  });

  final List<EpisodeComparisonMetric> metrics;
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
    required this.episodeComparison,
    this.engagementIntel,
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
  final EpisodeComparison episodeComparison;
  final EngagementIntel? engagementIntel;
}

