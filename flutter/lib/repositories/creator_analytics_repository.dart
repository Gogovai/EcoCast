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

/// Mock implementation (demo mode / widget tests).
class MockCreatorAnalyticsRepository implements CreatorAnalyticsRepository {
  @override
  Future<CreatorAnalyticsDashboard> getDashboard() async {
    await Future.delayed(const Duration(milliseconds: 80));
    return mockAnalyticsDashboard();
  }

  @override
  Future<CreatorAnalyticsDashboard> getDashboardForRange(String range) async {
    await Future.delayed(const Duration(milliseconds: 60));
    return mockAnalyticsDashboard();
  }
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
  Future<CreatorAnalyticsDashboard> getDashboard() =>
      _loadDashboard('month');

  @override
  Future<CreatorAnalyticsDashboard> getDashboardForRange(String range) =>
      _loadDashboard(_rpcRange(range));

  Future<CreatorAnalyticsDashboard> _loadDashboard(String range) async {
    final result = await _client.rpc('get_creator_dashboard', params: {
      'p_range': range,
    });
    final data = result is Map
        ? Map<String, dynamic>.from(result)
        : <String, dynamic>{};

    final totalPlays = (data['total_plays'] as num?)?.toInt() ?? 0;
    final followers = (data['followers'] as num?)?.toInt() ?? 0;
    final revenueTotal = (data['revenue_total'] as num?)?.toDouble() ?? 0;
    final sessions = (data['sessions'] as num?)?.toInt() ?? 0;
    final peakListeners = (data['peak_listeners'] as num?)?.toInt() ?? 0;
    final totalReactions = (data['total_reactions'] as num?)?.toInt() ?? 0;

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
          label: 'Total Revenue',
          value: '\$${_formatMoney(revenueTotal)}',
          icon: Icons.attach_money_rounded,
          color: AppColors.gold,
        ),
        AnalyticsStat(
          label: 'Live Sessions',
          value: _formatCount(sessions),
          icon: Icons.mic_rounded,
          color: AppColors.coral,
        ),
      ],
      // Audience curves aggregated by the backend from listening_history
      // over the creator's episodes.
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
        avgListeners: ((data['avg_listeners'] as num?)?.toDouble() ?? 0).round(),
        totalReactions: totalReactions,
      ),
      avgListeningTime: _points(data['avg_listening_time']),
      // Countries / devices / traffic sources are not tracked in the schema
      // yet — the page renders its empty state for these.
      countries: const [],
      devices: const [],
      trafficSources: const [],
      topSupporters: _topSupporters(data['top_supporters']),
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
        value: '\$${_formatMoney((e['value'] as num?)?.toDouble() ?? 0)}',
        color: AppColors.eco,
        icon: Icons.workspace_premium_rounded,
      );
    }).toList();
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

  static String _formatMoney(double amount) {
    if (amount >= 1000) return amount.toStringAsFixed(0);
    return amount.toStringAsFixed(2);
  }
}

// ── Riverpod providers ────────────────────────────────────────────────

final creatorAnalyticsRepositoryProvider =
    Provider<CreatorAnalyticsRepository>((ref) {
  final client = SupabaseConfig.tryResolveClient();
  if (client != null) {
    return SupabaseCreatorAnalyticsRepository(client: client);
  }
  if (!SupabaseConfig.isConfigured) {
    return MockCreatorAnalyticsRepository();
  }
  throw StateError(
    'Supabase is configured but the client could not be resolved. '
    'Ensure Supabase.init() completed successfully.',
  );
});
