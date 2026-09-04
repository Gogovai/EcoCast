import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ecocast/core/services/app_user.dart';
import 'package:ecocast/features/wallet/wallet_page.dart';
import 'package:ecocast/features/wallet/wallet_provider.dart';
import 'package:ecocast/repositories/authentication_repository.dart';
import 'package:ecocast/repositories/wallet_repository.dart';

/// The demo user used to simulate a restored session.
const AppUser _demoUser = AppUser(
  id: 'demo-user',
  email: 'demo@echocast.app',
  fullName: 'Demo Creator',
);

void main() {
  test('mock returns native prices for Tanzania, Uganda, South Africa', () async {
    final repo = MockWalletRepository();

    final tz = await repo.getCoinPackages(countryCode: 'TZ');
    expect(tz.first.currency, 'TZS');
    expect(tz.first.priceLabel, 'TSh 13,200');
    expect(tz.last.priceLabel, 'TSh 119,000');

    final ug = await repo.getCoinPackages(countryCode: 'UG');
    expect(ug.first.currency, 'UGX');
    expect(ug.first.priceLabel, 'USh 18,400');
    expect(ug.last.priceLabel, 'USh 166,000');

    final za = await repo.getCoinPackages(countryCode: 'ZA');
    expect(za.first.currency, 'ZAR');
    expect(za.first.priceLabel, 'R81');
    expect(za.last.priceLabel, 'R727');

    // Any other country keeps the USD fallback.
    final fr = await repo.getCoinPackages(countryCode: 'FR');
    expect(fr.first.currency, 'USD');
    expect(fr.first.priceLabel, r'$4.99');
  });

  testWidgets(
      'buying coins with mobile money confirms on the phone and credits coins (Ghana)',
      (tester) async {
    // Tall viewport so the whole coins sheet (method toggle, network +
    // phone inputs, packs, buy button) fits without scrolling.
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    // Ghana device region — enables mobile money and shows native GHS
    // prices (mirrors the `coin_package_prices` seeds).
    tester.platformDispatcher.localeTestValue = const Locale('en', 'GH');
    addTearDown(tester.platformDispatcher.clearLocaleTestValue);
    // The wallet resolves its region from SharedPreferences (a saved manual
    // override wins over the device locale) — mock prefs so it resolves
    // instantly and no plugin channel is hit.
    SharedPreferences.setMockInitialValues({});

    final container = ProviderContainer(
      overrides: [
        authenticationRepositoryProvider.overrideWithValue(
          MockAuthenticationRepository(initialUser: _demoUser),
        ),
        walletRepositoryProvider.overrideWithValue(MockWalletRepository()),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(home: Scaffold(body: WalletPage())),
      ),
    );
    // Wallet load (mock fetches settle).
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    // Native GHS pricing is resolved from the device region.
    final packages = container.read(walletProvider).packages;
    expect(packages, isNotEmpty);
    expect(packages.first.currency, 'GHS');
    expect(packages.first.priceLabel, 'GH\u20B575');

    // Open the Add Coins sheet from the hero card. The route needs a frame
    // to build before its slide-in animation can advance.
    await tester.tap(find.text('Add Coins').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Buy Coins'), findsOneWidget);
    // The sheet shows the native GHS price for the first pack.
    expect(find.text('GH\u20B575'), findsOneWidget);

    // Switch to Mobile Money (the method chip lives in the sheet; the page
    // behind has a quick-action tile with the same label).
    await tester.tap(find.text('Mobile Money').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Mobile money network'), findsOneWidget);

    // Pick a pack and enter a Ghana mobile number.
    await tester.tap(find.text('500'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), '241234567');
    await tester.pump();
    expect(find.text('Buy 500 coins via MTN Mobile Money'), findsOneWidget);

    // Buy — the provider initiates the charge and polls while the user
    // "confirms" the USSD/STK push (mock resolves to success).
    await tester.tap(find.text('Buy 500 coins via MTN Mobile Money'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(seconds: 4));
    await tester.pump();

    // Confirmed — coins credited and the sheet shows the success state.
    expect(find.text('Coins added!'), findsOneWidget);
    // The success view and the wallet's new top-up transaction both show it.
    expect(find.text('+500 coins'), findsWidgets);
    final balance = container.read(walletProvider).balance!;
    expect(balance.coins, 2350 + 500);
    expect(tester.takeException(), isNull);

    // The sheet closes itself after the success pause (timer fires, then
    // the route slides away).
    await tester.pump(const Duration(milliseconds: 1500));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Coins added!'), findsNothing);
  });

  testWidgets('manual region pick overrides the device locale and persists',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    // US device, but the user picks Nigeria manually.
    tester.platformDispatcher.localeTestValue = const Locale('en', 'US');
    addTearDown(tester.platformDispatcher.clearLocaleTestValue);
    SharedPreferences.setMockInitialValues({});

    final container = ProviderContainer(
      overrides: [
        authenticationRepositoryProvider.overrideWithValue(
          MockAuthenticationRepository(initialUser: _demoUser),
        ),
        walletRepositoryProvider.overrideWithValue(MockWalletRepository()),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(home: Scaffold(body: WalletPage())),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    // Device locale applies until the user picks a region.
    expect(container.read(walletProvider).countryCode, 'US');

    await tester.tap(find.text('Add Coins').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Pricing region'), findsOneWidget);
    expect(find.text(r'$4.99'), findsOneWidget);

    // Open the picker and choose Nigeria.
    await tester.tap(find.text('Pricing region'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Nigeria'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));

    // Prices re-resolve to NGN and the choice is persisted.
    expect(container.read(walletProvider).countryCode, 'NG');
    expect(container.read(walletProvider).packages.first.currency, 'NGN');
    expect(find.text('₦7,000'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(WalletNotifier.kRegionPrefsKey), 'NG');
    expect(tester.takeException(), isNull);
  });

  testWidgets('non-Ghana region shows USD prices and gates mobile money off',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    // US device region — native pricing falls back to USD and mobile money
    // (a Ghana channel) is disabled.
    tester.platformDispatcher.localeTestValue = const Locale('en', 'US');
    addTearDown(tester.platformDispatcher.clearLocaleTestValue);
    SharedPreferences.setMockInitialValues({});

    final container = ProviderContainer(
      overrides: [
        authenticationRepositoryProvider.overrideWithValue(
          MockAuthenticationRepository(initialUser: _demoUser),
        ),
        walletRepositoryProvider.overrideWithValue(MockWalletRepository()),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(home: Scaffold(body: WalletPage())),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    // USD fallback pricing.
    final packages = container.read(walletProvider).packages;
    expect(packages, isNotEmpty);
    expect(packages.first.currency, 'USD');
    expect(packages.first.priceLabel, r'$4.99');

    // Open the coins sheet.
    await tester.tap(find.text('Add Coins').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Buy Coins'), findsOneWidget);
    expect(find.text(r'$4.99'), findsOneWidget);

    // Mobile money is present but disabled for non-GH regions.
    expect(find.text('Mobile Money').last, findsOneWidget);
    expect(find.text('Mobile money is available in Ghana only.'), findsOneWidget);
    await tester.tap(find.text('Mobile Money').last, warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Mobile money network'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
