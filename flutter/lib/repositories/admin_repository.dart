import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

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

/// In-memory mock — drives widget tests without a backend.
class MockAdminRepository implements AdminRepository {
  MockAdminRepository({this.adminTier = 'admin'});

  String? adminTier;

  bool failNext = false;

  final AdminMetrics _metrics = AdminMetrics(
    dau: 1240,
    newUsers7d: 96,
    creators: 84,
    podcasts: 210,
    episodes: 980,
    liveNow: 6,
    revenue: 4820.5,
    pendingWithdrawals: 3,
    openReports: 2,
    growth: [
      GrowthPoint(day: DateTime(2026, 8, 1), newUsers: 4),
      GrowthPoint(day: DateTime(2026, 8, 2), newUsers: 7),
      GrowthPoint(day: DateTime(2026, 8, 3), newUsers: 9),
      GrowthPoint(day: DateTime(2026, 8, 4), newUsers: 6),
      GrowthPoint(day: DateTime(2026, 8, 5), newUsers: 11),
      GrowthPoint(day: DateTime(2026, 8, 6), newUsers: 8),
      GrowthPoint(day: DateTime(2026, 8, 7), newUsers: 12),
    ],
  );

  final List<AdminUser> _users = [
    const AdminUser(
      id: 'u1',
      email: 'alice@ecocast.app',
      username: 'alice',
      fullName: 'Alice Creator',
      role: 'creator',
      isVerified: true,
      followers: 1240,
    ),
    const AdminUser(
      id: 'u2',
      email: 'bob@ecocast.app',
      username: 'bob',
      fullName: 'Bob Listener',
      role: 'listener',
    ),
    const AdminUser(
      id: 'u3',
      email: 'carol@ecocast.app',
      username: 'carol',
      fullName: 'Carol Pending',
      role: 'creator',
    ),
  ];

  final List<ModerationItem> _reports = [
    ModerationItem(
      id: 'r1',
      kind: 'comment',
      reason: 'Spam',
      status: 'open',
      createdAt: DateTime.now(),
      reporterName: 'Bob Listener',
      authorName: 'Carol Pending',
      contentPreview: 'Check out my cheap followers site!',
    ),
    ModerationItem(
      id: 'r2',
      kind: 'user',
      reason: 'Harassment',
      status: 'open',
      createdAt: DateTime.now(),
      reporterName: 'Alice Creator',
      reportedName: 'Bob Listener',
    ),
  ];

  final List<WithdrawalItem> _withdrawals = [
    WithdrawalItem(
      id: 'w1',
      amount: 120.0,
      status: 'Pending',
      createdAt: DateTime.now(),
      creatorEmail: 'alice@ecocast.app',
    ),
  ];

  final List<Announcement> _announcements = [
    const Announcement(
      id: 'a1',
      title: 'Welcome to EchoCast',
      body: 'New features every week.',
      createdAt: null,
    ),
  ];

  final List<AdminBanner> _banners = [
    const AdminBanner(id: 'b1', title: 'Summer Listening Sale', active: true),
  ];

  final List<AuditLogEntry> _audit = [
    AuditLogEntry(
      id: 1,
      action: 'user.set_role',
      entityType: 'user',
      entityId: 'u3',
      actorEmail: 'admin@ecocast.app',
      createdAt: DateTime.now(),
    ),
  ];

  void _maybeFail() {
    if (failNext) {
      failNext = false;
      // Throw an Error (not an Exception) so Riverpod 3's FutureProvider
      // retry policy does NOT auto-retry — the failure lands straight in
      // AsyncError so pages can render their error + retry state.
      throw StateError('admin repo down');
    }
  }

  @override
  Future<bool> hasAdminPermission(String tier) async => _tierAllows(adminTier, tier);

  @override
  Future<String?> getAdminTier() async => adminTier;

  /// Tier hierarchy: super_admin ⊇ admin ⊇ moderator.
  static bool _tierAllows(String? actual, String required) {
    if (actual == null) return false;
    switch (required) {
      case 'moderator':
        return actual == 'moderator' || actual == 'admin' || actual == 'super_admin';
      case 'admin':
        return actual == 'admin' || actual == 'super_admin';
      case 'super_admin':
        return actual == 'super_admin';
      default:
        return false;
    }
  }

  @override
  Future<AdminMetrics> getDashboardMetrics() async {
    _maybeFail();
    await Future.delayed(const Duration(milliseconds: 15));
    return _metrics;
  }

  @override
  Future<List<AdminUser>> searchUsers({
    String query = '',
    int limit = 50,
    int offset = 0,
  }) async {
    _maybeFail();
    await Future.delayed(const Duration(milliseconds: 15));
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return _users;
    return _users
        .where((u) =>
            u.email.toLowerCase().contains(q) ||
            (u.username?.toLowerCase().contains(q) ?? false) ||
            u.fullName.toLowerCase().contains(q))
        .toList();
  }

  @override
  Future<void> setUserRole(String userId, String role) async {
    _maybeFail();
    await Future.delayed(const Duration(milliseconds: 15));
    final i = _users.indexWhere((u) => u.id == userId);
    if (i != -1) _users[i] = _users[i].copyWith(role: role);
  }

  @override
  Future<void> setUserStatus(String userId, String status, {String? reason}) async {
    _maybeFail();
    await Future.delayed(const Duration(milliseconds: 15));
    final i = _users.indexWhere((u) => u.id == userId);
    if (i != -1) _users[i] = _users[i].copyWith(status: status);
  }

  @override
  Future<void> setAdminTier(String userId, {String? tier}) async {
    _maybeFail();
    await Future.delayed(const Duration(milliseconds: 15));
    if (tier == null) {
      final i = _users.indexWhere((u) => u.id == userId);
      if (i != -1) {
        _users[i] = AdminUser(
          id: _users[i].id,
          email: _users[i].email,
          username: _users[i].username,
          fullName: _users[i].fullName,
          avatarUrl: _users[i].avatarUrl,
          role: 'listener',
          status: _users[i].status,
          isVerified: _users[i].isVerified,
          followers: _users[i].followers,
          adminTier: null,
          createdAt: _users[i].createdAt,
        );
      }
    }
  }

  @override
  Future<void> reviewVerification(
    String userId, {
    required bool approve,
    String? note,
  }) async {
    _maybeFail();
    await Future.delayed(const Duration(milliseconds: 15));
    final i = _users.indexWhere((u) => u.id == userId);
    if (i != -1) {
      _users[i] = _users[i].copyWith(
        role: approve ? 'creator' : _users[i].role,
        isVerified: approve,
      );
    }
  }

  @override
  Future<List<AdminUser>> getVerificationQueue() async {
    _maybeFail();
    await Future.delayed(const Duration(milliseconds: 15));
    return _users.where((u) => !u.isVerified).toList();
  }

  @override
  Future<List<ModerationItem>> getModerationQueue({String status = 'open'}) async {
    _maybeFail();
    await Future.delayed(const Duration(milliseconds: 15));
    return _reports.where((r) => r.status == status).toList();
  }

  @override
  Future<void> resolveReport(
    String id,
    String kind,
    String action, {
    String? note,
  }) async {
    _maybeFail();
    await Future.delayed(const Duration(milliseconds: 15));
    final i = _reports.indexWhere((r) => r.id == id);
    if (i != -1) {
      _reports[i] = ModerationItem(
        id: _reports[i].id,
        kind: _reports[i].kind,
        reason: _reports[i].reason,
        status: 'resolved',
        createdAt: _reports[i].createdAt,
        reporterName: _reports[i].reporterName,
        authorName: _reports[i].authorName,
        contentPreview: _reports[i].contentPreview,
        contentType: _reports[i].contentType,
        contentId: _reports[i].contentId,
        reportedName: _reports[i].reportedName,
        reportedUsername: _reports[i].reportedUsername,
        reportedRole: _reports[i].reportedRole,
      );
    }
  }

  @override
  Future<AdminFinancials> getFinancials() async {
    _maybeFail();
    await Future.delayed(const Duration(milliseconds: 15));
    return AdminFinancials(
      grossRevenue: 14820.75,
      coinSales: 6230.0,
      giftVolume: 8800,
      platformCut: 2240.25,
      withdrawals: _withdrawals,
    );
  }

  @override
  Future<void> reviewWithdrawal(
    String withdrawalId, {
    required bool approve,
    String? note,
  }) async {
    _maybeFail();
    await Future.delayed(const Duration(milliseconds: 15));
    final i = _withdrawals.indexWhere((w) => w.id == withdrawalId);
    if (i != -1) {
      _withdrawals[i] = WithdrawalItem(
        id: _withdrawals[i].id,
        amount: _withdrawals[i].amount,
        status: approve ? 'Approved' : 'Rejected',
        createdAt: _withdrawals[i].createdAt,
        creatorEmail: _withdrawals[i].creatorEmail,
        creatorUsername: _withdrawals[i].creatorUsername,
        note: _withdrawals[i].note,
        reviewNote: note,
      );
    }
  }

  @override
  Future<String> createAnnouncement({
    required String title,
    required String body,
    String type = 'announcement',
    String audience = 'all',
  }) async {
    _maybeFail();
    await Future.delayed(const Duration(milliseconds: 15));
    final id = 'a${_announcements.length + 1}';
    _announcements.insert(
      0,
      Announcement(
        id: id,
        title: title,
        body: body,
        type: type,
        audience: audience,
        createdAt: DateTime.now(),
      ),
    );
    return id;
  }

  @override
  Future<List<Announcement>> listAnnouncements() async {
    _maybeFail();
    await Future.delayed(const Duration(milliseconds: 15));
    return List.of(_announcements);
  }

  @override
  Future<List<AdminBanner>> listBanners() async {
    _maybeFail();
    await Future.delayed(const Duration(milliseconds: 15));
    return List.of(_banners);
  }

  @override
  Future<void> saveBanner(AdminBanner banner) async {
    _maybeFail();
    await Future.delayed(const Duration(milliseconds: 15));
    final i = _banners.indexWhere((b) => b.id == banner.id);
    if (i != -1) {
      _banners[i] = banner;
    } else {
      _banners.add(banner);
    }
  }

  @override
  Future<void> deleteBanner(String id) async {
    _maybeFail();
    await Future.delayed(const Duration(milliseconds: 15));
    _banners.removeWhere((b) => b.id == id);
  }

  @override
  Future<List<AuditLogEntry>> getAuditLogs({
    int limit = 50,
    int offset = 0,
  }) async {
    _maybeFail();
    await Future.delayed(const Duration(milliseconds: 15));
    return List.of(_audit);
  }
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
