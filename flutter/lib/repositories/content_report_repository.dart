import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/config/supabase_config.dart';

/// Repository for content reports (listener-reported content)
String _dbName(Enum value) => value.name.replaceAllMapped(
  RegExp('[A-Z]'), (m) => '_${m[0]!.toLowerCase()}');

class ContentReportRepository {
  ContentReportRepository(this._client);
  final SupabaseClient _client;

  SupabaseClient get client => SupabaseConfig.tryResolveClient() ?? _client;

  /// Submit a content report (authenticated users)
  Future<ContentReport> submitReport({
    required ReportContentType contentType,
    required String contentId,
    required ReportReason reason,
    String? description,
  }) async {
    final userId = client.auth.currentUser?.id;
    if (userId == null) throw StateError('User not authenticated');

    final response = await client.from('content_reports').insert({
      'reporter_id': userId,
      'content_type': _dbName(contentType),
      'content_id': contentId,
      'reason': _dbName(reason),
      'description': description,
      'status': 'pending',
    }).select().single();

    return ContentReport.fromJson(response);
  }

  /// Get current user's reports
  Future<List<ContentReport>> getMyReports({int limit = 50, int offset = 0}) async {
    final userId = client.auth.currentUser?.id;
    if (userId == null) return [];

    final response = await client
        .from('content_reports')
        .select()
        .eq('reporter_id', userId)
        .order('created_at', ascending: false)
        .range(offset, offset + limit - 1);

    return (response as List).map((e) => ContentReport.fromJson(e)).toList();
  }

  /// Admin: List reports with filters
  Future<List<ContentReport>> listReports({
    bool openOnly = false,
    ReportStatus? status,
    ReportContentType? contentType,
    ReportReason? reason,
    int limit = 50,
    int offset = 0,
  }) async {
    var query = client.from('content_reports').select();

    if (openOnly) query = query.inFilter('status', ['pending','under_review','escalated']);
    if (status != null) query = query.eq('status', _dbName(status));
    if (contentType != null) query = query.eq('content_type', _dbName(contentType));
    if (reason != null) query = query.eq('reason', _dbName(reason));

    final response = await query
        .order('created_at', ascending: false)
        .range(offset, offset + limit - 1);
    return (response as List).map((e) => ContentReport.fromJson(e)).toList();
  }

  /// Admin: Get single report
  Future<ContentReport?> getReport(String reportId) async {
    final response = await client
        .from('content_reports')
        .select()
        .eq('report_id', reportId)
        .maybeSingle();

    return response != null ? ContentReport.fromJson(response) : null;
  }

  /// Admin: Update report status and action
  Future<ContentReport> updateReport({
    required String reportId,
    required ReportStatus status,
    String? actionTaken,
    Map<String, dynamic>? actionDetails,
    String? reviewedBy,
  }) async {
    final updates = <String, dynamic>{
      'status': _dbName(status),
      'updated_at': DateTime.now().toIso8601String(),
    };

    if (status == ReportStatus.actionTaken || status == ReportStatus.dismissed) {
      updates['reviewed_at'] = DateTime.now().toIso8601String();
      updates['reviewed_by'] = client.auth.currentUser!.id;
      updates['action_taken'] = actionTaken;
      if (actionDetails != null) updates['action_details'] = actionDetails;
    } else if (status == ReportStatus.underReview || status == ReportStatus.escalated) {
      updates['reviewed_at'] = DateTime.now().toIso8601String();
      updates['reviewed_by'] = client.auth.currentUser!.id;
    }

    final response = await client
        .from('content_reports')
        .update(updates)
        .eq('report_id', reportId)
        .inFilter('status', ['pending','under_review','escalated'])
        .select()
        .single();

    return ContentReport.fromJson(response);
  }

  /// Get report counts by status (for admin dashboard)
  Future<Map<ReportStatus, int>> getReportCounts() async {
    final response = await client
        .from('content_reports')
        .select('status')
        .then((data) => (data as List).map((e) => e['status'] as String).toList());

    final counts = <ReportStatus, int>{};
    for (final status in ReportStatus.values) {
      counts[status] = response.where((s) => s == _dbName(status)).length;
    }
    return counts;
  }
}

/// Content Report model
class ContentReport {
  ContentReport({
    required this.id,
    required this.reportId,
    required this.reporterId,
    required this.contentType,
    required this.contentId,
    required this.reason,
    this.description,
    required this.status,
    this.reviewedAt,
    this.reviewedBy,
    this.actionTaken,
    this.actionDetails,
    required this.createdAt,
    required this.updatedAt,
  });

  final int id;
  final String reportId;
  final String reporterId;
  final ReportContentType contentType;
  final String contentId;
  final ReportReason reason;
  final String? description;
  final ReportStatus status;
  final DateTime? reviewedAt;
  final String? reviewedBy;
  final String? actionTaken;
  final Map<String, dynamic>? actionDetails;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory ContentReport.fromJson(Map<String, dynamic> json) => ContentReport(
    id: json['id'] as int,
    reportId: json['report_id'] as String,
    reporterId: json['reporter_id'] as String,
    contentType: ReportContentType.values.firstWhere(
      (e) => _dbName(e) == json['content_type'],
      orElse: () => ReportContentType.podcast,
    ),
    contentId: json['content_id'] as String,
    reason: ReportReason.values.firstWhere(
      (e) => _dbName(e) == json['reason'],
      orElse: () => ReportReason.other,
    ),
    description: json['description'] as String?,
    status: ReportStatus.values.firstWhere(
      (e) => _dbName(e) == json['status'],
      orElse: () => ReportStatus.pending,
    ),
    reviewedAt: json['reviewed_at'] != null
        ? DateTime.parse(json['reviewed_at'] as String)
        : null,
    reviewedBy: json['reviewed_by'] as String?,
    actionTaken: json['action_taken'] as String?,
    actionDetails: json['action_details'] as Map<String, dynamic>?,
    createdAt: DateTime.parse(json['created_at'] as String),
    updatedAt: DateTime.parse(json['updated_at'] as String),
  );
}

enum ReportContentType {
  podcast,
  episode,
  liveRoom,
  comment,
  creatorProfile,
}

enum ReportReason {
  copyright,
  explicitContent,
  hateSpeech,
  harassment,
  spam,
  misinformation,
  illegalContent,
  other,
}

enum ReportStatus {
  pending,
  underReview,
  actionTaken,
  dismissed,
  escalated,
}

final contentReportRepositoryProvider = Provider<ContentReportRepository>((ref) {
  final client = SupabaseConfig.tryResolveClient();
  if (client != null) return ContentReportRepository(client);
  throw StateError('Supabase not configured');
});