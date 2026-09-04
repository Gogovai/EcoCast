import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../repositories/admin_repository.dart';
import 'admin_data.dart';

/// The admin repository singleton (override with the mock in tests).
final adminRepositoryProvider = Provider<AdminRepository>((ref) {
  return SupabaseAdminRepository();
});

/// Whether the signed-in user is a moderator-or-above.
final isModeratorProvider = FutureProvider<bool>((ref) async {
  final repo = ref.watch(adminRepositoryProvider);
  return repo.hasAdminPermission('moderator');
});

/// The signed-in user's admin tier, used to gate console sections.
final adminTierProvider = FutureProvider<String?>((ref) async {
  final repo = ref.watch(adminRepositoryProvider);
  return repo.getAdminTier();
});

/// Dashboard KPIs, refreshed by pull-to-refresh.
final adminMetricsProvider = FutureProvider<AdminMetrics>((ref) async {
  return ref.watch(adminRepositoryProvider).getDashboardMetrics();
});

/// User-management search (query family).
final adminUsersProvider =
    FutureProvider.family<List<AdminUser>, String>((ref, query) async {
  return ref
      .watch(adminRepositoryProvider)
      .searchUsers(query: query, limit: 100);
});

/// Pending creator-verification submissions.
final adminVerificationQueueProvider =
    FutureProvider<List<AdminUser>>((ref) async {
  return ref.watch(adminRepositoryProvider).getVerificationQueue();
});

/// Open moderation items.
final adminModerationQueueProvider =
    FutureProvider<List<ModerationItem>>((ref) async {
  return ref.watch(adminRepositoryProvider).getModerationQueue();
});

/// Financial summary + withdrawals.
final adminFinancialsProvider = FutureProvider<AdminFinancials>((ref) async {
  return ref.watch(adminRepositoryProvider).getFinancials();
});

/// Announcements (admin list).
final adminAnnouncementsProvider =
    FutureProvider<List<Announcement>>((ref) async {
  return ref.watch(adminRepositoryProvider).listAnnouncements();
});

/// CMS banners (admin list).
final adminBannersProvider = FutureProvider<List<AdminBanner>>((ref) async {
  return ref.watch(adminRepositoryProvider).listBanners();
});

/// Audit log (super admin).
final adminAuditLogsProvider = FutureProvider<List<AuditLogEntry>>((ref) async {
  return ref.watch(adminRepositoryProvider).getAuditLogs(limit: 100);
});
