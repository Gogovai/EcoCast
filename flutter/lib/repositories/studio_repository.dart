import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config/supabase_config.dart';
import '../core/theme/app_colors.dart';
import '../features/creator/studio_data.dart';
import '../features/creator/live_recording_draft_lookup.dart';
import '../features/creator/live_recording_storage.dart';

// Ã¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢Â
// Creator Studio repository Ã¢â‚¬â€ abstract interface + implementations.
//
// Provides all data for the Creator Studio dashboard: overview stats,
// episodes, live sessions, analytics, achievements, notifications,
// transactions, drafts, and scheduled content.
// Ã¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢Â

abstract class StudioRepository {
  /// Dashboard overview with stats, wallet balance, and revenue.
  Future<StudioOverview> getOverview();

  /// Latest published episodes.
  Future<List<StudioEpisode>> getLatestEpisodes();

  /// Latest live sessions.
  Future<List<StudioLiveSession>> getLatestLiveSessions();

  /// Pinned analytics metrics.
  Future<List<PinnedAnalytics>> getPinnedAnalytics();

  /// Weekly analytics chart data.
  Future<List<AnalyticsPoint>> getWeeklyAnalytics();

  /// Creator level and progression.
  Future<CreatorLevel> getCreatorLevel();

  /// Achievements (unlocked and in-progress).
  Future<List<StudioAchievement>> getAchievements();

  /// Verification status.
  Future<VerificationStatus> getVerificationStatus();

  /// Recent notifications.
  Future<List<StudioNotification>> getNotifications();

  /// Recent transactions.
  Future<List<StudioTransaction>> getTransactions();

  /// Draft episodes.
  Future<List<StudioEpisode>> getDrafts();

  /// Scheduled episodes.
  Future<List<StudioEpisode>> getScheduled();

  /// Delete an episode owned by the creator (app-facing `PublicId`).
  /// Returns `true` when a row was actually removed.
  Future<bool> deleteEpisode(int publicId);

  /// Emits whenever dashboard data changed on the backend (new notification,
  /// new follower). Consumers refresh their view on each event.
  Stream<void> get onStudioChanges;

  /// Starts the backend realtime subscription (no-op for the mock).
  void subscribeToChanges();
}

// Ã¢â€â‚¬Ã¢â€â‚¬ Supabase implementation Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

/// Supabase-backed implementation.
///
/// Composes the `get_creator_dashboard` RPC (plays, followers, revenue,
/// sessions, series) with the `get_wallet_snapshot` RPC (balances) and the
/// owner-scoped tables (`podcasts`, `episodes`, `live_audio_rooms`,
/// `creator_profiles`, `notifications`, `wallet_transactions`). Creator
/// level, achievements, and draft/scheduled lists are derived from real
/// metrics Ã¢â‚¬â€ no hardcoded values.
class SupabaseStudioRepository implements StudioRepository {
  SupabaseStudioRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  final _changesController = StreamController<void>.broadcast();
  RealtimeChannel? _changesChannel;

  @override
  Stream<void> get onStudioChanges => _changesController.stream;

  /// Subscribes to realtime changes relevant to the dashboard (new
  /// notifications, new followers). Called once by the studio page; the
  /// channel lives for the repository's lifetime.
  @override
  void subscribeToChanges() {
    if (_changesChannel != null) return;
    _changesChannel = _client
        .channel('studio-dashboard-$_userId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'notifications',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: _userId,
          ),
          callback: (_) => _emitChange(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'user_follows',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'following_id',
            value: _userId,
          ),
          callback: (_) => _emitChange(),
        )
        .subscribe();
  }

  void _emitChange() {
    if (!_changesController.isClosed) _changesController.add(null);
  }

  String get _userId {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw StateError('StudioRepository requires a signed-in user.');
    }
    return user.id;
  }

  // Ã¢â€â‚¬Ã¢â€â‚¬ Shared reads Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  Future<Map<String, dynamic>> _dashboard() async {
    final result = await _client.rpc('get_creator_dashboard');
    return result is Map ? Map<String, dynamic>.from(result) : <String, dynamic>{};
  }

  Future<Map<String, dynamic>> _walletSnapshot() async {
    final result = await _client.rpc('get_wallet_snapshot');
    return result is Map ? Map<String, dynamic>.from(result) : <String, dynamic>{};
  }

  /// Podcasts owned by the current user (id Ã¢â€ â€™ row).
  Future<Map<String, Map<String, dynamic>>> _myPodcasts() async {
    final rows = await _client
        .from('podcasts')
        .select('"Id","PublicId","Title"')
        .eq('CreatorId', _userId);
    return {for (final r in rows) r['Id'] as String: r};
  }

  // Ã¢â€â‚¬Ã¢â€â‚¬ Overview Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  @override
  Future<StudioOverview> getOverview() async {
    final data = await _dashboard();
    final wallet = await _walletSnapshot();
    final plays = (data['total_plays'] as num?)?.toInt() ?? 0;
    final followers = (data['followers'] as num?)?.toInt() ?? 0;
    final revenue = (data['revenue_total'] as num?)?.toDouble() ?? 0;
    final sessions = (data['sessions'] as num?)?.toInt() ?? 0;
    final available = (wallet['available'] as num?)?.toDouble() ?? 0;
    final lifetime = (wallet['lifetime'] as num?)?.toDouble() ?? 0;

    return StudioOverview(
      walletBalance: '\$${_money(available)}',
      revenue: '\$${_money(lifetime)}',
      stats: [
        StudioStat(
          label: 'Total Plays',
          value: _formatCount(plays),
          icon: Icons.play_circle_rounded,
          color: AppColors.eco,
        ),
        StudioStat(
          label: 'Followers',
          value: _formatCount(followers),
          icon: Icons.person_add_rounded,
          color: AppColors.sky,
        ),
        StudioStat(
          label: 'Revenue',
          value: '\$${_money(revenue)}',
          icon: Icons.attach_money_rounded,
          color: AppColors.gold,
        ),
        StudioStat(
          label: 'Live Sessions',
          value: _formatCount(sessions),
          icon: Icons.mic_rounded,
          color: AppColors.coral,
        ),
      ],
    );
  }

  // Ã¢â€â‚¬Ã¢â€â‚¬ Content Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  @override
  Future<List<StudioEpisode>> getLatestEpisodes() async {
    final podcasts = await _myPodcasts();
    final rows = await _client
        .from('episodes')
        .select('"Id","PublicId","PodcastId","Title","PlayCount","Duration","PublishedAt","Status"')
        .eq('CreatorId', _userId)
        .eq('Status', 'published')
        .eq('IsPublished', true)
        .order('"PublishedAt"', ascending: false)
        .limit(8);
    return rows.map((row) {
      final podcast = podcasts[row['PodcastId'] as String? ?? ''];
      return StudioEpisode(
        id: (row['PublicId'] as num).toInt(),
        title: row['Title'] as String? ?? '',
        podcast: podcast?['Title'] as String? ?? 'Standalone episode',
        plays: (row['PlayCount'] as num?)?.toInt() ?? 0,
        duration: _minutesLabel(row['Duration']),
        publishedAt: _date(row['PublishedAt']) ?? DateTime.now(),
      );
    }).toList();
  }

  @override
  Future<List<StudioLiveSession>> getLatestLiveSessions() async {
    final rows = await _client
        .from('live_audio_rooms')
        .select('"Id","PublicId","Title","Category","StartedAt","IsRecording","Status"')
        .eq('HostCreatorId', _userId)
        .order('"StartedAt"', ascending: false)
        .limit(5);
    if (rows.isEmpty) return const [];

    // Peak listeners per room (one batched query).
    final roomIds = rows.map((r) => r['Id'] as String).toList();
    final peaks = <String, int>{};
    final analyticsRows = await _client
        .from('live_room_analytics')
        .select('"RoomId","PeakListeners"')
        .inFilter('RoomId', roomIds);
    for (final a in analyticsRows) {
      peaks[a['RoomId'] as String] = (a['PeakListeners'] as num?)?.toInt() ?? 0;
    }

    return rows.map((row) {
      final status = row['Status'] as String?;
      final live = status == 'live';
      return StudioLiveSession(
        id: (row['PublicId'] as num).toInt(),
        title: row['Title'] as String? ?? '',
        category: row['Category'] as String? ?? '',
        peakListeners: peaks[row['Id'] as String] ?? 0,
        duration: live ? 'LIVE' : '',
        startedAt: _date(row['StartedAt']) ?? DateTime.now(),
        isRecording: row['IsRecording'] as bool? ?? false,
      );
    }).toList();
  }

  // Ã¢â€â‚¬Ã¢â€â‚¬ Analytics Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  @override
  Future<List<PinnedAnalytics>> getPinnedAnalytics() async {
    final data = await _dashboard();
    final plays = (data['total_plays'] as num?)?.toInt() ?? 0;
    final followers = (data['followers'] as num?)?.toInt() ?? 0;
    final revenue = (data['revenue_total'] as num?)?.toDouble() ?? 0;
    final peak = (data['peak_listeners'] as num?)?.toInt() ?? 0;
    // Real trends from the series (latest vs previous point).
    final followersTrend = _trend(_points(data['followers_series']));
    final revenueTrend = _trend(_points(data['revenue_series']));
    return [
      PinnedAnalytics(
        label: 'Plays',
        value: _formatCount(plays),
        trend: '',
        trendUp: true,
        icon: Icons.play_circle_rounded,
        color: AppColors.eco,
      ),
      PinnedAnalytics(
        label: 'Followers',
        value: _formatCount(followers),
        trend: followersTrend,
        trendUp: !followersTrend.startsWith('-'),
        icon: Icons.person_add_rounded,
        color: AppColors.sky,
      ),
      PinnedAnalytics(
        label: 'Revenue',
        value: '\$${_money(revenue)}',
        trend: revenueTrend,
        trendUp: !revenueTrend.startsWith('-'),
        icon: Icons.attach_money_rounded,
        color: AppColors.gold,
      ),
      PinnedAnalytics(
        label: 'Peak Listeners',
        value: _formatCount(peak),
        trend: '',
        trendUp: true,
        icon: Icons.people_rounded,
        color: AppColors.indigo,
      ),
    ];
  }

  /// Series used by the studio weekly chart (revenue buckets).
  static List<AnalyticsPoint> _points(Object? raw) {
    if (raw is! List) return const [];
    return raw.whereType<Map>().map((e) {
      return AnalyticsPoint(
        label: e['label'] as String? ?? '',
        value: (e['value'] as num?)?.toDouble() ?? 0,
      );
    }).toList();
  }

  /// `+12%` / `-4%` / `''` Ã¢â‚¬â€ latest series point vs the previous one.
  static String _trend(List<AnalyticsPoint> series) {
    if (series.length < 2) return '';
    final prev = series[series.length - 2].value;
    final last = series[series.length - 1].value;
    if (prev <= 0) return '';
    final pct = ((last - prev) / prev * 100).round();
    if (pct == 0) return '';
    return '${pct > 0 ? '+' : ''}$pct%';
  }

  @override
  Future<List<AnalyticsPoint>> getWeeklyAnalytics() async {
    final data = await _dashboard();
    final series = data['revenue_series'];
    if (series is! List) return const [];
    return series.whereType<Map>().map((e) {
      return AnalyticsPoint(
        label: e['label'] as String? ?? '',
        value: (e['value'] as num?)?.toDouble() ?? 0,
      );
    }).toList();
  }

  // Ã¢â€â‚¬Ã¢â€â‚¬ Level / achievements Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  @override
  Future<CreatorLevel> getCreatorLevel() async {
    final data = await _dashboard();
    final plays = (data['total_plays'] as num?)?.toInt() ?? 0;

    final (int level, String title, int next) = switch (plays) {
      >= 100000 => (10, 'Icon', plays + 50000),
      >= 50000 => (8, 'Gold Creator', 100000),
      >= 10000 => (6, 'Silver Creator', 50000),
      >= 1000 => (4, 'Rising Creator', 10000),
      _ => (1, 'New Voice', 1000),
    };

    return CreatorLevel(
      level: level,
      title: title,
      xp: plays,
      xpToNext: next,
      color: AppColors.indigo,
      icon: Icons.workspace_premium_rounded,
    );
  }

  @override
  Future<List<StudioAchievement>> getAchievements() async {
    final data = await _dashboard();
    final plays = (data['total_plays'] as num?)?.toInt() ?? 0;
    final followers = (data['followers'] as num?)?.toInt() ?? 0;
    final sessions = (data['sessions'] as num?)?.toInt() ?? 0;
    final episodes = await _publishedEpisodeCount();
    final verified = await _isVerified();

    StudioAchievement build(String id, String title, String description, {required bool unlocked, int? progress, int? maxProgress, IconData icon = Icons.emoji_events_rounded, Color color = AppColors.gold}) {
      return StudioAchievement(
        id: id,
        title: title,
        description: description,
        icon: icon,
        color: color,
        unlockedAt: unlocked ? DateTime.now() : null,
        progress: progress,
        maxProgress: maxProgress,
      );
    }

    return [
      build('first_episode', 'First Episode', 'Publish your first episode', icon: Icons.mic_rounded, color: AppColors.eco, unlocked: episodes > 0),
      build('hundred_followers', '100 Followers', 'Reach 100 followers', icon: Icons.people_rounded, color: AppColors.sky, unlocked: followers >= 100, progress: followers.clamp(0, 100).toInt(), maxProgress: 100),
      build('thousand_plays', '1,000 Plays', 'Reach 1,000 total plays', icon: Icons.play_circle_rounded, color: AppColors.coral, unlocked: plays >= 1000, progress: plays.clamp(0, 1000).toInt(), maxProgress: 1000),
      build('ten_thousand_followers', '10K Followers', 'Reach 10,000 followers', icon: Icons.stars_rounded, color: AppColors.violet, unlocked: followers >= 10000, progress: followers.clamp(0, 10000).toInt(), maxProgress: 10000),
      build('live_master', 'Live Master', 'Host 50 live sessions', icon: Icons.record_voice_over_rounded, color: AppColors.amber, unlocked: sessions >= 50, progress: sessions.clamp(0, 50).toInt(), maxProgress: 50),
      build('verified', 'Verified Creator', 'Get verified', icon: Icons.verified_rounded, color: AppColors.sky, unlocked: verified),
    ];
  }

  Future<int> _publishedEpisodeCount() async {
    final rows = await _client
        .from('episodes')
        .select('"Id"')
        .eq('CreatorId', _userId)
        .eq('IsPublished', true);
    return rows.length;
  }

  Future<bool> _isVerified() async {
    final row = await _client
        .from('creator_profiles')
        .select('is_verified')
        .eq('user_id', _userId)
        .maybeSingle();
    return row?['is_verified'] as bool? ?? false;
  }

  @override
  Future<VerificationStatus> getVerificationStatus() async {
    final verified = await _isVerified();
    return VerificationStatus(
      isVerified: verified,
      level: verified ? 'Verified' : 'Unverified',
      badge: verified ? 'Gold' : '',
    );
  }

  // Ã¢â€â‚¬Ã¢â€â‚¬ Notifications / transactions Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  @override
  Future<List<StudioNotification>> getNotifications() async {
    final rows = await _client
        .from('notifications')
        .select('id,type,body,is_read,created_at')
        .eq('user_id', _userId)
        .order('created_at', ascending: false)
        .limit(10);
    return rows.map((row) {
      final type = row['type'] as String? ?? '';
      final visual = _notificationVisual(type);
      return StudioNotification(
        id: (row['id'] as num).toInt(),
        title: visual.title,
        body: row['body'] as String? ?? '',
        icon: visual.icon,
        color: visual.color,
        timeAgo: _timeAgo(_date(row['created_at'])),
        isRead: row['is_read'] as bool? ?? false,
      );
    }).toList();
  }

  @override
  Future<List<StudioTransaction>> getTransactions() async {
    final wallet = await _client
        .from('creator_wallets')
        .select('"Id"')
        .eq('CreatorId', _userId)
        .maybeSingle();
    final walletId = wallet?['Id'] as String?;
    if (walletId == null) return const [];

    final rows = await _client
        .from('wallet_transactions')
        .select('"Id","TransactionType","Amount","Description","Status","CreatedAt"')
        .eq('WalletId', walletId)
        .order('"CreatedAt"', ascending: false)
        .limit(10);

    return List.generate(rows.length, (i) {
      final row = rows[i];
      final type = row['TransactionType'] as String? ?? '';
      final amount = (row['Amount'] as num?)?.toDouble() ?? 0;
      final positive = type == 'gift' || type == 'referral';
      final visual = _transactionVisual(type);
      return StudioTransaction(
        id: i,
        description: row['Description'] as String? ?? visual.title,
        amount: '${positive ? '+' : '-'}\$${_money(amount)}',
        isPositive: positive,
        date: _shortDate(_date(row['CreatedAt'])),
        icon: visual.icon,
        color: visual.color,
      );
    });
  }

  // Ã¢â€â‚¬Ã¢â€â‚¬ Drafts / scheduled Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  Future<List<StudioEpisode>> _episodesByStatus(String status) async {
    final podcasts = await _myPodcasts();
    final rows = await _client
        .from('episodes')
        .select('"Id","PublicId","PodcastId","Title","PlayCount","Duration","PublishedAt","Status"')
        .eq('CreatorId', _userId)
        .eq('Status', status)
        .order('"UpdatedAt"', ascending: false)
        .limit(20);
    final recordedIds = <int>{};
    if (status == 'draft') {
      try {
        // Owner-scoped live-room metadata identifies genuine saved recordings;
        // do not offer the recording editor for unrelated episode drafts.
        final rooms = await _client
            .from('live_audio_rooms')
            .select('"RecordingMetadata"')
            .eq('HostCreatorId', _userId);
        recordedIds.addAll(recordedDraftIdsFromOwnedRoomRows(rooms));
      } catch (error) {
        // A temporarily unavailable room-metadata lookup must not hide the
        // creator's regular drafts.
        debugPrint('[studio] saved recording lookup failed: $error');
      }
    }
    return rows.map((row) {
      final podcast = podcasts[row['PodcastId'] as String? ?? ''];
      return StudioEpisode(
        id: (row['PublicId'] as num).toInt(),
        isLiveRecording: recordedIds.contains((row['PublicId'] as num).toInt()),
        title: row['Title'] as String? ?? '',
        podcast: podcast?['Title'] as String? ?? 'Standalone episode',
        plays: (row['PlayCount'] as num?)?.toInt() ?? 0,
        duration: _minutesLabel(row['Duration']),
        publishedAt: _date(row['PublishedAt']) ?? DateTime.now(),
        isDraft: status == 'draft',
        isScheduled: status == 'scheduled',
        scheduledFor: _date(row['PublishedAt']),
      );
    }).toList();
  }

  @override
  Future<List<StudioEpisode>> getDrafts() => _episodesByStatus('draft');

  @override
  Future<List<StudioEpisode>> getScheduled() => _episodesByStatus('scheduled');

  @override
  Future<bool> deleteEpisode(int publicId) async {
    // Resolve media only from a row owned by the authenticated creator.
    final episode = await _client
        .from('episodes')
        .select('"AudioUrl","ThumbnailUrl"')
        .eq('PublicId', publicId)
        .eq('CreatorId', _userId)
        .maybeSingle();
    if (episode == null) return false;

    final rows = await _client
        .from('episodes')
        .delete()
        .eq('PublicId', publicId)
        .eq('CreatorId', _userId)
        .select('"PublicId"');
    if (rows.isEmpty) return false;

    // Database deletion is authoritative. Clean up the creator-owned media
    // afterwards; a Storage outage must not make a deleted episode reappear.
    final draftPath = privateRecordingPath(episode['AudioUrl'] as String? ?? '', _userId);
    final audioPath = _ownedStoragePath(episode['AudioUrl'], 'audio');
    final thumbnailPath = _ownedStoragePath(
      episode['ThumbnailUrl'],
      'thumbnails',
    );
    try {
      if (draftPath != null) {
        await _client.storage.from('recording-drafts').remove([draftPath]);
      }
      if (audioPath != null) {
        await _client.storage.from('audio').remove([audioPath]);
      }
      if (thumbnailPath != null) {
        await _client.storage.from('thumbnails').remove([thumbnailPath]);
      }
    } catch (error) {
      debugPrint('[studio] episode media cleanup failed: $error');
    }
    return true;
  }

  String? _ownedStoragePath(Object? rawUrl, String bucket) {
    if (rawUrl is! String || rawUrl.isEmpty) return null;
    final uri = Uri.tryParse(rawUrl);
    if (uri == null) return null;
    final segments = uri.pathSegments;
    final bucketIndex = segments.indexOf(bucket);
    if (bucketIndex < 0 || bucketIndex + 1 >= segments.length) return null;
    final path = segments.skip(bucketIndex + 1).join('/');
    // Only remove files inside the signed-in creator's own folder.
    if (!path.startsWith('$_userId/')) return null;
    return path;
  }

  // Ã¢â€â‚¬Ã¢â€â‚¬ Helpers Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  static DateTime? _date(Object? value) {
    if (value is DateTime) return value.toLocal();
    if (value is String) return DateTime.tryParse(value)?.toLocal();
    return null;
  }

  static String _money(double amount) {
    if (amount >= 1000) return amount.toStringAsFixed(0);
    return amount.toStringAsFixed(2);
  }

  static String _formatCount(int count) {
    if (count >= 1000000) return '${(count / 1000000).toStringAsFixed(1)}M';
    if (count >= 1000) return '${(count / 1000).toStringAsFixed(1)}K';
    return '$count';
  }

  /// Parses a Postgres interval ("00:45:30" or "PT45M30S") into minutes.
  static int _intervalMinutes(Object? value) {
    if (value == null) return 0;
    final s = value.toString();
    if (s.isEmpty) return 0;
    final parts = s.split(':');
    if (parts.length == 3) {
      final h = int.tryParse(parts[0]) ?? 0;
      final m = int.tryParse(parts[1]) ?? 0;
      return h * 60 + m;
    }
    final match = RegExp(r'(\d+)M').firstMatch(s);
    if (match != null) return int.parse(match.group(1)!);
    return 0;
  }

  static String _minutesLabel(Object? value) {
    final minutes = _intervalMinutes(value);
    if (minutes <= 0) return '';
    if (minutes < 60) return '${minutes}m';
    return '${minutes ~/ 60}h ${minutes % 60}m';
  }

  static String _timeAgo(DateTime? time) {
    if (time == null) return '';
    final diff = DateTime.now().difference(time);
    if (diff.inMinutes < 1) return 'now';
    if (diff.inHours < 1) return '${diff.inMinutes}m ago';
    if (diff.inDays < 1) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return '${diff.inDays ~/ 7}w ago';
  }

  static String _shortDate(DateTime? time) {
    if (time == null) return '';
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${months[time.month - 1]} ${time.day}';
  }

  static ({String title, IconData icon, Color color}) _notificationVisual(String type) =>
      switch (type) {
        'follow' => (title: 'New Follower', icon: Icons.person_add_rounded, color: AppColors.eco),
        'gift' => (title: 'Gift Received', icon: Icons.card_giftcard_rounded, color: AppColors.gold),
        'like' => (title: 'New Like', icon: Icons.favorite_rounded, color: AppColors.coral),
        'comment' => (title: 'New Comment', icon: Icons.comment_rounded, color: AppColors.sky),
        'episode' => (title: 'Episode Update', icon: Icons.mic_rounded, color: AppColors.indigo),
        'live' => (title: 'Live Now', icon: Icons.live_tv_rounded, color: AppColors.coralHot),
        'verified' => (title: 'Verification', icon: Icons.verified_rounded, color: AppColors.ecoLight),
        'withdrawal' => (title: 'Withdrawal', icon: Icons.account_balance_rounded, color: AppColors.gold),
        _ => (title: 'Notification', icon: Icons.notifications_rounded, color: AppColors.indigo),
      };

  static ({String title, IconData icon, Color color}) _transactionVisual(String type) =>
      switch (type) {
        'gift' => (title: 'Gift earnings', icon: Icons.card_giftcard_rounded, color: AppColors.gold),
        'withdrawal' => (title: 'Withdrawal', icon: Icons.account_balance_rounded, color: AppColors.coral),
        'topUp' => (title: 'Coins purchase', icon: Icons.monetization_on_rounded, color: AppColors.eco),
        'referral' => (title: 'Referral bonus', icon: Icons.group_add_rounded, color: AppColors.sky),
        _ => (title: 'Transaction', icon: Icons.swap_vert_rounded, color: AppColors.indigo),
      };
}

// Ã¢â€â‚¬Ã¢â€â‚¬ Riverpod providers Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

final studioRepositoryProvider = Provider<StudioRepository>((ref) {
  final client = SupabaseConfig.tryResolveClient();
  if (client != null) {
    return SupabaseStudioRepository(client: client);
  }
  if (!SupabaseConfig.isConfigured) {
    throw StateError('Supabase is not configured. Build with production credentials.');
  }
  throw StateError(
    'Supabase is configured but the client could not be resolved. '
    'Ensure Supabase.init() completed successfully.',
  );
});
