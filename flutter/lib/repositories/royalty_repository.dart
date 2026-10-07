import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/config/supabase_config.dart';

/// Repository for royalty reporting (SoundExchange, ASCAP, BMI, SESAC)
class RoyaltyRepository {
  RoyaltyRepository(this._client);
  final SupabaseClient _client;

  SupabaseClient get client => SupabaseConfig.tryResolveClient() ?? _client;

  /// Generate a royalty report for a period
  Future<RoyaltyReport> generateReport({
    required DateTime periodStart,
    required DateTime periodEnd,
    required RoyaltyReportType type,
  }) async {
    // Check if report already exists
    final existing = await client
        .from('royalty_reports')
        .select()
        .eq('period_start', periodStart.toIso8601String().split('T').first)
        .eq('period_end', periodEnd.toIso8601String().split('T').first)
        .eq('report_type', type.name)
        .maybeSingle();

    if (existing != null) {
      return RoyaltyReport.fromJson(existing);
    }

    // Create new report
    final response = await client.from('royalty_reports').insert({
      'period_start': periodStart.toIso8601String().split('T').first,
      'period_end': periodEnd.toIso8601String().split('T').first,
      'report_type': type.name,
      'status': 'draft',
    }).select().single();

    return RoyaltyReport.fromJson(response);
  }

  /// Get report by ID
  Future<RoyaltyReport?> getReport(String reportId) async {
    final response = await client
        .from('royalty_reports')
        .select('*, track_performances(*)')
        .eq('report_id', reportId)
        .maybeSingle();

    return response != null ? RoyaltyReport.fromJson(response) : null;
  }

  /// List reports
  Future<List<RoyaltyReport>> listReports({
    RoyaltyReportType? type,
    RoyaltyReportStatus? status,
    int limit = 50,
    int offset = 0,
  }) async {
    var query = client.from('royalty_reports').select();

    if (type != null) query = query.eq('report_type', type.name);
    if (status != null) query = query.eq('status', status.name);

    final response = await query
        .order('period_start', ascending: false)
        .range(offset, offset + limit - 1);
    return (response as List).map((e) => RoyaltyReport.fromJson(e)).toList();
  }

  /// Update report with calculated data
  Future<RoyaltyReport> updateReportData({
    required String reportId,
    required int totalPerformances,
    required double totalListeningHours,
    required int uniqueTracksPlayed,
    required int uniqueListeners,
    double? grossRevenueUsd,
    double? netRoyaltyUsd,
  }) async {
    final response = await client
        .from('royalty_reports')
        .update({
          'total_performances': totalPerformances,
          'total_listening_hours': totalListeningHours,
          'unique_tracks_played': uniqueTracksPlayed,
          'unique_listeners': uniqueListeners,
          'gross_revenue_usd': grossRevenueUsd,
          'net_royalty_usd': netRoyaltyUsd,
          'status': 'generated',
          'generated_at': DateTime.now().toIso8601String(),
          'updated_at': DateTime.now().toIso8601String(),
        })
        .eq('report_id', reportId)
        .select()
        .single();

    return RoyaltyReport.fromJson(response);
  }

  /// Add track performance data
  Future<void> addTrackPerformances({
    required String reportId,
    required List<TrackPerformance> performances,
  }) async {
    final data = performances.map((p) => {
      'report_id': reportId,
      'episode_id': p.episodeId,
      'track_isrc': p.trackIsrc,
      'track_title': p.trackTitle,
      'track_artist': p.trackArtist,
      'track_album': p.trackAlbum,
      'performances': p.performances,
      'listening_hours': p.listeningHours,
      'unique_listeners': p.uniqueListeners,
      'territory_code': p.territoryCode,
    }).toList();

    await client.from('track_performances').upsert(data, onConflict: 'report_id,track_isrc');
  }

  /// Submit report (mark as submitted)
  Future<RoyaltyReport> submitReport({
    required String reportId,
    String? soundexchangeConfirmation,
    String? submittedBy,
  }) async {
    final response = await client
        .from('royalty_reports')
        .update({
          'status': 'submitted',
          'submitted_at': DateTime.now().toIso8601String(),
          'submitted_by': submittedBy,
          'soundexchange_confirmation': soundexchangeConfirmation,
          'updated_at': DateTime.now().toIso8601String(),
        })
        .eq('report_id', reportId)
        .select()
        .single();

    return RoyaltyReport.fromJson(response);
  }

  /// Get aggregated streaming data for a period (for report generation)
  Future<AggregatedStreamingData> getAggregatedData({
    required DateTime periodStart,
    required DateTime periodEnd,
  }) async {
    // This would query live_audio_events, episode_plays, etc.
    // Simplified version - real implementation would join multiple tables
    final response = await client.rpc('get_streaming_aggregates', params: {
      'period_start': periodStart.toIso8601String().split('T').first,
      'period_end': periodEnd.toIso8601String().split('T').first,
    });

    return AggregatedStreamingData.fromJson(response as Map<String, dynamic>);
  }

  /// Get track-level data for reporting
  Future<List<TrackPerformance>> getTrackPerformances({
    required DateTime periodStart,
    required DateTime periodEnd,
  }) async {
    final response = await client.rpc('get_track_performances', params: {
      'period_start': periodStart.toIso8601String().split('T').first,
      'period_end': periodEnd.toIso8601String().split('T').first,
    });

    return (response as List).map((e) => TrackPerformance.fromJson(e as Map<String, dynamic>)).toList();
  }
}

/// Royalty Report model
class RoyaltyReport {
  RoyaltyReport({
    required this.id,
    required this.reportId,
    required this.periodStart,
    required this.periodEnd,
    required this.reportType,
    required this.totalPerformances,
    required this.totalListeningHours,
    required this.uniqueTracksPlayed,
    required this.uniqueListeners,
    this.grossRevenueUsd,
    this.netRoyaltyUsd,
    required this.status,
    this.generatedAt,
    this.submittedAt,
    this.submittedBy,
    this.soundexchangeConfirmation,
    this.trackPerformances,
    required this.createdAt,
    required this.updatedAt,
  });

  final int id;
  final String reportId;
  final DateTime periodStart;
  final DateTime periodEnd;
  final RoyaltyReportType reportType;
  final int totalPerformances;
  final double totalListeningHours;
  final int uniqueTracksPlayed;
  final int uniqueListeners;
  final double? grossRevenueUsd;
  final double? netRoyaltyUsd;
  final RoyaltyReportStatus status;
  final DateTime? generatedAt;
  final DateTime? submittedAt;
  final String? submittedBy;
  final String? soundexchangeConfirmation;
  final List<TrackPerformance>? trackPerformances;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory RoyaltyReport.fromJson(Map<String, dynamic> json) => RoyaltyReport(
    id: json['id'] as int,
    reportId: json['report_id'] as String,
    periodStart: DateTime.parse(json['period_start'] as String),
    periodEnd: DateTime.parse(json['period_end'] as String),
    reportType: RoyaltyReportType.values.firstWhere(
      (e) => e.name == json['report_type'],
      orElse: () => RoyaltyReportType.soundexchange,
    ),
    totalPerformances: json['total_performances'] as int? ?? 0,
    totalListeningHours: (json['total_listening_hours'] as num?)?.toDouble() ?? 0.0,
    uniqueTracksPlayed: json['unique_tracks_played'] as int? ?? 0,
    uniqueListeners: json['unique_listeners'] as int? ?? 0,
    grossRevenueUsd: (json['gross_revenue_usd'] as num?)?.toDouble(),
    netRoyaltyUsd: (json['net_royalty_usd'] as num?)?.toDouble(),
    status: RoyaltyReportStatus.values.firstWhere(
      (e) => e.name == json['status'],
      orElse: () => RoyaltyReportStatus.draft,
    ),
    generatedAt: json['generated_at'] != null
        ? DateTime.parse(json['generated_at'] as String)
        : null,
    submittedAt: json['submitted_at'] != null
        ? DateTime.parse(json['submitted_at'] as String)
        : null,
    submittedBy: json['submitted_by'] as String?,
    soundexchangeConfirmation: json['soundexchange_confirmation'] as String?,
    trackPerformances: (json['track_performances'] as List?)?.map((e) => TrackPerformance.fromJson(e as Map<String, dynamic>)).toList(),
    createdAt: DateTime.parse(json['created_at'] as String),
    updatedAt: DateTime.parse(json['updated_at'] as String),
  );
}

/// Track Performance model
class TrackPerformance {
  TrackPerformance({
    required this.id,
    required this.reportId,
    this.episodeId,
    this.trackIsrc,
    required this.trackTitle,
    this.trackArtist,
    this.trackAlbum,
    required this.performances,
    required this.listeningHours,
    required this.uniqueListeners,
    required this.territoryCode,
    required this.createdAt,
    required this.updatedAt,
  });

  final int id;
  final String reportId;
  final String? episodeId;
  final String? trackIsrc;
  final String trackTitle;
  final String? trackArtist;
  final String? trackAlbum;
  final int performances;
  final double listeningHours;
  final int uniqueListeners;
  final String territoryCode;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory TrackPerformance.fromJson(Map<String, dynamic> json) => TrackPerformance(
    id: json['id'] as int,
    reportId: json['report_id'] as String,
    episodeId: json['episode_id'] as String?,
    trackIsrc: json['track_isrc'] as String?,
    trackTitle: json['track_title'] as String,
    trackArtist: json['track_artist'] as String?,
    trackAlbum: json['track_album'] as String?,
    performances: json['performances'] as int? ?? 0,
    listeningHours: (json['listening_hours'] as num?)?.toDouble() ?? 0.0,
    uniqueListeners: json['unique_listeners'] as int? ?? 0,
    territoryCode: json['territory_code'] as String? ?? 'US',
    createdAt: DateTime.parse(json['created_at'] as String),
    updatedAt: DateTime.parse(json['updated_at'] as String),
  );
}

/// Aggregated streaming data for report generation
class AggregatedStreamingData {
  AggregatedStreamingData({
    required this.totalPerformances,
    required this.totalListeningHours,
    required this.uniqueTracksPlayed,
    required this.uniqueListeners,
    required this.byTerritory,
    required this.byContentType,
  });

  final int totalPerformances;
  final double totalListeningHours;
  final int uniqueTracksPlayed;
  final int uniqueListeners;
  final Map<String, TerritoryData> byTerritory;
  final Map<String, int> byContentType;

  factory AggregatedStreamingData.fromJson(Map<String, dynamic> json) => AggregatedStreamingData(
    totalPerformances: json['total_performances'] as int? ?? 0,
    totalListeningHours: (json['total_listening_hours'] as num?)?.toDouble() ?? 0.0,
    uniqueTracksPlayed: json['unique_tracks_played'] as int? ?? 0,
    uniqueListeners: json['unique_listeners'] as int? ?? 0,
    byTerritory: (json['by_territory'] as Map<String, dynamic>?)?.map(
          (k, v) => MapEntry(k, TerritoryData.fromJson(v as Map<String, dynamic>)),
        ) ?? {},
    byContentType: Map<String, int>.from(json['by_content_type'] ?? {}),
  );
}

class TerritoryData {
  TerritoryData({
    required this.performances,
    required this.listeningHours,
    required this.uniqueListeners,
  });

  final int performances;
  final double listeningHours;
  final int uniqueListeners;

  factory TerritoryData.fromJson(Map<String, dynamic> json) => TerritoryData(
    performances: json['performances'] as int? ?? 0,
    listeningHours: (json['listening_hours'] as num?)?.toDouble() ?? 0.0,
    uniqueListeners: json['unique_listeners'] as int? ?? 0,
  );
}

enum RoyaltyReportType {
  soundexchange,
  ascap,
  bmi,
  sesac,
  globalMusicRights,
}

enum RoyaltyReportStatus {
  draft,
  generated,
  reviewed,
  submitted,
  accepted,
  rejected,
}

final royaltyRepositoryProvider = Provider<RoyaltyRepository>((ref) {
  final client = SupabaseConfig.tryResolveClient();
  if (client != null) return RoyaltyRepository(client);
  throw StateError('Supabase not configured');
});