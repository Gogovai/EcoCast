import 'package:ecocast/core/router/app_routes.dart';
import 'package:ecocast/features/auth/forgot_password_page.dart';
import 'package:ecocast/features/auth/login_screen.dart';
import 'package:ecocast/features/auth/register_screen.dart';
import 'package:ecocast/screens/email_verification_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

GoRouter _router(String initialLocation) => GoRouter(
  initialLocation: initialLocation,
  routes: [
    GoRoute(
      path: AppRoutes.welcome,
      builder: (_, _) => const Scaffold(body: Text('Welcome destination')),
    ),
    GoRoute(path: AppRoutes.login, builder: (_, _) => const LoginScreen()),
    GoRoute(
      path: AppRoutes.register,
      builder: (_, _) => const RegisterScreen(),
    ),
    GoRoute(
      path: AppRoutes.forgotPassword,
      builder: (_, _) => const ForgotPasswordPage(),
    ),
    GoRoute(
      path: AppRoutes.emailVerification,
      builder: (_, _) => const EmailVerificationPage(email: ''),
    ),
    GoRoute(
      path: '/origin',
      builder: (context, _) => Scaffold(
        body: FilledButton(
          onPressed: () => context.push(AppRoutes.login),
          child: const Text('Open login from origin'),
        ),
      ),
    ),
  ],
);

Future<void> _mount(WidgetTester tester, GoRouter router) async {
  await tester.pumpWidget(
    ProviderScope(child: MaterialApp.router(routerConfig: router)),
  );
  await tester.pumpAndSettle();
}

void main() {
  for (final route in [AppRoutes.login, AppRoutes.register]) {
    testWidgets('direct $route Back returns to welcome without a pop stack', (
      tester,
    ) async {
      final router = _router(route);
      addTearDown(router.dispose);
      await _mount(tester, router);
      expect(router.canPop(), isFalse);

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Welcome destination'), findsOneWidget);
    });
  }

  testWidgets('direct forgot-password header returns to login', (tester) async {
    final router = _router(AppRoutes.forgotPassword);
    addTearDown(router.dispose);
    await _mount(tester, router);

    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Welcome back'), findsOneWidget);
  });

  testWidgets('direct forgot-password sign-in link works without a stack', (
    tester,
  ) async {
    final router = _router(AppRoutes.forgotPassword);
    addTearDown(router.dispose);
    await _mount(tester, router);
    final link = find.text('Remember your password? Log In');
    await tester.ensureVisible(link);

    await tester.tap(link);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Welcome back'), findsOneWidget);
  });

  testWidgets('direct verification Back returns to registration', (
    tester,
  ) async {
    final router = _router(AppRoutes.emailVerification);
    addTearDown(router.dispose);
    await _mount(tester, router);

    await tester.tap(find.byIcon(Icons.chevron_left));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Create account'), findsWidgets);
    expect(router.routeInformationProvider.value.uri.path, AppRoutes.register);
  });

  testWidgets('login Back preserves an existing navigation stack', (
    tester,
  ) async {
    final router = _router('/origin');
    addTearDown(router.dispose);
    await _mount(tester, router);
    await tester.tap(find.text('Open login from origin'));
    await tester.pumpAndSettle();
    expect(router.canPop(), isTrue);

    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Open login from origin'), findsOneWidget);
  });
}
