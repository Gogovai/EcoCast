import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/config/supabase_config.dart';

/// Repository for content moderation queue
class ModerationRepository {
  ModerationRepository(this._client);
  final SupabaseClient _client;

  SupabaseClient get client => SupabaseConfig.tryResolveClient() ?? _client;

  /// Creator: Get own submissions
  Future<List<ModerationItem>> getMySubmissions({
    ModerationStatus? status,
    int limit = 50,
    int offset = 0,
  }) async {
    final userId = client.auth.currentUser?.id;
    if (userId == null) return [];

    var query = client.from('moderation_queue')
        .select()
        .eq('creator_id', userId);

    if (status != null) query = query.eq('status', status.name);

    final response = await query
        .order('submitted_at', ascending: false)
        .range(offset, offset + limit - 1);
    return (response as List).map((e) => ModerationItem.fromJson(e)).toList();
  }

  /// Creator: Get single submission
  Future<ModerationItem?> getMySubmission(String queueId) async {
    final userId = client.auth.currentUser?.id;
    if (userId == null) return null;

    final response = await client
        .from('moderation_queue')
        .select()
        .eq('queue_id', queueId)
        .eq('creator_id', userId)
        .maybeSingle();

    return response != null ? ModerationItem.fromJson(response) : null;
  }

  /// Admin: List queue items with filters
  Future<List<ModerationItem>> listQueue({
    ModerationStatus? status,
    ModerationPriority? priority,
    ModerationContentType? contentType,
    String? assignedTo,
    int limit = 50,
    int offset = 0,
  }) async {
    var query = client.from('moderation_queue').select();

    if (status != null) query = query.eq('status', status.name);
    if (priority != null) query = query.eq('priority', priority.name);
    if (contentType != null) query = query.eq('content_type', contentType.name);
    if (assignedTo != null) query = query.eq('assigned_to', assignedTo);

    final response = await query
        .order('priority', ascending: false)
        .order('submitted_at', ascending: true)
        .range(offset, offset + limit - 1);
    return (response as List).map((e) => ModerationItem.fromJson(e)).toList();
  }

  /// Admin: Get single item
  Future<ModerationItem?> getItem(String queueId) async {
    final response = await client
        .from('moderation_queue')
        .select()
        .eq('queue_id', queueId)
        .maybeSingle();

    return response != null ? ModerationItem.fromJson(response) : null;
  }

  /// Admin: Claim item for review
  Future<ModerationItem> claimItem(String queueId, [String? reviewerId]) async {
    final response = await client
        .from('moderation_queue')
        .update({
          'status': 'under_review',
          'assigned_to': client.auth.currentUser!.id,
          'updated_at': DateTime.now().toIso8601String(),
        })
        .eq('queue_id', queueId)
        .select()
        .single();

    return ModerationItem.fromJson(response);
  }

  /// Admin: Make decision on item
  Future<ModerationItem> decideItem({
    required String queueId,
    required ModerationDecision decision,
    String? reason,
    String? notes,
    String? reviewedBy,
  }) async {
    final updates = <String, dynamic>{
      'decision': decision == ModerationDecision.requireChanges ? 'require_changes' : decision.name,
      'decision_reason': reason,
      'decision_notes': notes,
      'reviewed_at': DateTime.now().toIso8601String(),
      'reviewed_by': client.auth.currentUser!.id,
      'updated_at': DateTime.now().toIso8601String(),
    };

    switch (decision) {
      case ModerationDecision.approve:
        updates['status'] = 'approved';
        updates['published_at'] = DateTime.now().toIso8601String();
        break;
      case ModerationDecision.reject:
        updates['status'] = 'rejected';
        updates['rejected_at'] = DateTime.now().toIso8601String();
        break;
      case ModerationDecision.requireChanges:
        updates['status'] = 'requires_changes';
        break;
    }

    final response = await client
        .from('moderation_queue')
        .update(updates)
        .eq('queue_id', queueId)
        .select()
        .single();

    return ModerationItem.fromJson(response);
  }

  /// Admin: Update auto-screening results
  Future<ModerationItem> updateAutoScreening({
    required String queueId,
    required AutoScreeningStatus status,
    Map<String, dynamic>? results,
  }) async {
    final response = await client
        .from('moderation_queue')
        .update({
          'auto_screening_status': status.name,
          'auto_screening_results': results,
          'auto_screened_at': DateTime.now().toIso8601String(),
          'updated_at': DateTime.now().toIso8601String(),
          // Auto-approve if passed and no flags
          'status': status == AutoScreeningStatus.passed ? 'auto_approved' : 'pending',
        })
        .eq('queue_id', queueId)
        .select()
        .single();

    return ModerationItem.fromJson(response);
  }

  /// Admin: Get queue statistics
  Future<ModerationStats> getStats() async {
    final response = await client
        .from('moderation_queue')
        .select('status, priority, content_type');

    final data = response as List;
    return ModerationStats(
      total: data.length,
      byStatus: _countBy(data, 'status', ModerationStatus.values.map((e) => e.name).toList()),
      byPriority: _countBy(data, 'priority', ModerationPriority.values.map((e) => e.name).toList()),
      byContentType: _countBy(data, 'content_type', ModerationContentType.values.map((e) => e.name).toList()),
    );
  }

  Map<String, int> _countBy(List data, String field, List<String> keys) {
    final counts = <String, int>{};
    for (final key in keys) counts[key] = 0;
    for (final item in data) {
      final value = item[field] as String?;
      if (value != null && counts.containsKey(value)) {
        counts[value] = (counts[value] ?? 0) + 1;
      }
    }
    return counts;
  }
}

/// Moderation queue item
class ModerationItem {
  ModerationItem({
    required this.id,
    required this.queueId,
    required this.contentType,
    required this.contentId,
    required this.creatorId,
    required this.submittedAt,
    required this.submissionData,
    required this.autoScreeningStatus,
    this.autoScreeningResults,
    this.autoScreenedAt,
    required this.status,
    required this.priority,
    this.assignedTo,
    this.reviewedAt,
    this.reviewedBy,
    this.decision,
    this.decisionReason,
    this.decisionNotes,
    this.publishedAt,
    this.rejectedAt,
    required this.createdAt,
    required this.updatedAt,
  });

  final int id;
  final String queueId;
  final ModerationContentType contentType;
  final String contentId;
  final String creatorId;
  final DateTime submittedAt;
  final Map<String, dynamic> submissionData;
  final AutoScreeningStatus autoScreeningStatus;
  final Map<String, dynamic>? autoScreeningResults;
  final DateTime? autoScreenedAt;
  final ModerationStatus status;
  final ModerationPriority priority;
  final String? assignedTo;
  final DateTime? reviewedAt;
  final String? reviewedBy;
  final ModerationDecision? decision;
  final String? decisionReason;
  final String? decisionNotes;
  final DateTime? publishedAt;
  final DateTime? rejectedAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory ModerationItem.fromJson(Map<String, dynamic> json) => ModerationItem(
    id: json['id'] as int,
    queueId: json['queue_id'] as String,
    contentType: ModerationContentType.values.firstWhere(
      (e) => e.name.toLowerCase() == json['content_type'].toString().replaceAll('_', '').toLowerCase(),
      orElse: () => ModerationContentType.podcast,
    ),
    contentId: json['content_id'] as String,
    creatorId: json['creator_id'] as String,
    submittedAt: DateTime.parse(json['submitted_at'] as String),
    submissionData: Map<String, dynamic>.from(json['submission_data'] ?? {}),
    autoScreeningStatus: AutoScreeningStatus.values.firstWhere(
      (e) => e.name == json['auto_screening_status'],
      orElse: () => AutoScreeningStatus.pending,
    ),
    autoScreeningResults: json['auto_screening_results'] as Map<String, dynamic>?,
    autoScreenedAt: json['auto_screened_at'] != null
        ? DateTime.parse(json['auto_screened_at'] as String)
        : null,
    status: ModerationStatus.values.firstWhere(
      (e) => e.name.toLowerCase() == json['status'].toString().replaceAll('_', '').toLowerCase(),
      orElse: () => ModerationStatus.pending,
    ),
    priority: ModerationPriority.values.firstWhere(
      (e) => e.name == json['priority'],
      orElse: () => ModerationPriority.normal,
    ),
    assignedTo: json['assigned_to'] as String?,
    reviewedAt: json['reviewed_at'] != null
        ? DateTime.parse(json['reviewed_at'] as String)
        : null,
    reviewedBy: json['reviewed_by'] as String?,
    decision: json['decision'] != null
        ? ModerationDecision.values.firstWhere(
            (e) => e.name.toLowerCase() == json['decision'].toString().replaceAll('_', '').toLowerCase(),
            orElse: () => ModerationDecision.approve,
          )
        : null,
    decisionReason: json['decision_reason'] as String?,
    decisionNotes: json['decision_notes'] as String?,
    publishedAt: json['published_at'] != null
        ? DateTime.parse(json['published_at'] as String)
        : null,
    rejectedAt: json['rejected_at'] != null
        ? DateTime.parse(json['rejected_at'] as String)
        : null,
    createdAt: DateTime.parse(json['created_at'] as String),
    updatedAt: DateTime.parse(json['updated_at'] as String),
  );

  /// Get display title from submission data
  String get title {
    switch (contentType) {
      case ModerationContentType.podcast:
        return submissionData['title'] as String? ?? 'Untitled Podcast';
      case ModerationContentType.episode:
        return submissionData['title'] as String? ?? 'Untitled Episode';
      case ModerationContentType.liveRoom:
        return submissionData['title'] as String? ?? 'Untitled Live Room';
    }
  }

  /// Check if item needs manual review
  bool get needsReview =>
      status == ModerationStatus.pending ||
      status == ModerationStatus.underReview ||
      (autoScreeningStatus == AutoScreeningStatus.flagged);
}

enum ModerationContentType {
  podcast,
  episode,
  liveRoom,
}

enum AutoScreeningStatus {
  pending,
  passed,
  flagged,
  error,
}

enum ModerationStatus {
  pending,
  autoApproved,
  underReview,
  approved,
  rejected,
  requiresChanges,
}

enum ModerationPriority {
  low,
  normal,
  high,
  urgent,
}

enum ModerationDecision {
  approve,
  reject,
  requireChanges,
}

/// Statistics for admin dashboard
class ModerationStats {
  ModerationStats({
    required this.total,
    required this.byStatus,
    required this.byPriority,
    required this.byContentType,
  });

  final int total;
  final Map<String, int> byStatus;
  final Map<String, int> byPriority;
  final Map<String, int> byContentType;

  int get pendingCount => byStatus['pending'] ?? 0;
  int get flaggedCount => byStatus['flagged'] ?? 0;
  int get underReviewCount => byStatus['under_review'] ?? 0;
}

final moderationRepositoryProvider = Provider<ModerationRepository>((ref) {
  final client = SupabaseConfig.tryResolveClient();
  if (client != null) return ModerationRepository(client);
  throw StateError('Supabase not configured');
});