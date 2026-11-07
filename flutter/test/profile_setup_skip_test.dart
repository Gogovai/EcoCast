import 'package:ecocast/core/router/app_routes.dart';
import 'package:ecocast/screens/profile_setup_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

void main() {
  testWidgets('profile onboarding Skip works before entering a name', (
    tester,
  ) async {
    final router = GoRouter(
      initialLocation: AppRoutes.profileSetup,
      routes: [
        GoRoute(
          path: AppRoutes.profileSetup,
          builder: (_, _) => const ProfileSetupPage(),
        ),
        GoRoute(
          path: AppRoutes.home,
          builder: (_, _) =>
              const Scaffold(body: Center(child: Text('Home reached'))),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp.router(routerConfig: router),
      ),
    );

    expect(find.text('Skip for now'), findsOneWidget);
    await tester.tap(find.text('Skip for now'));
    await tester.pumpAndSettle();
    expect(find.text('Home reached'), findsOneWidget);
  });
}
