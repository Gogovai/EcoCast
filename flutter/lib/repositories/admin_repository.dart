import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config/supabase_config.dart';
import '../features/admin/admin_data.dart';

/// Admin repository contract — every method maps to a Sprint 13 admin RPC.
abstract class AdminRepository {
  /// Whether the signed-in user holds an admin permission tier.
  Future<bool> hasAdminPermission(String tier);

  /// The signed-in user's admin tier ('moderator' | 'admin' | 'super_admin'),
  /// or null when they have no admin permissions at all.
  Future<String?> getAdminTier();

  /// Platform KPIs for the admin dashboard.
  Future<AdminMetrics> getDashboardMetrics();

  /// Searches users by email / username / name.
  Future<List<AdminUser>> searchUsers({String query = '', int limit = 50, int offset = 0});

  /// Changes an app role (listener ↔ creator).
  Future<void> setUserRole(String userId, String role);

  /// Suspends / bans / restores a user.
  Future<void> setUserStatus(String userId, String status, {String? reason});

  /// Grants or revokes an admin tier.
  Future<void> setAdminTier(String userId, {String? tier});

  /// Approves / rejects a creator-verification submission.
  Future<void> reviewVerification(String userId, {required bool approve, String? note});

  /// Pending creator-verification submissions.
  Future<List<AdminUser>> getVerificationQueue();

  /// The moderation queue (open comment + user reports).
  Future<List<ModerationItem>> getModerationQueue({String status = 'open'});

  /// Resolves / removes / dismisses a report.
  Future<void> resolveReport(String id, String kind, String action, {String? note});

  /// Financial summary + recent withdrawals.
  Future<AdminFinancials> getFinancials();

  /// Approves / rejects a withdrawal request.
  Future<void> reviewWithdrawal(String withdrawalId, {required bool approve, String? note});

  /// Creates a platform announcement (broadcast).
  Future<String> createAnnouncement({
    required String title,
    required String body,
    String type = 'announcement',
    String audience = 'all',
  });

  /// Lists announcements (admin view).
  Future<List<Announcement>> listAnnouncements();

  /// Lists CMS banners (admin view).
  Future<List<AdminBanner>> listBanners();

  /// Creates / updates a banner.
  Future<void> saveBanner(AdminBanner banner);

  /// Deletes a banner.
  Future<void> deleteBanner(String id);

  /// Recent audit-log entries (super admin).
  Future<List<AuditLogEntry>> getAuditLogs({int limit = 50, int offset = 0});
}

/// Supabase-backed implementation — maps one-to-one to the Sprint 13 RPCs.
class SupabaseAdminRepository implements AdminRepository {
  SupabaseAdminRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  Future<dynamic> _rpc(String name, [Map<String, dynamic>? params]) =>
      _client.rpc(name, params: params ?? {});

  @override
  Future<bool> hasAdminPermission(String tier) async {
    final result = await _rpc('has_admin_permission', {'p_tier': tier});
    return result as bool? ?? false;
  }

  @override
  Future<String?> getAdminTier() async {
    final result = await _rpc('get_admin_tier');
    return result as String?;
  }

  @override
  Future<AdminMetrics> getDashboardMetrics() async {
    final result = await _rpc('get_admin_dashboard_metrics');
    return AdminMetrics.fromJson(Map<String, dynamic>.from(result as Map));
  }

  @override
  Future<List<AdminUser>> searchUsers({
    String query = '',
    int limit = 50,
    int offset = 0,
  }) async {
    final result = await _rpc('search_admin_users', {
      'p_query': query,
      'p_limit': limit,
      'p_offset': offset,
    });
    final map = Map<String, dynamic>.from(result as Map);
    final rows = (map['rows'] as List?) ?? const [];
    return rows
        .map((e) => AdminUser.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  @override
  Future<void> setUserRole(String userId, String role) async {
    await _rpc('admin_set_role', {'p_user_id': userId, 'p_role': role});
  }

  @override
  Future<void> setUserStatus(String userId, String status, {String? reason}) async {
    await _rpc('admin_set_user_status', {
      'p_user_id': userId,
      'p_status': status,
      'p_reason': reason,
    });
  }

  @override
  Future<void> setAdminTier(String userId, {String? tier}) async {
    await _rpc('admin_set_tier', {'p_user_id': userId, 'p_tier': tier});
  }

  @override
  Future<void> reviewVerification(
    String userId, {
    required bool approve,
    String? note,
  }) async {
    await _rpc('admin_review_verification', {
      'p_user_id': userId,
      'p_approve': approve,
      'p_note': note,
    });
  }

  @override
  Future<List<AdminUser>> getVerificationQueue() async {
    final result = await _rpc('admin_verification_queue', {
      'p_limit': 100,
      'p_offset': 0,
    });
    final rows = (result as List?) ?? const [];
    return rows
        .map((e) => AdminUser.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  @override
  Future<List<ModerationItem>> getModerationQueue({String status = 'open'}) async {
    final result = await _rpc('get_moderation_queue', {
      'p_status': status,
      'p_limit': 100,
      'p_offset': 0,
    });
    final map = Map<String, dynamic>.from(result as Map);
    final comments = (map['comment_reports'] as List?) ?? const [];
    final users = (map['user_reports'] as List?) ?? const [];
    return [
      ...comments
          .map((e) => ModerationItem.fromJson(Map<String, dynamic>.from(e as Map))),
      ...users
          .map((e) => ModerationItem.fromJson(Map<String, dynamic>.from(e as Map))),
    ];
  }

  @override
  Future<void> resolveReport(
    String id,
    String kind,
    String action, {
    String? note,
  }) async {
    await _rpc('admin_resolve_report', {
      'p_report_id': id,
      'p_kind': kind,
      'p_action': action,
      'p_note': note,
    });
  }

  @override
  Future<AdminFinancials> getFinancials() async {
    final result = await _rpc('get_admin_financials');
    return AdminFinancials.fromJson(Map<String, dynamic>.from(result as Map));
  }

  @override
  Future<void> reviewWithdrawal(
    String withdrawalId, {
    required bool approve,
    String? note,
  }) async {
    await _rpc('admin_review_withdrawal', {
      'p_withdrawal_id': withdrawalId,
      'p_approve': approve,
      'p_note': note,
    });
  }

  @override
  Future<String> createAnnouncement({
    required String title,
    required String body,
    String type = 'announcement',
    String audience = 'all',
  }) async {
    final result = await _rpc('admin_create_announcement', {
      'p_title': title,
      'p_body': body,
      'p_type': type,
      'p_audience': audience,
    });
    return result as String? ?? '';
  }

  @override
  Future<List<Announcement>> listAnnouncements() async {
    final result = await _rpc('admin_list_announcements');
    final rows = (result as List?) ?? const [];
    return rows
        .map((e) => Announcement.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  @override
  Future<List<AdminBanner>> listBanners() async {
    final result = await _rpc('admin_list_banners');
    final rows = (result as List?) ?? const [];
    return rows
        .map((e) => AdminBanner.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  @override
  Future<void> saveBanner(AdminBanner banner) async {
    await _rpc('admin_save_banner', {
      'p_id': banner.id.isEmpty ? null : banner.id,
      'p_title': banner.title,
      'p_subtitle': banner.subtitle,
      'p_image_url': banner.imageUrl,
      'p_link_route': banner.linkRoute,
      'p_active': banner.active,
      'p_sort_order': banner.sortOrder,
    });
  }

  @override
  Future<void> deleteBanner(String id) async {
    await _rpc('admin_delete_banner', {'p_id': id});
  }

  @override
  Future<List<AuditLogEntry>> getAuditLogs({
    int limit = 50,
    int offset = 0,
  }) async {
    final result = await _rpc('get_audit_logs', {
      'p_limit': limit,
      'p_offset': offset,
    });
    final rows = (result as List?) ?? const [];
    return rows
        .map((e) => AuditLogEntry.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }
}

// ── Riverpod provider ────────────────────────────────────────────────

final adminRepositoryProvider = Provider<AdminRepository>((ref) {
  final client = SupabaseConfig.tryResolveClient();
  if (client == null) {
    throw StateError(
      'AdminRepository requires Supabase. Ensure Supabase.init() completed.',
    );
  }
  return SupabaseAdminRepository(client: client);
});
