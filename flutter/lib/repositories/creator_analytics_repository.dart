library;

/// Repository interface for Creator Analytics.
///
/// Supabase-backed through the SECURITY DEFINER `get_creator_dashboard` RPC,
/// which aggregates plays, followers, revenue, live sessions, revenue and
/// follower series, top episodes, podcast performance, and top supporters
/// from the creator-economy tables.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config/supabase_config.dart';
import '../core/theme/app_colors.dart';
import '../features/creator/analytics_data.dart';

abstract class CreatorAnalyticsRepository {
  /// Get the complete analytics dashboard data.
  Future<CreatorAnalyticsDashboard> getDashboard();

  /// Get analytics for a specific time range.
  Future<CreatorAnalyticsDashboard> getDashboardForRange(String range);
}

// ── Supabase implementation ────────────────────────────────────────────

/// Supabase-backed implementation.
///
/// Maps the `get_creator_dashboard` RPC result onto the UI dashboard. The
/// RPC covers summary stats, revenue + follower series, top episodes,
/// podcast performance, and top supporters; sections with no backing data
/// yet (hourly/daily listener curves, countries, devices, traffic sources)
/// return empty lists — the page renders its empty state for those.
class SupabaseCreatorAnalyticsRepository implements CreatorAnalyticsRepository {
  SupabaseCreatorAnalyticsRepository({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  static String _rpcRange(String range) => switch (range) {
    'weekly' => 'week',
    'yearly' => 'year',
    'all' => 'all',
    _ => 'month',
  };

  @override
  Future<CreatorAnalyticsDashboard> getDashboard() => _loadDashboard('month');

  @override
  Future<CreatorAnalyticsDashboard> getDashboardForRange(String range) =>
      _loadDashboard(_rpcRange(range));

  Future<CreatorAnalyticsDashboard> _loadDashboard(String range) async {
    final result = await _client.rpc(
      'get_creator_dashboard',
      params: {'p_range': range},
    );
    final data = result is Map
        ? Map<String, dynamic>.from(result)
        : <String, dynamic>{};

    final totalPlays = (data['total_plays'] as num?)?.toInt() ?? 0;
    final followers = (data['followers'] as num?)?.toInt() ?? 0;
    final revenueTotal = (data['revenue_total'] as num?)?.toDouble() ?? 0;
    final sessions = (data['sessions'] as num?)?.toInt() ?? 0;
    final peakListeners = (data['peak_listeners'] as num?)?.toInt() ?? 0;
    final totalReactions = (data['total_reactions'] as num?)?.toInt() ?? 0;

    // Engagement Intel — separate RPC so it degrades gracefully.
    EngagementIntel? engagementIntel;
    try {
      final userId = _client.auth.currentUser?.id;
      if (userId != null) {
        final intelResult = await _client.rpc(
          'get_engagement_intel',
          params: {'p_creator_id': userId, 'p_days': 30},
        );
        if (intelResult is Map) {
          engagementIntel = _parseEngagementIntel(
            Map<String, dynamic>.from(intelResult),
          );
        }
      }
    } catch (_) {
      // Engagement intel is best-effort; never block the dashboard.
    }

    return CreatorAnalyticsDashboard(
      summary: [
        AnalyticsStat(
          label: 'Total Plays',
          value: _formatCount(totalPlays),
          icon: Icons.play_circle_rounded,
          color: AppColors.eco,
        ),
        AnalyticsStat(
          label: 'Total Followers',
          value: _formatCount(followers),
          icon: Icons.person_add_rounded,
          color: AppColors.sky,
        ),
        AnalyticsStat(
          label: 'Earning credits',
          value: '${_formatCreditQuantity(revenueTotal)} credits',
          icon: Icons.toll_rounded,
          color: AppColors.gold,
        ),
        AnalyticsStat(
          label: 'Live Sessions',
          value: _formatCount(sessions),
          icon: Icons.mic_rounded,
          color: AppColors.coral,
        ),
      ],
      dailyListeners: _points(data['daily_listeners']),
      weeklyListeners: _points(data['weekly_listeners']),
      monthlyListeners: _points(data['monthly_listeners']),
      revenue: _points(data['revenue_series']),
      followersGrowth: _points(data['followers_series']),
      podcastPerformance: _points(data['podcast_performance']),
      topEpisodes: _topEpisodes(data['top_episodes']),
      liveStats: LiveStatsOverview(
        totalSessions: sessions,
        totalHours: (data['live_hours'] as num?)?.toDouble() ?? 0,
        peakListeners: peakListeners,
        avgListeners: ((data['avg_listeners'] as num?)?.toDouble() ?? 0)
            .round(),
        totalReactions: totalReactions,
      ),
      avgListeningTime: _points(data['avg_listening_time']),
      countries: const [],
      devices: const [],
      trafficSources: const [],
      topSupporters: _topSupporters(data['top_supporters']),
      episodeComparison: const EpisodeComparison(metrics: []),
      engagementIntel: engagementIntel,
    );
  }

  static List<AnalyticsDataPoint> _points(Object? raw) {
    if (raw is! List) return const [];
    return raw.whereType<Map>().map((e) {
      return AnalyticsDataPoint(
        label: e['label'] as String? ?? '',
        value: (e['value'] as num?)?.toDouble() ?? 0,
      );
    }).toList();
  }

  static List<RankedItem> _topEpisodes(Object? raw) {
    if (raw is! List) return const [];
    return raw.whereType<Map>().map((e) {
      return RankedItem(
        rank: (e['rank'] as num?)?.toInt() ?? 0,
        title: e['title'] as String? ?? '',
        subtitle: e['podcast'] as String? ?? '',
        value: '${_formatCount((e['plays'] as num?)?.toInt() ?? 0)} plays',
        color: AppColors.gold,
      );
    }).toList();
  }

  static List<RankedItem> _topSupporters(Object? raw) {
    if (raw is! List) return const [];
    return raw.whereType<Map>().map((e) {
      return RankedItem(
        rank: (e['rank'] as num?)?.toInt() ?? 0,
        title: e['name'] as String? ?? '',
        subtitle: 'Supporter',
        value:
            '${_formatCreditQuantity((e['value'] as num?)?.toDouble() ?? 0)} credits',
        color: AppColors.eco,
        icon: Icons.workspace_premium_rounded,
      );
    }).toList();
  }

  static EngagementIntel _parseEngagementIntel(Map<String, dynamic> data) {
    final episodesRaw = data['episodes'];
    final episodes = episodesRaw is List
        ? episodesRaw.whereType<Map>().map((e) {
            final pausePointsRaw = e['pause_points'];
            final pausePoints = pausePointsRaw is List
                ? pausePointsRaw.whereType<num>().map((p) => p.toInt()).toList()
                : <int>[];
            return EngagementEpisode(
              episodeId: e['episode_id'] as String? ?? '',
              episodeTitle: e['episode_title'] as String? ?? '',
              totalListeners: (e['total_listeners'] as num?)?.toInt() ?? 0,
              avgConsumptionPct:
                  (e['avg_consumption_pct'] as num?)?.toDouble() ?? 0,
              completionRate: (e['completion_rate'] as num?)?.toDouble() ?? 0,
              avgListenSeconds:
                  (e['avg_listen_seconds'] as num?)?.toDouble() ?? 0,
              skipForwardCount: (e['skip_forward_count'] as num?)?.toInt() ?? 0,
              skipBackwardCount:
                  (e['skip_backward_count'] as num?)?.toInt() ?? 0,
              pausePoints: pausePoints,
            );
          }).toList()
        : <EngagementEpisode>[];

    final summaryRaw = data['summary'];
    final summaryMap = summaryRaw is Map
        ? Map<String, dynamic>.from(summaryRaw)
        : <String, dynamic>{};

    return EngagementIntel(
      episodes: episodes,
      summary: EngagementSummary(
        avgCompletionRate:
            (summaryMap['avg_completion_rate'] as num?)?.toDouble() ?? 0,
        totalEngagementEvents:
            (summaryMap['total_engagement_events'] as num?)?.toInt() ?? 0,
      ),
    );
  }

  static String _formatCount(int count) {
    if (count >= 1000000) {
      return '${(count / 1000000).toStringAsFixed(1)}M';
    }
    if (count >= 1000) {
      return '${(count / 1000).toStringAsFixed(1)}K';
    }
    return '$count';
  }

  static String _formatCreditQuantity(double amount) {
    if (amount >= 1000) return amount.toStringAsFixed(0);
    return amount.toStringAsFixed(2);
  }
}

// ── Riverpod providers ────────────────────────────────────────────────

final creatorAnalyticsRepositoryProvider = Provider<CreatorAnalyticsRepository>(
  (ref) {
    final client = SupabaseConfig.tryResolveClient();
    if (client == null) {
      throw StateError(
        'CreatorAnalyticsRepository requires Supabase. Ensure Supabase.init() completed.',
      );
    }
    return SupabaseCreatorAnalyticsRepository(client: client);
  },
);
