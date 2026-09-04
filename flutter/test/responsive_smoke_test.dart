import 'dart:io';

import 'package:ecocast/app.dart';
import 'package:ecocast/core/services/app_user.dart';
import 'package:ecocast/repositories/authentication_repository.dart';
import 'package:ecocast/screens/auth_screen.dart';
import 'package:ecocast/screens/home_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Loads the real bundled Satoshi / Cabinet Grotesk fonts so text metrics in
/// tests match the production app (the default test font is a wide block font
/// that would trigger false overflow errors).
Future<void> _loadRealFonts() async {
  Future<ByteData> font(String path) async {
    final bytes = await File(path).readAsBytes();
    return ByteData.sublistView(bytes);
  }

  for (final family in ['Satoshi', 'CabinetGrotesk']) {
    final files = family == 'Satoshi'
        ? [
            'assets/fonts/Satoshi-Regular.ttf',
            'assets/fonts/Satoshi-Medium.ttf',
            'assets/fonts/Satoshi-Bold.ttf',
          ]
        : ['assets/fonts/CabinetGrotesk-ExtraBold.ttf'];
    for (final file in files) {
      final loader = FontLoader(family);
      loader.addFont(font(file));
      await loader.load();
    }
  }
}

/// Renders the app (signed in, so it boots into the shell) at a given
/// viewport size. Network images fail gracefully in tests (errorBuilder
/// fallback), so the layouts are what we're verifying.
Future<void> pumpAt(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final container = ProviderContainer(
    overrides: [
      authenticationRepositoryProvider.overrideWithValue(
        MockAuthenticationRepository(
          initialUser: const AppUser(
            id: 'demo-user',
            email: 'demo@echocast.app',
            fullName: 'Demo Creator',
          ),
        ),
      ),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const EcocastApp()),
  );
  await settle(tester);
}

/// Renders the app signed out — the auth gate should land on the sign-in
/// screen at every size.
Future<void> pumpAuthAt(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final container = ProviderContainer(
    overrides: [
      authenticationRepositoryProvider.overrideWithValue(
        MockAuthenticationRepository(),
      ),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const EcocastApp()),
  );
  await settle(tester);
}

/// Pumps several frames so in-flight route transitions complete and the mock
/// repositories (20–50 ms fetches, cascading across tabs) settle. Includes
/// the 3 s splash hold (the app's initial route) before the destination
/// (shell or auth screen) is on stage.
Future<void> settle(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 3));
  await tester.pump(const Duration(milliseconds: 700));
  await tester.pump(const Duration(milliseconds: 700));
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 200));
}

/// Asserts no layout exceptions (overflows etc.) were thrown since the last call.
void expectClean(WidgetTester tester) {
  expect(tester.takeException(), isNull);
}

void main() {
  late Directory hiveTempDir;
  setUpAll(() async {
    await _loadRealFonts();
    hiveTempDir = await Directory.systemTemp.createTemp('ecocast_resp_hive');
    Hive.init(hiveTempDir.path);
    SharedPreferences.setMockInitialValues({});
  });

  tearDownAll(() async {
    await Hive.close();
    try {
      hiveTempDir.deleteSync(recursive: true);
    } catch (_) {}
  });

  const sizes = {
    'phone': Size(375, 812),
    'tablet': Size(834, 1112),
    'desktop': Size(1440, 900),
  };

  for (final entry in sizes.entries) {
    group('at ${entry.key} size (${entry.value.width.toInt()}px)', () {
      testWidgets('home shell renders', (tester) async {
        await pumpAt(tester, entry.value);
        expect(find.byType(HomeScreen), findsOneWidget);
        expect(find.text('Demo Creator'), findsOneWidget);
        expect(find.text('Trending Podcasts'), findsOneWidget);
        expectClean(tester);
      });

      testWidgets('sign-in screen renders', (tester) async {
        await pumpAuthAt(tester, entry.value);
        expect(find.byType(AuthScreen), findsOneWidget);
        expect(find.text('Welcome back'), findsOneWidget);
        expect(find.text('Continue with Google'), findsOneWidget);
        expectClean(tester);
      });
    });
  }
}
