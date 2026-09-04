import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ecocast/core/services/app_user.dart';
import 'package:ecocast/features/settings/settings_page.dart';
import 'package:ecocast/features/wallet/wallet_provider.dart';
import 'package:ecocast/repositories/authentication_repository.dart';
import 'package:ecocast/repositories/settings_repository.dart';
import 'package:ecocast/repositories/wallet_repository.dart';

/// The in-memory settings backend — lets tests assert the region was synced
/// to the account (not just the device).
MockSettingsRepository _settingsRepo() => MockSettingsRepository();

/// The demo user used to simulate a restored session.
const AppUser _demoUser = AppUser(
  id: 'demo-user',
  email: 'demo@echocast.app',
  fullName: 'Demo Creator',
);

void main() {
  testWidgets('settings shows the pricing region and persists a manual pick',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    // US device, but the user picks Ghana from Settings.
    tester.platformDispatcher.localeTestValue = const Locale('en', 'US');
    addTearDown(tester.platformDispatcher.clearLocaleTestValue);
    SharedPreferences.setMockInitialValues({});

    final settingsRepo = _settingsRepo();
    final container = ProviderContainer(
      overrides: [
        authenticationRepositoryProvider.overrideWithValue(
          MockAuthenticationRepository(initialUser: _demoUser),
        ),
        settingsRepositoryProvider.overrideWithValue(settingsRepo),
        walletRepositoryProvider.overrideWithValue(MockWalletRepository()),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: Scaffold(body: SettingsPage())),
      ),
    );
    // Settings load + region sync (mock fetches settle).
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    // The row reflects the resolved (device) region.
    expect(find.text('Pricing Region'), findsOneWidget);
    expect(find.text('United States'), findsOneWidget);

    // Open the picker and choose Ghana.
    await tester.tap(find.text('Pricing Region'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Ghana'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));

    // The region persisted locally AND synced to the account.
    expect(container.read(walletProvider).countryCode, 'GH');
    expect(find.text('Ghana'), findsWidgets);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(WalletNotifier.kRegionPrefsKey), 'GH');
    // The mock settings repo delays 20 ms — pump the fake clock so the
    // read completes before asserting the account-side value.
    final regionFuture = settingsRepo.getPricingRegion();
    await tester.pump(const Duration(milliseconds: 50));
    expect(await regionFuture, 'GH');
    expect(tester.takeException(), isNull);
  });

  testWidgets('account-synced region wins on a fresh device', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    // New device: US locale, no local preference — but the account was
    // already set to Ghana on another device.
    tester.platformDispatcher.localeTestValue = const Locale('en', 'US');
    addTearDown(tester.platformDispatcher.clearLocaleTestValue);
    SharedPreferences.setMockInitialValues({});

    final container = ProviderContainer(
      overrides: [
        authenticationRepositoryProvider.overrideWithValue(
          MockAuthenticationRepository(initialUser: _demoUser),
        ),
        settingsRepositoryProvider.overrideWithValue(
          MockSettingsRepository(pricingRegion: 'GH'),
        ),
        walletRepositoryProvider.overrideWithValue(MockWalletRepository()),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: Scaffold(body: SettingsPage())),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    // The account value follows across devices, beating the device locale.
    expect(container.read(walletProvider).countryCode, 'GH');
    expect(find.text('Ghana'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
