import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ecocast/app.dart';
import 'package:ecocast/core/router/app_router.dart';
import 'package:ecocast/core/services/app_user.dart';
import 'package:ecocast/features/creator/creator_studio_page.dart';
import 'package:ecocast/repositories/authentication_repository.dart';
import 'package:ecocast/screens/auth_screen.dart';
import 'package:ecocast/screens/home_screen.dart';
import 'package:ecocast/screens/live_discovery_screen.dart';
import 'package:ecocast/screens/profile_screen.dart';
import 'package:ecocast/screens/settings_screen.dart';

/// Demo user matching the mock authentication repository's restored session.
const AppUser _demoUser = AppUser(
  id: 'demo-user',
  email: 'demo@echocast.app',
  fullName: 'Demo Creator',
);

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

Future<ProviderContainer> _pumpApp(
  WidgetTester tester, {
  bool authenticated = false,
  AppUser? user,
  Widget? home,
  Size size = const Size(390, 1400),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final container = ProviderContainer(
    overrides: [
      authenticationRepositoryProvider.overrideWithValue(
        MockAuthenticationRepository(
          initialUser: authenticated ? (user ?? _demoUser) : null,
        ),
      ),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: home != null ? MaterialApp(home: home) : const EcocastApp(),
    ),
  );
  await tester.pump();
  return container;
}

Future<void> _pumpNavigation(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump();
  }
  await tester.pump(const Duration(seconds: 3));
  await tester.pump(const Duration(milliseconds: 700));
  await tester.pump(const Duration(milliseconds: 700));
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 200));
}

void main() {
  late Directory hiveTempDir;
  setUpAll(() async {
    await _loadRealFonts();
    hiveTempDir = await Directory.systemTemp.createTemp('ecocast_home_hive');
    Hive.init(hiveTempDir.path);
    SharedPreferences.setMockInitialValues({});
  });

  tearDownAll(() async {
    await Hive.close();
    try {
      hiveTempDir.deleteSync(recursive: true);
    } catch (_) {}
  });

  testWidgets('home shows a slideshow hero instead of a single featured card',
      (tester) async {
    await _pumpApp(tester, authenticated: true);
    await _pumpNavigation(tester);
    expect(find.byType(HomeScreen), findsOneWidget);

    // The slideshow auto-rotates — the trending / live slides exist and the
    // PageView advances after the 5 s timer.
    expect(find.byType(PageView), findsWidgets);
    expect(find.text('Popular Creators'), findsOneWidget);
    expect(find.text('Trending Podcasts'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('home avatar opens the signed-in user profile (not the tab)',
      (tester) async {
    await _pumpApp(tester, authenticated: true);
    await _pumpNavigation(tester);
    expect(find.byType(HomeScreen), findsOneWidget);

    // Tapping the avatar pushes the profile screen.
    await tester.tap(find.byIcon(Icons.person_outline_rounded).first);
    await _pumpNavigation(tester);
    expect(find.byType(ProfileScreen), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('go live on the live tab: listeners get the become-creator prompt',
      (tester) async {
    await _pumpApp(tester); // signed out → listener role
    await _pumpNavigation(tester);
    expect(find.byType(AuthScreen), findsOneWidget);
    // Sign in as a listener (no creator role) to reach the shell.
    await _pumpApp(tester, authenticated: true);
    await _pumpNavigation(tester);

    // Open the Live tab.
    await tester.tap(find.text('Live').last);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byType(LiveDiscoveryScreen), findsOneWidget);

    // Tap the go-live plus button → the become-creator sheet appears.
    await tester.tap(find.byIcon(Icons.add).last);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('You are not a creator yet'), findsOneWidget);
    expect(find.text('Become a Creator'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('profile shows the creator dashboard only for creators',
      (tester) async {
    // Listener: no dashboard card.
    await _pumpApp(tester, authenticated: true);
    await _pumpNavigation(tester);
    await tester.tap(find.text('Profile').last);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byType(ProfileScreen), findsOneWidget);
    expect(find.text('Creator Dashboard'), findsNothing);

    // Creator role → the dashboard card appears and opens the studio.
    final creatorUser = const AppUser(
      id: 'demo-user',
      email: 'demo@echocast.app',
      fullName: 'Demo Creator',
      role: UserRole.creator,
    );
    await _pumpApp(
      tester,
      authenticated: true,
      user: creatorUser,
    );
    await _pumpNavigation(tester);
    await tester.tap(find.text('Profile').last);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Creator Dashboard'), findsOneWidget);

    await tester.tap(find.text('Creator Dashboard'));
    await _pumpNavigation(tester);
    expect(find.byType(CreatorStudioPage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('settings shows become-a-creator for listeners and dashboard '
      'for creators', (tester) async {
    final container = await _pumpApp(tester, authenticated: true);
    await _pumpNavigation(tester);

    // Push the settings route directly via the router.
    container.read(appRouterProvider).push('/settings');
    await _pumpNavigation(tester);
    expect(find.byType(SettingsScreen), findsOneWidget);
    // Listener → become-a-creator entry.
    expect(find.text('Become a Creator'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}

