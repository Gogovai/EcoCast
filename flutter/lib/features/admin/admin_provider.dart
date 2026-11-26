import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/supabase_config.dart';
import '../../repositories/admin_repository.dart';
import '../../repositories/authentication_repository.dart';
import '../../repositories/content_report_repository.dart';
import '../../repositories/creator_application_repository.dart';
import '../../repositories/dmca_repository.dart';
import '../../repositories/legal_repository.dart';
import '../../repositories/moderation_repository.dart' as moderation;
import '../../repositories/royalty_repository.dart';
import 'admin_data.dart';

export '../../repositories/admin_repository.dart' show adminRepositoryProvider;

final dmcaRepositoryProvider = Provider<DmcaRepository>((ref) {
  final client = SupabaseConfig.tryResolveClient();
  if (client != null) return DmcaRepository(client);
  throw StateError('Supabase not configured');
});

final contentReportRepositoryProvider = Provider<ContentReportRepository>((ref) {
  final client = SupabaseConfig.tryResolveClient();
  if (client != null) return ContentReportRepository(client);
  throw StateError('Supabase not configured');
});

final creatorApplicationRepositoryProvider = Provider<CreatorApplicationRepository>((ref) {
  final client = SupabaseConfig.tryResolveClient();
  if (client != null) return CreatorApplicationRepository(client);
  throw StateError('Supabase not configured');
});

final moderationRepositoryProvider = Provider<moderation.ModerationRepository>((ref) {
  final client = SupabaseConfig.tryResolveClient();
  if (client != null) return moderation.ModerationRepository(client);
  throw StateError('Supabase not configured');
});

final legalRepositoryProvider = Provider<LegalRepository>((ref) {
  final client = SupabaseConfig.tryResolveClient();
  if (client != null) return LegalRepository(client);
  throw StateError('Supabase not configured');
});

final royaltyRepositoryProvider = Provider<RoyaltyRepository>((ref) {
  final client = SupabaseConfig.tryResolveClient();
  if (client != null) return RoyaltyRepository(client);
  throw StateError('Supabase not configured');
});

enum AdminTier {
  moderator,
  admin,
  superAdmin;

  static AdminTier? fromDatabase(String? value) => switch (value) {
    'moderator' => moderator,
    'admin' => admin,
    'super_admin' => superAdmin,
    _ => null,
  };

  bool allows(AdminTier required) => index >= required.index;
}

/// The signed-in user's admin tier, used to gate console sections.
final adminTierProvider = FutureProvider.autoDispose<String?>((ref) async {
  final userId = ref.watch(currentUserProvider.select((user) => user?.id));
  if (userId == null) return null;
  final repo = ref.watch(adminRepositoryProvider);
  return repo.getAdminTier();
}, retry: (_, _) => null);

/// Dashboard KPIs, refreshed by pull-to-refresh.
final adminMetricsProvider = FutureProvider.autoDispose<AdminMetrics>((ref) async {
  return ref.watch(adminRepositoryProvider).getDashboardMetrics();
});

/// User-management search (query family).
final adminUsersProvider =
    FutureProvider.autoDispose.family<List<AdminUser>, String>((ref, query) async {
  return ref
      .watch(adminRepositoryProvider)
      .searchUsers(query: query, limit: 100);
});

/// Pending creator-verification submissions.
final adminVerificationQueueProvider =
    FutureProvider.autoDispose<List<AdminUser>>((ref) async {
  return ref.watch(adminRepositoryProvider).getVerificationQueue();
});

/// Open moderation items (legacy - use moderationRepositoryProvider instead).
final adminModerationQueueProvider =
    FutureProvider.autoDispose<List<ModerationItem>>((ref) async {
  return ref.watch(adminRepositoryProvider).getModerationQueue();
});

/// Financial summary + withdrawals.
final adminFinancialsProvider = FutureProvider.autoDispose<AdminFinancials>((ref) async {
  return ref.watch(adminRepositoryProvider).getFinancials();
});

/// Announcements (admin list).
final adminAnnouncementsProvider =
    FutureProvider.autoDispose<List<Announcement>>((ref) async {
  return ref.watch(adminRepositoryProvider).listAnnouncements();
});

/// CMS banners (admin list).
final adminBannersProvider = FutureProvider.autoDispose<List<AdminBanner>>((ref) async {
  return ref.watch(adminRepositoryProvider).listBanners();
});

/// Audit log (super admin).
final adminAuditLogsProvider = FutureProvider.autoDispose<List<AuditLogEntry>>((ref) async {
  return ref.watch(adminRepositoryProvider).getAuditLogs(limit: 100);
});

/// Creator applications for admin review.
final adminCreatorApplicationsProvider = FutureProvider.autoDispose<List<CreatorApplication>>((ref) async {
  return ref.watch(creatorApplicationRepositoryProvider).listApplications(limit: 100);
});

/// DMCA notices for admin review.
final adminDmcaNoticesProvider = FutureProvider.autoDispose<List<DmcaNotice>>((ref) async {
  return ref.watch(dmcaRepositoryProvider).listNotices(limit: 100);
});

/// Content reports for admin review.
final adminContentReportsProvider = FutureProvider.autoDispose<List<ContentReport>>((ref) async {
  return ref.watch(contentReportRepositoryProvider).listReports(limit: 100);
});

/// Content moderation queue.
final adminContentModerationQueueProvider = FutureProvider.autoDispose<List<moderation.ModerationItem>>((ref) async {
  return ref.watch(moderationRepositoryProvider).listQueue(limit: 100);
});

/// Legal acceptance statistics.
final adminLegalAcceptancesProvider = FutureProvider.autoDispose<Map<String, int>>((ref) async {
  return ref.watch(legalRepositoryProvider).getAcceptanceStats();
});

/// Royalty reports.
final adminRoyaltyReportsProvider = FutureProvider.autoDispose<List<RoyaltyReport>>((ref) async {
  return ref.watch(royaltyRepositoryProvider).listReports(limit: 100);
});
