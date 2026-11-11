import 'package:ecocast/core/router/app_routes.dart';
import 'package:ecocast/features/auth/login_screen.dart';
import 'package:ecocast/features/auth/welcome_screen.dart';
import 'package:ecocast/features/onboarding/onboarding_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

GoRouter _authRouter({String initialLocation = AppRoutes.onboarding}) {
  return GoRouter(
    initialLocation: initialLocation,
    routes: [
      GoRoute(
        path: AppRoutes.onboarding,
        builder: (_, _) => const OnboardingPage(),
      ),
      GoRoute(
        path: AppRoutes.welcome,
        builder: (_, _) => const WelcomeScreen(),
      ),
      GoRoute(
        path: AppRoutes.login,
        builder: (_, _) => const LoginScreen(),
      ),
    ],
  );
}

void main() {
  testWidgets('skipping first-launch onboarding opens all sign-in choices', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({OnboardingPrefs.key: false});
    final router = _authRouter();
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(child: MaterialApp.router(routerConfig: router)),
    );
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();

    expect(find.text('WELCOME TO ECOCAST'), findsOneWidget);
    expect(find.text('Create account'), findsOneWidget);
    expect(find.text('Log in'), findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget);
    expect(await OnboardingPrefs.hasSeen(), isTrue);
  });

  testWidgets('Get Started ends onboarding at welcome, not email login', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({OnboardingPrefs.key: false});
    final router = _authRouter();
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(child: MaterialApp.router(routerConfig: router)),
    );
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('Get Started'));
    await tester.pumpAndSettle();

    expect(find.text('WELCOME TO ECOCAST'), findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget);
    expect(find.text('Password'), findsNothing);
  });

  testWidgets('direct login route offers Google and back returns to welcome', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({OnboardingPrefs.key: true});
    final router = _authRouter(initialLocation: AppRoutes.login);
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(child: MaterialApp.router(routerConfig: router)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Continue with Google'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();

    expect(find.text('WELCOME TO ECOCAST'), findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget);
  });
}
