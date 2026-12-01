import 'package:ecocast/repositories/legal_repository.dart'
    show LegalRepository;
import 'package:ecocast/core/theme/app_theme.dart';
import 'package:ecocast/features/admin/admin_broadcast_page.dart';
import 'package:ecocast/features/admin/admin_dashboard_page.dart';
import 'package:ecocast/features/admin/admin_data.dart';
import 'package:ecocast/features/admin/admin_financials_page.dart';
import 'package:ecocast/features/admin/admin_hub_page.dart';
import 'package:ecocast/features/admin/admin_moderation_hub.dart';
import 'package:ecocast/features/admin/admin_moderation_page.dart';
import 'package:ecocast/features/admin/admin_provider.dart';
import 'package:ecocast/features/admin/admin_users_page.dart';
import 'package:ecocast/features/admin/creator_applications/creator_applications_admin_page.dart';
import 'package:ecocast/features/admin/dmca/dmca_admin_page.dart';
import 'package:ecocast/features/admin/moderation/content_moderation_admin_page.dart';
import 'package:ecocast/repositories/creator_application_repository.dart'
    show CreatorApplication;
import 'package:ecocast/repositories/dmca_repository.dart' show DmcaNotice;
import 'package:ecocast/repositories/moderation_repository.dart' as moderation;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Legal extends Fake implements LegalRepository {
  @override
  Future<Map<String, int>> getAcceptanceStats() async => {'total': 120};
}

class _Stats extends Fake implements moderation.ModerationRepository {
  @override
  Future<moderation.ModerationStats> getStats() async =>
      moderation.ModerationStats(
        total: 143,
        byStatus: {'pending': 32},
        byPriority: {},
        byContentType: {},
      );
}

const title = 'Community podcast and live event with a long descriptive title';
const user = AdminUser(id: '1', email: 'producer@example.com', fullName: title);
const date = '2026-11-15';
void main() {
  final item = moderation.ModerationItem.fromJson({
    'id': 1,
    'queue_id': 'queue',
    'content_id': 'content',
    'creator_id': 'abc',
    'submission_data': {'title': title},
    'auto_screening_status': 'flagged',
    'created_at': date,
    'updated_at': date,
    'submitted_at': date,
  });
  final application = CreatorApplication.fromJson({
    'id': 1,
    'application_id': 'app',
    'user_id': 'user',
    'legal_name': 'A very long name',
    'display_name': title,
    'category': 'Community events and current affairs',
    'status': 'submitted',
    'created_at': date,
    'updated_at': date,
  });
  final notice = DmcaNotice.fromJson({
    'id': 1,
    'notice_id': 'notice',
    'claimant_name': 'A long claimant name',
    'claimant_email': 'claimant@example.com',
    'infringed_work_description': title,
    'good_faith_belief': true,
    'accuracy_statement': true,
    'perjury_statement': true,
    'claimant_signature': 'Claimant',
    'received_at': date,
    'created_at': date,
    'updated_at': date,
  });
  for (final size in [
    const Size(320, 568),
    const Size(740, 360),
    const Size(390, 844),
    const Size(768, 1024),
    const Size(1280, 720),
  ]) {
    for (final page in const <Widget>[
      AdminHubPage(tier: AdminTier.superAdmin),
      AdminDashboardPage(),
      AdminUsersPage(),
      AdminFinancialsPage(),
      AdminBroadcastPage(),
      AdminModerationPage(),
      AdminModerationHub(),
      CreatorApplicationsAdminPage(),
      DMCAAdminPage(),
      ContentModerationAdminPage(),
    ]) {
      testWidgets('${page.runtimeType} at $size', (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              adminMetricsProvider.overrideWith(
                (_) async => AdminMetrics(
                  dau: 123456,
                  growth: List.generate(
                    14,
                    (i) => GrowthPoint(
                      day: DateTime(2026, 11, i + 1),
                      newUsers: i + 2,
                    ),
                  ),
                ),
              ),
              adminFinancialsProvider.overrideWith(
                (_) async => const AdminFinancials(
                  grossRevenue: 12345678.90,
                  withdrawals: [
                    WithdrawalItem(
                      id: '1',
                      amount: 2500,
                      creatorEmail: 'producer@example.com',
                    ),
                  ],
                ),
              ),
              adminUsersProvider('').overrideWith((_) async => [user]),
              adminVerificationQueueProvider.overrideWith((_) async => [user]),
              adminAnnouncementsProvider.overrideWith(
                (_) async => const [
                  Announcement(id: '1', title: title, body: 'Event update'),
                ],
              ),
              adminBannersProvider.overrideWith(
                (_) async => const [AdminBanner(id: '1', title: title)],
              ),
              adminCreatorApplicationsProvider.overrideWith(
                (_) async => [application],
              ),
              adminContentModerationQueueProvider.overrideWith(
                (_) async => [item],
              ),
              adminDmcaNoticesProvider.overrideWith((_) async => [notice]),
              adminModerationQueueProvider.overrideWith(
                (_) async => [
                  ModerationItem(
                    id: '1',
                    kind: 'comment',
                    reason: title,
                    status: 'pending',
                    createdAt: DateTime(2026),
                  ),
                ],
              ),
              legalRepositoryProvider.overrideWithValue(_Legal()),
              moderation.moderationRepositoryProvider.overrideWithValue(
                _Stats(),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.dark,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.linear(size.width == 390 ? 1.4 : 1),
                ),
                child: child!,
              ),
              home: page,
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull);
        if (page is ContentModerationAdminPage) {
          final actions = ['Approve', 'Reject', 'Changes', 'Details']
              .map(
                (label) => tester.getRect(
                  find
                      .ancestor(
                        of: find.text(label),
                        matching: find.byWidgetPredicate(
                          (w) => w is ButtonStyleButton,
                        ),
                      )
                      .first,
                ),
              )
              .toList();
          for (var i = 0; i < actions.length; i++) {
            for (final other in actions.skip(i + 1)) {
              expect(actions[i].overlaps(other), isFalse);
            }
          }
        }
        if (page is AdminModerationHub) {
          final tabs = tester.widget<TabBar>(find.byType(TabBar)).controller!;
          for (var tab = 1; tab < tabs.length; tab++) {
            tabs.animateTo(tab);
            await tester.pumpAndSettle();
            expect(find.byType(AppBar), findsOneWidget);
            expect(tester.takeException(), isNull);
          }
        }
        if (page is ContentModerationAdminPage) {
          final details = find.text('Details');
          final list = find
              .ancestor(of: details, matching: find.byType(ListView))
              .first;
          for (
            var i = 0;
            details.hitTestable().evaluate().isEmpty && i < 12;
            i++
          ) {
            await tester.drag(list, const Offset(0, -160));
            await tester.pumpAndSettle();
          }
          expect(details.hitTestable(), findsOneWidget);
          await tester.tap(details);
          await tester.pumpAndSettle();
          expect(find.text('Queue ID'), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
        if (page is AdminHubPage) {
          final dashboard = tester.getRect(find.text('Dashboard'));
          final queue = tester.getRect(find.text('Moderation'));
          if (size.width >= 700) {
            expect(dashboard.top, queue.top);
          } else {
            expect(dashboard.top, greaterThan(queue.bottom));
          }
        }
      });
    }
  }
}
