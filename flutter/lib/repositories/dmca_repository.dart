import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../core/config/supabase_config.dart';

/// Repository for DMCA notice management (admin-only operations)
class DmcaRepository {
  DmcaRepository(this._client);
  final SupabaseClient _client;

  SupabaseClient get client => SupabaseConfig.tryResolveClient() ?? _client;

  /// Submit a new DMCA takedown notice (public endpoint)
  Future<DmcaNotice> submitNotice({
    required String claimantName,
    required String claimantEmail,
    String? claimantAddress,
    String? claimantPhone,
    required String infringedWorkDescription,
    required List<String> infringedWorkUrls,
    required List<String> infringingMaterialUrls,
    required bool goodFaithBelief,
    required bool accuracyStatement,
    required bool perjuryStatement,
    required String claimantSignature,
  }) async {
    final response = await client.from('dmca_notices').insert({
      'claimant_name': claimantName,
      'claimant_email': claimantEmail,
      'claimant_address': claimantAddress,
      'claimant_phone': claimantPhone,
      'infringed_work_description': infringedWorkDescription,
      'infringed_work_urls': infringedWorkUrls,
      'infringing_material_urls': infringingMaterialUrls,
      'good_faith_belief': goodFaithBelief,
      'accuracy_statement': accuracyStatement,
      'perjury_statement': perjuryStatement,
      'claimant_signature': claimantSignature,
      'status': 'received',
    }).select().single();

    return DmcaNotice.fromJson(response);
  }

  /// Admin: List notices with filters
  Future<List<DmcaNotice>> listNotices({
    DmcaStatus? status,
    int limit = 50,
    int offset = 0,
  }) async {
    var query = client.from('dmca_notices').select();

    if (status != null) {
      query = query.eq('status', status.name);
    }

    final response = await query
        .order('received_at', ascending: false)
        .range(offset, offset + limit - 1);
    return (response as List).map((e) => DmcaNotice.fromJson(e)).toList();
  }

  /// Admin: Get single notice
  Future<DmcaNotice?> getNotice(String noticeId) async {
    final response = await client
        .from('dmca_notices')
        .select()
        .eq('notice_id', noticeId)
        .maybeSingle();

    return response != null ? DmcaNotice.fromJson(response) : null;
  }

  /// Admin: Update notice status and action
  Future<DmcaNotice> updateNotice({
    required String noticeId,
    required DmcaStatus status,
    String? actionTaken,
    String? processedBy,
  }) async {
    final updates = <String, dynamic>{
      'status': status.name,
      'updated_at': DateTime.now().toIso8601String(),
    };

    if (status == DmcaStatus.actionTaken) {
      updates['processed_at'] = DateTime.now().toIso8601String();
      updates['action_taken'] = actionTaken;
      updates['processed_by'] = client.auth.currentUser!.id;
    }

    if (status == DmcaStatus.restored) {
      updates['restored_at'] = DateTime.now().toIso8601String();
      updates['restored_by'] = client.auth.currentUser!.id;
    }

    final response = await client
        .from('dmca_notices')
        .update(updates)
        .eq('notice_id', noticeId)
        .select()
        .single();

    return DmcaNotice.fromJson(response);
  }

  /// Submit counter-notification
  Future<DmcaNotice> submitCounterNotification({
    required String noticeId,
    required String content,
    required String signature,
    required bool consent,
  }) async {
    final response = await client
        .from('dmca_notices')
        .update({
          'counter_notification_id': Uuid().v4(),
          'counter_notification_received_at': DateTime.now().toIso8601String(),
          'counter_notification_content': content,
          'counter_notification_signature': signature,
          'counter_notification_consent': consent,
          'status': 'counter_notified',
          'restoration_deadline': DateTime.now().add(const Duration(days: 14)).toIso8601String(),
          'updated_at': DateTime.now().toIso8601String(),
        })
        .eq('notice_id', noticeId)
        .select()
        .single();

    return DmcaNotice.fromJson(response);
  }

  /// Admin: Restore content after counter-notification
  Future<DmcaNotice> restoreContent({
    required String noticeId,
    String? restoredBy,
  }) async {
    final response = await client
        .from('dmca_notices')
        .update({
          'status': 'restored',
          'restored_at': DateTime.now().toIso8601String(),
          'restored_by': client.auth.currentUser!.id,
          'updated_at': DateTime.now().toIso8601String(),
        })
        .eq('notice_id', noticeId)
        .select()
        .single();

    return DmcaNotice.fromJson(response);
  }
}

/// DMCA Notice model
class DmcaNotice {
  DmcaNotice({
    required this.id,
    required this.noticeId,
    required this.status,
    required this.claimantName,
    required this.claimantEmail,
    this.claimantAddress,
    this.claimantPhone,
    required this.infringedWorkDescription,
    required this.infringedWorkUrls,
    required this.infringingMaterialUrls,
    required this.goodFaithBelief,
    required this.accuracyStatement,
    required this.perjuryStatement,
    required this.claimantSignature,
    required this.receivedAt,
    this.processedAt,
    this.processedBy,
    this.actionTaken,
    this.counterNotificationId,
    this.counterNotificationReceivedAt,
    this.counterNotificationContent,
    this.counterNotificationSignature,
    this.counterNotificationConsent,
    this.restorationDeadline,
    this.restoredAt,
    this.restoredBy,
    required this.createdAt,
    required this.updatedAt,
  });

  final int id;
  final String noticeId;
  final DmcaStatus status;
  final String claimantName;
  final String claimantEmail;
  final String? claimantAddress;
  final String? claimantPhone;
  final String infringedWorkDescription;
  final List<String> infringedWorkUrls;
  final List<String> infringingMaterialUrls;
  final bool goodFaithBelief;
  final bool accuracyStatement;
  final bool perjuryStatement;
  final String claimantSignature;
  final DateTime receivedAt;
  final DateTime? processedAt;
  final String? processedBy;
  final String? actionTaken;
  final String? counterNotificationId;
  final DateTime? counterNotificationReceivedAt;
  final String? counterNotificationContent;
  final String? counterNotificationSignature;
  final bool? counterNotificationConsent;
  final DateTime? restorationDeadline;
  final DateTime? restoredAt;
  final String? restoredBy;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory DmcaNotice.fromJson(Map<String, dynamic> json) => DmcaNotice(
    id: json['id'] as int,
    noticeId: json['notice_id'] as String,
    status: DmcaStatus.values.firstWhere(
      (e) => e.name == json['status'],
      orElse: () => DmcaStatus.received,
    ),
    claimantName: json['claimant_name'] as String,
    claimantEmail: json['claimant_email'] as String,
    claimantAddress: json['claimant_address'] as String?,
    claimantPhone: json['claimant_phone'] as String?,
    infringedWorkDescription: json['infringed_work_description'] as String,
    infringedWorkUrls: List<String>.from(json['infringed_work_urls'] ?? []),
    infringingMaterialUrls: List<String>.from(json['infringing_material_urls'] ?? []),
    goodFaithBelief: json['good_faith_belief'] as bool,
    accuracyStatement: json['accuracy_statement'] as bool,
    perjuryStatement: json['perjury_statement'] as bool,
    claimantSignature: json['claimant_signature'] as String,
    receivedAt: DateTime.parse(json['received_at'] as String),
    processedAt: json['processed_at'] != null
        ? DateTime.parse(json['processed_at'] as String)
        : null,
    processedBy: json['processed_by'] as String?,
    actionTaken: json['action_taken'] as String?,
    counterNotificationId: json['counter_notification_id'] as String?,
    counterNotificationReceivedAt: json['counter_notification_received_at'] != null
        ? DateTime.parse(json['counter_notification_received_at'] as String)
        : null,
    counterNotificationContent: json['counter_notification_content'] as String?,
    counterNotificationSignature: json['counter_notification_signature'] as String?,
    counterNotificationConsent: json['counter_notification_consent'] as bool?,
    restorationDeadline: json['restoration_deadline'] != null
        ? DateTime.parse(json['restoration_deadline'] as String)
        : null,
    restoredAt: json['restored_at'] != null
        ? DateTime.parse(json['restored_at'] as String)
        : null,
    restoredBy: json['restored_by'] as String?,
    createdAt: DateTime.parse(json['created_at'] as String),
    updatedAt: DateTime.parse(json['updated_at'] as String),
  );
}

enum DmcaStatus {
  received,
  underReview,
  actionTaken,
  counterNotified,
  restored,
  closed,
}

final dmcaRepositoryProvider = Provider<DmcaRepository>((ref) {
  final client = SupabaseConfig.tryResolveClient();
  if (client != null) return DmcaRepository(client);
  throw StateError('Supabase not configured');
});