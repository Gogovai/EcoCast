// ═══════════════════════════════════════════════════════════════════════
// Admin domain models — mapped from the Sprint 13 admin RPCs.
// ═══════════════════════════════════════════════════════════════════════

/// A growth-series point for the dashboard chart.
class GrowthPoint {
  const GrowthPoint({required this.day, required this.newUsers});

  final DateTime day;
  final int newUsers;

  factory GrowthPoint.fromJson(Map<String, dynamic> json) => GrowthPoint(
        day: DateTime.tryParse((json['day'] as String?) ?? '') ??
            DateTime.now(),
        newUsers: ((json['new_users'] as num?) ?? 0).toInt(),
      );
}

/// Platform KPIs for the admin dashboard.
class AdminMetrics {
  const AdminMetrics({
    this.dau = 0,
    this.newUsers7d = 0,
    this.creators = 0,
    this.podcasts = 0,
    this.episodes = 0,
    this.liveNow = 0,
    this.revenue = 0,
    this.pendingWithdrawals = 0,
    this.openReports = 0,
    this.growth = const [],
  });

  final int dau;
  final int newUsers7d;
  final int creators;
  final int podcasts;
  final int episodes;
  final int liveNow;
  final double revenue;
  final int pendingWithdrawals;
  final int openReports;
  final List<GrowthPoint> growth;

  factory AdminMetrics.fromJson(Map<String, dynamic> json) {
    final growth = (json['growth'] as List?)
            ?.map((e) => GrowthPoint.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList() ??
        const <GrowthPoint>[];
    return AdminMetrics(
      dau: ((json['dau'] as num?) ?? 0).toInt(),
      newUsers7d: ((json['new_users_7d'] as num?) ?? 0).toInt(),
      creators: ((json['creators'] as num?) ?? 0).toInt(),
      podcasts: ((json['podcasts'] as num?) ?? 0).toInt(),
      episodes: ((json['episodes'] as num?) ?? 0).toInt(),
      liveNow: ((json['live_now'] as num?) ?? 0).toInt(),
      revenue: ((json['revenue'] as num?) ?? 0).toDouble(),
      pendingWithdrawals: ((json['pending_withdrawals'] as num?) ?? 0).toInt(),
      openReports: ((json['open_reports'] as num?) ?? 0).toInt(),
      growth: growth,
    );
  }
}

/// A user row in the admin user-management list.
class AdminUser {
  const AdminUser({
    required this.id,
    required this.email,
    this.username,
    this.fullName = '',
    this.avatarUrl,
    this.role = 'listener',
    this.status = 'active',
    this.isVerified = false,
    this.followers = 0,
    this.adminTier,
    this.createdAt,
  });

  final String id;
  final String email;
  final String? username;
  final String fullName;
  final String? avatarUrl;
  final String role;
  final String status;
  final bool isVerified;
  final int followers;
  final String? adminTier;
  final DateTime? createdAt;

  bool get isAdmin => adminTier != null;

  factory AdminUser.fromJson(Map<String, dynamic> json) => AdminUser(
        id: (json['id'] as String?) ?? '',
        email: (json['email'] as String?) ?? '',
        username: json['username'] as String?,
        fullName: (json['full_name'] as String?) ?? '',
        avatarUrl: json['avatar_url'] as String?,
        role: (json['role'] as String?) ?? 'listener',
        status: (json['status'] as String?) ?? 'active',
        isVerified: (json['is_verified'] as bool?) ?? false,
        followers: ((json['followers'] as num?) ?? 0).toInt(),
        adminTier: json['admin_tier'] as String?,
        createdAt: DateTime.tryParse((json['created_at'] as String?) ?? ''),
      );

  String get displayName =>
      fullName.isNotEmpty ? fullName : (username ?? email.split('@').first);

  AdminUser copyWith({String? role, String? status, bool? isVerified}) =>
      AdminUser(
        id: id,
        email: email,
        username: username,
        fullName: fullName,
        avatarUrl: avatarUrl,
        role: role ?? this.role,
        status: status ?? this.status,
        isVerified: isVerified ?? this.isVerified,
        followers: followers,
        adminTier: adminTier,
        createdAt: createdAt,
      );
}

/// A single moderation item (comment report or user report).
class ModerationItem {
  const ModerationItem({
    required this.id,
    required this.kind,
    required this.reason,
    required this.status,
    required this.createdAt,
    this.reporterName,
    this.authorName,
    this.contentPreview,
    this.contentType,
    this.contentId,
    this.reportedName,
    this.reportedUsername,
    this.reportedRole,
  });

  final String id;
  final String kind; // 'comment' | 'user'
  final String reason;
  final String status;
  final DateTime createdAt;
  final String? reporterName;
  final String? authorName;
  final String? contentPreview;
  final String? contentType;
  final String? contentId;
  final String? reportedName;
  final String? reportedUsername;
  final String? reportedRole;

  factory ModerationItem.fromJson(Map<String, dynamic> json) {
    final kind = (json['kind'] as String?) ?? 'comment';
    return ModerationItem(
      id: (json['id'] as String?) ?? '',
      kind: kind,
      reason: (json['reason'] as String?) ?? '',
      status: (json['status'] as String?) ?? 'open',
      createdAt:
          DateTime.tryParse((json['created_at'] as String?) ?? '') ??
              DateTime.now(),
      reporterName: json['reporter_name'] as String?,
      authorName: json['author_name'] as String?,
      contentPreview: json['content_preview'] as String?,
      contentType: json['content_type'] as String?,
      contentId: json['content_id'] as String?,
      reportedName: json['reported_name'] as String?,
      reportedUsername: json['reported_username'] as String?,
      reportedRole: json['reported_role'] as String?,
    );
  }
}

/// Admin financial summary.
class AdminFinancials {
  const AdminFinancials({
    this.grossRevenue = 0,
    this.coinSales = 0,
    this.giftVolume = 0,
    this.platformCut = 0,
    this.withdrawals = const [],
  });

  final double grossRevenue;
  final double coinSales;
  final double giftVolume;
  final double platformCut;
  final List<WithdrawalItem> withdrawals;

  factory AdminFinancials.fromJson(Map<String, dynamic> json) {
    final withdrawals = (json['withdrawals'] as List?)
            ?.map(
              (e) => WithdrawalItem.fromJson(Map<String, dynamic>.from(e as Map)),
            )
            .toList() ??
        const <WithdrawalItem>[];
    return AdminFinancials(
      grossRevenue: ((json['gross_revenue'] as num?) ?? 0).toDouble(),
      coinSales: ((json['coin_sales'] as num?) ?? 0).toDouble(),
      giftVolume: ((json['gift_volume'] as num?) ?? 0).toDouble(),
      platformCut: ((json['platform_cut'] as num?) ?? 0).toDouble(),
      withdrawals: withdrawals,
    );
  }
}

class WithdrawalItem {
  const WithdrawalItem({
    this.currency = 'USD',
    required this.id,
    this.amount = 0,
    this.status = 'Pending',
    this.createdAt,
    this.creatorEmail,
    this.creatorUsername,
    this.note,
    this.reviewNote,
  });

  final String id;
  final double amount;
  final String status;
  final DateTime? createdAt;
  final String? creatorEmail;
  final String? creatorUsername;
  final String? note;
  final String? reviewNote;

  final String currency;

  factory WithdrawalItem.fromJson(Map<String, dynamic> json) =>
      WithdrawalItem(
        currency: json['Currency'] as String? ?? 'USD',
        id: (json['Id'] as String?) ?? '',
        amount: ((json['Amount'] as num?) ?? 0).toDouble(),
        status: (json['Status'] as String?) ?? 'Pending',
        createdAt: DateTime.tryParse((json['CreatedAt'] as String?) ?? ''),
        creatorEmail: json['creator_email'] as String?,
        creatorUsername: json['creator_username'] as String?,
        note: json['Note'] as String?,
        reviewNote: json['ReviewNote'] as String?,
      );
}

/// A platform announcement (broadcast).
class Announcement {
  const Announcement({
    required this.id,
    required this.title,
    required this.body,
    this.type = 'announcement',
    this.audience = 'all',
    this.active = true,
    this.createdAt,
  });

  final String id;
  final String title;
  final String body;
  final String type;
  final String audience;
  final bool active;
  final DateTime? createdAt;

  factory Announcement.fromJson(Map<String, dynamic> json) => Announcement(
        id: (json['id'] as String?) ?? '',
        title: (json['title'] as String?) ?? '',
        body: (json['body'] as String?) ?? '',
        type: (json['type'] as String?) ?? 'announcement',
        audience: (json['audience'] as String?) ?? 'all',
        active: (json['active'] as bool?) ?? true,
        createdAt: DateTime.tryParse((json['created_at'] as String?) ?? ''),
      );
}

/// A CMS banner.
class AdminBanner {
  const AdminBanner({
    required this.id,
    required this.title,
    this.subtitle,
    this.imageUrl,
    this.linkRoute,
    this.active = true,
    this.sortOrder = 0,
    this.createdAt,
  });

  final String id;
  final String title;
  final String? subtitle;
  final String? imageUrl;
  final String? linkRoute;
  final bool active;
  final int sortOrder;
  final DateTime? createdAt;

  factory AdminBanner.fromJson(Map<String, dynamic> json) => AdminBanner(
        id: (json['id'] as String?) ?? '',
        title: (json['title'] as String?) ?? '',
        subtitle: json['subtitle'] as String?,
        imageUrl: json['image_url'] as String?,
        linkRoute: json['link_route'] as String?,
        active: (json['active'] as bool?) ?? true,
        sortOrder: ((json['sort_order'] as num?) ?? 0).toInt(),
        createdAt: DateTime.tryParse((json['created_at'] as String?) ?? ''),
      );
}

/// An audit log entry.
class AuditLogEntry {
  const AuditLogEntry({
    required this.id,
    required this.action,
    this.entityType,
    this.entityId,
    this.details = const {},
    this.createdAt,
    this.actorEmail,
  });

  final int id;
  final String action;
  final String? entityType;
  final String? entityId;
  final Map<String, dynamic> details;
  final DateTime? createdAt;
  final String? actorEmail;

  factory AuditLogEntry.fromJson(Map<String, dynamic> json) => AuditLogEntry(
        id: ((json['id'] as num?) ?? 0).toInt(),
        action: (json['action'] as String?) ?? '',
        entityType: json['entity_type'] as String?,
        entityId: json['entity_id'] as String?,
        details: Map<String, dynamic>.from(
          (json['details'] as Map?) ?? const {},
        ),
        createdAt: DateTime.tryParse((json['created_at'] as String?) ?? ''),
        actorEmail: json['actor_email'] as String?,
      );
}
