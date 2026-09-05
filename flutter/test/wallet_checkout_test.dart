// ═══════════════════════════════════════════════════════════════════
// Widget tests: shared coin-checkout launch (openCoinCheckout)
//
// Every coin top-up entry point (wallet "Add Coins", the live gift sheet's
// "Add coins") routes through the shared openCoinCheckout helper: buy coins
// → if the backend returns a Stripe Checkout URL, hand it to the OS browser
// (the webhook credits coins on completion); demo mode credits immediately.
//
// The wallet "Add Coins" sheet is the harness: a fake wallet repository that
// returns a checkout URL exercises the launch, and one that refuses to open
// the browser proves the failure surfaces as a graceful snackbar instead of
// a claimed checkout that never started.
// ═══════════════════════════════════════════════════════════════════
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ecocast/core/services/app_user.dart';
import 'package:ecocast/features/wallet/wallet_data.dart';
import 'package:ecocast/features/wallet/wallet_page.dart';
import 'package:ecocast/repositories/authentication_repository.dart';
import 'package:ecocast/repositories/wallet_repository.dart';
import 'package:url_launcher_platform_interface/link.dart' show LinkDelegate;
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

/// The demo user used to simulate a restored session.
const AppUser _demoUser = AppUser(
  id: 'demo-user',
  email: 'demo@echocast.app',
  fullName: 'Demo Creator',
);

/// Records what the OS browser would have been asked to open, so tests can
/// assert the checkout URL without a real platform channel.
class _FakeUrlLauncher extends UrlLauncherPlatform {
  _FakeUrlLauncher({this.accepts = true});

  /// Whether the simulated browser agrees to open the URL.
  final bool accepts;

  String? launchedUrl;

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    launchedUrl = url;
    return accepts;
  }
}

/// Backend that answers a coin purchase with a Stripe Checkout URL (the
/// production shape: coins arrive via webhook, never credited client-side).
class _CheckoutWalletRepository extends MockWalletRepository {
  @override
  Future<CoinPurchaseResult> purchaseCoins({
    required int coins,
    required int amountCents,
    required String countryCode,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 100));
    return CoinPurchaseResult.checkout(
      'https://ecocast.app/demo-checkout?coins=$coins&amount=$amountCents',
    );
  }
}

/// Pumps the wallet page with the given wallet repository, opens the Add
/// Coins sheet and selects the 500-coin pack. Returns the running container.
Future<ProviderContainer> _pumpWallet(
  WidgetTester tester, {
  required WalletRepository walletRepository,
}) async {
  // Tall viewport so the whole coins sheet (region row, packs, buy button)
  // fits without scrolling.
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  // The wallet resolves its region from SharedPreferences — mock prefs so it
  // resolves instantly and no plugin channel is hit.
  SharedPreferences.setMockInitialValues({});

  final container = ProviderContainer(
    overrides: [
      authenticationRepositoryProvider.overrideWithValue(
        MockAuthenticationRepository(initialUser: _demoUser),
      ),
      walletRepositoryProvider.overrideWithValue(walletRepository),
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

  // Open the Add Coins sheet from the hero card. The route needs a frame to
  // build before its slide-in animation can advance.
  await tester.tap(find.text('Add Coins').first);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 400));

  // Pick the 500-coin pack — the Buy button only enables after a selection.
  await tester.tap(find.text('500'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 200));

  return container;
}

void main() {
  testWidgets(
      'wallet Add Coins hands the Stripe Checkout URL to the OS browser',
      (tester) async {
    final launcher = _FakeUrlLauncher();
    final originalLauncher = UrlLauncherPlatform.instance;
    UrlLauncherPlatform.instance = launcher;
    addTearDown(() => UrlLauncherPlatform.instance = originalLauncher);

    await _pumpWallet(
      tester,
      walletRepository: _CheckoutWalletRepository(),
    );
    expect(find.text('Buy 500 coins'), findsOneWidget);

    // Buy — the shared helper opens the checkout URL in the browser.
    await tester.tap(find.text('Buy 500 coins'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));

    expect(launcher.launchedUrl,
        'https://ecocast.app/demo-checkout?coins=500&amount=499');
    // Coins are NOT credited client-side (that would be a fake success) —
    // the sheet shows the checkout hand-off, not a "Coins added!" state.
    expect(find.text('Coins added!'), findsNothing);
    expect(find.text('Buy 500 coins'), findsNothing);

    // The sheet dismisses itself after the hand-off.
    await tester.pump(const Duration(milliseconds: 1800));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Buy 500 coins'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'wallet Add Coins surfaces a graceful error when the browser refuses to open',
      (tester) async {
    final launcher = _FakeUrlLauncher(accepts: false);
    final originalLauncher = UrlLauncherPlatform.instance;
    UrlLauncherPlatform.instance = launcher;
    addTearDown(() => UrlLauncherPlatform.instance = originalLauncher);

    await _pumpWallet(
      tester,
      walletRepository: _CheckoutWalletRepository(),
    );

    // Buy — the browser declines, so the helper throws and the sheet reports
    // a real failure instead of claiming a checkout that never started.
    await tester.tap(find.text('Buy 500 coins'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));

    expect(launcher.launchedUrl,
        'https://ecocast.app/demo-checkout?coins=500&amount=499');
    expect(find.text('Coins added!'), findsNothing);
    expect(
      find.text('Purchase could not be completed. Please try again.'),
      findsOneWidget,
    );

    // Let the snackbar's auto-dismiss timer elapse before teardown.
    await tester.pump(const Duration(seconds: 4));
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
  });
}
