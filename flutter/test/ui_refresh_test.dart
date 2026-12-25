import 'package:ecocast/features/auth/reset_password_page.dart';
import 'package:ecocast/features/creator/creator_register_page.dart';
import 'package:ecocast/repositories/creator_repository.dart';
import 'package:ecocast/repositories/creator_application_repository.dart';
import 'package:ecocast/repositories/legal_repository.dart';
import 'package:ecocast/core/router/app_routes.dart';
import 'package:go_router/go_router.dart';
import 'package:ecocast/features/auth/login_screen.dart';
import 'package:ecocast/features/auth/register_screen.dart';
import 'package:ecocast/features/auth/forgot_password_page.dart';
import 'package:ecocast/features/auth/welcome_screen.dart';
import 'package:ecocast/features/onboarding/onboarding_page.dart';
import 'package:ecocast/core/widgets/creator_check.dart';
import 'package:ecocast/core/services/app_user.dart';
import 'package:ecocast/repositories/authentication_repository.dart';
import 'package:ecocast/widgets/bottom_nav_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class Applications extends Fake implements CreatorApplicationRepository {
  @override
  Future<CreatorApplication?> getMyApplication() async => null;
}

class Categories extends Fake implements CreatorRepository {
  @override
  Future<List<String>> getCreatorCategories() async => ['Technology', 'Health'];
}

class Agreements extends Fake implements LegalRepository {
  @override
  Future<LegalDocument?> getActiveDocument(LegalDocType type) async =>
      LegalDocument(
        id: 1,
        documentId: type.name,
        documentType: type,
        version: '1',
        title: 'EcoCast Creator Agreement',
        contentMd: 'Terms',
        effectiveDate: DateTime(2026),
        isActive: true,
        requiresAcceptance: true,
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      );
}

class RecoveryRepo extends Fake implements AuthenticationRepository {
  @override
  bool get isPasswordRecoveryPending => true;
  @override
  bool get isAuthenticated => true;
  int updates = 0;
  @override
  Future<void> updatePassword(String newPassword) async {
    updates++;
  }

  final sent = <String>[];
  @override
  Future<void> resetPassword(String email) async {
    sent.add(email);
  }

  @override
  Stream<AppUser?> authStateChanges() => const Stream.empty();
}

void main() {
  testWidgets(
    'Small phone creator application shows details and required agreements',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentUserProvider.overrideWithValue(null),
            creatorRepositoryProvider.overrideWithValue(Categories()),
            creatorApplicationRepositoryProvider.overrideWithValue(
              Applications(),
            ),
            legalRepositoryProvider.overrideWithValue(Agreements()),
          ],
          child: const MaterialApp(home: Scaffold(body: CreatorRegisterPage())),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Your details'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Submit for review'),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.byType(CheckboxListTile), findsNWidgets(3));
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'Recovery blocks short passwords and submits a matching pair once',
    (tester) async {
      final repo = RecoveryRepo();
      final router = GoRouter(
        initialLocation: AppRoutes.resetPassword,
        routes: [
          GoRoute(
            path: AppRoutes.resetPassword,
            builder: (_, _) => const ResetPasswordPage(),
          ),
          GoRoute(
            path: AppRoutes.home,
            builder: (_, _) => const Text('Recovered'),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [authenticationRepositoryProvider.overrideWithValue(repo)],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      for (final value in ['1234567', 'Valid-test-1234']) {
        for (final i in [0, 1]) {
          await tester.enterText(find.byType(TextFormField).at(i), value);
        }
        await tester.ensureVisible(find.text('Update Password'));
        await tester.tap(find.text('Update Password'));
        await tester.pumpAndSettle();
        if (value.length < 8) expect(repo.updates, 0);
      }
      expect(repo.updates, 1);
      expect(find.text('Recovered'), findsOneWidget);
    },
  );

  for (final width in [320.0, 390.0, 768.0, 1440.0]) {
    for (final page in [
      const WelcomeScreen(),
      const LoginScreen(),
      const RegisterScreen(),
      const ForgotPasswordPage(),
      const OnboardingPage(),
      Scaffold(
        bottomNavigationBar: BottomNavBar(currentIndex: 0, onSelect: (_) {}),
      ),
    ]) {
      testWidgets('${page.runtimeType} at $width', (tester) async {
        await tester.binding.setSurfaceSize(
          Size(width, width == 320 ? 568 : 820),
        );
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: MediaQuery(
                data: MediaQueryData(
                  size: Size(width, 820),
                  textScaler: TextScaler.linear(width == 320 ? 1.25 : 1),
                ),
                child: page,
              ),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
        for (final field in find.byType(TextField).evaluate()) {
          expect(
            tester.getSize(find.byWidget(field.widget)).width,
            lessThanOrEqualTo(368),
          );
        }
        if (page is OnboardingPage)
          expect(
            tester.getSize(find.byType(FilledButton)).width,
            lessThanOrEqualTo(160),
          );
      });
    }
  }
  testWidgets('Resend uses the validated address after form disposal', (
    tester,
  ) async {
    final repo = RecoveryRepo();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authenticationRepositoryProvider.overrideWithValue(repo)],
        child: const MaterialApp(home: ForgotPasswordPage()),
      ),
    );
    await tester.enterText(find.byType(TextFormField), 'listener@example.org');
    for (final label in ['Send Reset Link', 'Resend Email']) {
      await tester.ensureVisible(find.text(label));
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }
    expect(repo.sent, ['listener@example.org', 'listener@example.org']);
  });
  testWidgets('Only designated creators have gold checks', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          goldCreatorsProvider.overrideWith((ref) async => {'a'}),
        ],
        child: const MaterialApp(
          home: Row(children: [CreatorCheck('a'), CreatorCheck('b')]),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester.widget<Icon>(find.byType(Icon).first).color,
      const Color(0xFFFFC64B),
    );
    expect(
      tester.widget<Icon>(find.byType(Icon).last).color,
      const Color(0xFF489BFF),
    );
  });
}
