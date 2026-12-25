import 'package:ecocast/features/admin/admin_hub_page.dart';
import 'dart:async';

import 'package:ecocast/core/router/app_router.dart';
import 'package:ecocast/core/router/app_routes.dart';
import 'package:ecocast/core/services/app_user.dart';
import 'package:ecocast/features/admin/admin_data.dart';
import 'package:ecocast/repositories/admin_repository.dart';
import 'package:ecocast/repositories/authentication_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _creator = AppUser(
  id: 'creator-account',
  email: 'creator@example.com',
  fullName: 'Creator',
  role: UserRole.creator,
);

class _Auth extends AuthUserNotifier {
  @override
  Stream<AppUser?> build() => const Stream.empty();

  void signIn() => state = const AsyncData(_creator);
}

class _Admin extends Fake implements AdminRepository {
  Future<String?> Function() tier = () async => 'super_admin';
  int metricsRequests = 0;

  @override
  Future<String?> getAdminTier() => tier();

  @override
  Future<AdminMetrics> getDashboardMetrics() async {
    metricsRequests++;
    return const AdminMetrics();
  }
}

Future<void> _open(WidgetTester tester, _Admin admin, String path) async {
  final container = ProviderContainer(
    overrides: [
      authUserProvider.overrideWith(_Auth.new),
      adminRepositoryProvider.overrideWithValue(admin),
    ],
  );
  addTearDown(container.dispose);
  (container.read(authUserProvider.notifier) as _Auth).signIn();
  expect(container.read(authUserProvider).value, _creator);
  final router = container.read(appRouterProvider);
  router.go(path);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('a creator with a verified super-admin tier opens the console', (
    tester,
  ) async {
    await _open(tester, _Admin(), AppRoutes.admin);
    await tester.pumpAndSettle();
    expect(find.byType(AdminHubPage), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Broadcast'), 180);
    expect(find.text('Broadcast'), findsOneWidget);
  });

  testWidgets(
    'direct dashboard links wait for permissions before loading data',
    (tester) async {
      final result = Completer<String?>();
      final admin = _Admin()..tier = () => result.future;
      await _open(tester, admin, AppRoutes.adminDashboard);
      expect(
        find.bySemanticsLabel('Checking admin permissions'),
        findsOneWidget,
      );
      expect(admin.metricsRequests, 0);
      result.complete('admin');
      await tester.pumpAndSettle();
      expect(admin.metricsRequests, 1);
    },
  );

  testWidgets('a creator without an admin tier cannot load dashboard data', (
    tester,
  ) async {
    final admin = _Admin()..tier = () async => null;
    await _open(tester, admin, AppRoutes.adminDashboard);
    await tester.pumpAndSettle();
    expect(
      find.text('You do not have access to this admin page.'),
      findsOneWidget,
    );
    expect(admin.metricsRequests, 0);
  });

  testWidgets('a moderator cannot open the super-admin broadcast route', (
    tester,
  ) async {
    await _open(
      tester,
      _Admin()..tier = () async => 'moderator',
      AppRoutes.adminBroadcast,
    );
    await tester.pumpAndSettle();
    expect(
      find.text('You do not have access to this admin page.'),
      findsOneWidget,
    );
  });

  testWidgets('a temporary permission error can be retried', (tester) async {
    final admin = _Admin()..tier = () async => throw StateError('offline');
    await _open(tester, admin, AppRoutes.admin);
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.text('Could not verify admin access.'), findsOneWidget);
    admin.tier = () async => 'admin';
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.byType(AdminHubPage), findsOneWidget);
  });
}
