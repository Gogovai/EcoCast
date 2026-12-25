import 'package:ecocast/core/services/app_user.dart';
import 'package:ecocast/core/widgets/category_chip.dart';
import 'package:ecocast/features/creator/episode_upload_data.dart';
import 'package:ecocast/features/creator/podcast_upload_data.dart';
import 'package:ecocast/features/podcast/catalog_heart.dart';
import 'package:ecocast/features/wallet/wallet_sheets.dart';
import 'package:ecocast/features/wallet/wallet_data.dart';
import 'package:ecocast/features/wallet/wallet_provider.dart';
import 'package:ecocast/repositories/authentication_repository.dart';
import 'package:ecocast/repositories/payment_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class Hearts extends CatalogHearts {
  final likes = <HeartKey>{};
  bool offline = false;
  @override
  Future<HeartState?> read(HeartKey key) async =>
      (target: 'target', liked: likes.contains(key));
  @override
  Future<void> save(HeartKey key, HeartState next) async {
    if (offline) throw StateError('offline');
    if (next.liked) {
      likes.add(key);
    } else {
      likes.remove(key);
    }
  }
}

class Wallet extends WalletNotifier {
  @override
  WalletState build() => const WalletState(
    isLoading: false,
    packages: [CoinPackage(coins: 100, price: 5, currency: 'GHS')],
  );
}

void main() {
  test('Comment choices survive editing both types of upload', () {
    expect(
      const PodcastUploadDraft()
          .copyWith(allowComments: false)
          .copyWith(title: 'Test')
          .allowComments,
      isFalse,
    );
    expect(
      const EpisodeDraft()
          .copyWith(allowComments: false)
          .copyWith(title: 'Test')
          .allowComments,
      isFalse,
    );
  });
  testWidgets(
    'Likes persist across views, isolate content types and recover on failure',
    (tester) async {
      final repo = Hearts();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentUserProvider.overrideWithValue(
              const AppUser(id: 'viewer', fullName: 'Test', email: ''),
            ),
            catalogHeartsProvider.overrideWithValue(repo),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: Row(
                children: [
                  CatalogHeart(item: 7),
                  CatalogHeart(item: 7),
                  CatalogHeart(item: 7, kind: 'podcast'),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Like episode').first);
      await tester.pumpAndSettle();
      expect(repo.likes.single.kind, 'episode');
      expect(find.byTooltip('Unlike episode'), findsNWidgets(2));
      expect(find.byTooltip('Like podcast'), findsOneWidget);
      await tester.tap(find.byTooltip('Unlike episode').last);
      await tester.pumpAndSettle();
      expect(repo.likes, isEmpty);
      repo.offline = true;
      await tester.tap(find.byTooltip('Like podcast'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Like podcast'), findsOneWidget);
      expect(find.byType(SnackBar), findsOneWidget);
    },
  );
  for (final width in [320.0, 390.0, 1280.0]) {
    testWidgets('Live categories center at $width', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 740);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: CategoryChip(
                  label: 'Faith',
                  selected: true,
                  isDark: true,
                  onTap: () {},
                ),
              ),
            ),
          ),
        ),
      );
      final selected = tester.widget<AnimatedContainer>(
        find.descendant(
          of: find.byType(CategoryChip),
          matching: find.byType(AnimatedContainer),
        ),
      );
      final fill = (selected.decoration! as BoxDecoration).color!
          .computeLuminance();
      final ink = tester
          .widget<Text>(find.text('Faith'))
          .style!
          .color!
          .computeLuminance();
      expect((fill + .05) / (ink + .05), greaterThanOrEqualTo(4.5));
      expect(
        tester.getCenter(find.text('Faith')).dy,
        closeTo(tester.getCenter(find.byType(CategoryChip)).dy, 0.5),
      );
    });
    for (final enabled in [false, true]) {
      testWidgets('Checkout enabled=$enabled at $width', (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 740);
        addTearDown(tester.view.reset);
        var calls = 0;
        const balance = WalletBalance(
          total: 15,
          available: 0,
          pending: 0,
          coins: 1,
          diamonds: 0,
          revenue: 0,
        );
        expect(balance.totalLabel, r'$15');
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              walletProvider.overrideWith(Wallet.new),
              paystackCoinsAvailableProvider.overrideWith(
                (ref) async => enabled,
              ),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: WalletCoinsSheet(
                  balance: balance,
                  onPurchase: (coins, cents) async {
                    expect(coins, 100);
                    expect(cents, 500);
                    calls++;
                    return const CoinPurchaseResult.checkout(
                      'https://checkout.paystack.com/example',
                    );
                  },
                  onPurchaseMobileMoney: (count, method, phone) async {
                    expect(phone, '+233241234567');
                    expect(count, 100);
                    calls++;
                    return const CoinPurchaseResult.mobileMoney(
                      'ref',
                      timedOut: true,
                    );
                  },
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        if (!enabled) {
          expect(find.text('100 coins'), findsNothing);
          expect(find.textContaining('unavailable'), findsOneWidget);
          return;
        }
        expect(find.text('Card'), findsNothing);
        await tester.tap(find.text('100 coins'));
        await tester.pumpAndSettle();
        expect(find.text('Mobile Money'), findsOneWidget);
        if (width == 320) {
          await tester.tap(find.text('Mobile Money'));
          await tester.pumpAndSettle();
          expect(find.text('Enter your phone number'), findsOneWidget);
          await tester.enterText(find.byType(TextField), '0241234567');
          await tester.pumpAndSettle();
        }
        final pay = find.text('Pay GH₵5 for 100 coins');
        expect(pay, findsOneWidget);
        await tester.ensureVisible(pay);
        await tester.tap(pay);
        await tester.pumpAndSettle();
        expect(calls, 1);
        expect(
          find.text(width == 320 ? 'Payment processing' : 'Checkout opened'),
          findsOneWidget,
        );
        expect(find.text('Coins added!'), findsNothing);
      });
    }
  }
}
