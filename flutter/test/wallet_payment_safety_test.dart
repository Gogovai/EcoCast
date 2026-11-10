import 'dart:async';
import 'dart:convert';

import 'package:ecocast/features/wallet/wallet_data.dart';
import 'package:ecocast/features/admin/admin_data.dart';
import 'package:ecocast/features/admin/admin_financials_page.dart';
import 'package:ecocast/features/admin/admin_provider.dart';
import 'package:ecocast/features/wallet/wallet_provider.dart';
import 'package:ecocast/features/wallet/wallet_page.dart';
import 'package:ecocast/features/wallet/wallet_sheets.dart';
import 'package:ecocast/repositories/authentication_repository.dart';
import 'package:ecocast/repositories/creator_analytics_repository.dart';
import 'package:ecocast/repositories/payment_repository.dart';
import 'package:ecocast/repositories/wallet_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _owner = '11111111-1111-4111-8111-111111111111';
const _method = '33333333-3333-4333-8333-333333333333';
const _request = WithdrawalRequest(amount: 25, methodId: _method);
const _creditBalance = WalletBalance(
  total: 350,
  available: 350,
  pending: 0,
  coins: 500,
  diamonds: 0,
  revenue: 350,
);

http.Response _json(Object body, http.Request request, {int status = 200}) =>
    http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json'},
      request: request,
    );

Future<SupabaseClient> _signedIn(
  Future<http.Response> Function(http.Request) route,
) async {
  final client = SupabaseClient(
    'https://fixture.supabase.co',
    'fixture-key',
    authOptions: const AuthClientOptions(autoRefreshToken: false),
    httpClient: MockClient((request) async {
      if (request.url.path == '/auth/v1/token') {
        return _json({
          'access_token': 'e30.e30.synthetic-test-token',
          'token_type': 'bearer',
          'expires_in': 3600,
          'refresh_token': 'synthetic-refresh-token',
          'user': {
            'id': _owner,
            'aud': 'authenticated',
            'email': 'owner@example.test',
          },
        }, request);
      }
      return route(request);
    }),
  );
  addTearDown(client.dispose);
  await client.auth.signInWithPassword(
    email: 'owner@example.test',
    password: 'fixture',
  );
  return client;
}

class _Wallet extends Fake implements WalletRepository {
  final accepted = Completer<WithdrawalResult>();
  int submissions = 0;

  @override
  Future<WithdrawalResult> requestWithdrawal(WithdrawalRequest request) {
    submissions++;
    return accepted.future;
  }

  @override
  Future<WalletBalance> getBalance() async =>
      throw StateError('refresh offline');
}

class _LoadedWallet extends WalletNotifier {
  @override
  WalletState build() =>
      const WalletState(balance: _creditBalance, isLoading: false);

  @override
  Future<void> load({String? countryCode}) async {}
}

void main() {
  testWidgets(
    'admin finance avoids mixed-currency totals and locks cash approval at 320px',
    (tester) async {
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            adminFinancialsProvider.overrideWith(
              (ref) async => const AdminFinancials(
                grossRevenue: 350,
                coinSales: 999.99,
                giftVolume: 500,
                platformCut: 150,
                withdrawals: [
                  WithdrawalItem(
                    id: 'legacy-fixture',
                    amount: 60,
                    status: 'pending',
                  ),
                ],
              ),
            ),
          ],
          child: const MaterialApp(home: AdminFinancialsPage()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Reconcile units'), findsWidgets);
      expect(find.text('By currency'), findsOneWidget);
      expect(find.text('500 coins'), findsOneWidget);
      expect(find.textContaining('999.99'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('60.00 legacy credits'),
        160,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('60.00 legacy credits'), findsOneWidget);
      final buttons = tester.widgetList<IconButton>(find.byType(IconButton));
      expect(
        buttons
            .firstWhere(
              (button) => button.tooltip == 'Cash payouts unavailable',
            )
            .onPressed,
        isNull,
      );
      expect(
        buttons.firstWhere((button) => button.tooltip == 'Reject').onPressed,
        isNotNull,
      );
      expect(tester.takeException(), isNull);
    },
  );

  test('legacy snapshot dollars and a policy flag never turn earning credits into cash', () async {
    final client = await _signedIn(
      (request) async => _json({
        'available': 350,
        'pending': 0,
        'lifetime': 350,
        'coins': 500,
        'currency': 'USD',
        'earnings_unit': 'coin_credits',
        'payouts_enabled': true,
        'payout_policy_status': 'activation_required',
      }, request),
    );
    final balance = await SupabaseWalletRepository(client: client).getBalance();
    expect(balance.availableLabel, '350 credits');
    expect(balance.totalLabel, '350 credits');
    expect(balance.earningsUnit, 'coin_credits');
    expect(balance.canWithdraw, isFalse);
    expect(balance.payoutPolicyStatus, 'activation_required');
    expect(balance.copyWith(available: 70).availableLabel, '70 credits');
  });

  test(
    'wallet ledger distinguishes earning credits from purchased/refunded coins',
    () async {
      final client = await _signedIn(
        (request) async => _json([
          {
            'Id': 'gift',
            'TransactionType': 'gift',
            'Amount': 350,
            'Status': 'completed',
          },
          {
            'Id': 'topup',
            'TransactionType': 'topUp',
            'Amount': 500,
            'Status': 'completed',
          },
          {
            'Id': 'refund',
            'TransactionType': 'refund',
            'Amount': 125,
            'Status': 'refunded',
          },
          {
            'Id': 'returned',
            'TransactionType': 'withdrawal',
            'Amount': 25,
            'Status': 'rejected',
          },
        ], request),
      );
      final transactions = await SupabaseWalletRepository(client: client)
          .getTransactions();
      expect(transactions.map((entry) => entry.amountLabel), [
        '+350.00 credits',
        '+500 coins',
        '-125 coins',
        '+25.00 credits',
      ]);
      expect(
        const EarningsBreakdown(
          source: EarningsSource.gifts,
          amount: 350,
          monthlyChange: 0,
        ).amountLabel,
        '350.00 credits',
      );
    },
  );

  test(
    'server payout policy rejection is shown without suggesting a cash amount',
    () async {
      final client = await _signedIn((request) async {
        if (request.url.path.endsWith('/payout_methods')) {
          return _json({
            'Id': _method,
            'Type': 'bank',
            'Detail': 'Synthetic',
          }, request);
        }
        expect(request.url.path, '/rest/v1/rpc/request_wallet_withdrawal');
        return _json({
          'ok': false,
          'reason': 'payouts_not_configured',
        }, request);
      });
      final result = await SupabaseWalletRepository(client: client)
          .requestWithdrawal(_request);
      expect(result.success, isFalse);
      expect(result.message, WalletBalance.payoutNotice);
      expect(result.record, isNull);
    },
  );

  test(
    'creator analytics and supporter amounts identify coin credits',
    () async {
      final client = SupabaseClient(
        'https://fixture.supabase.co',
        'fixture-key',
        httpClient: MockClient((request) async {
          expect(request.url.path, '/rest/v1/rpc/get_creator_dashboard');
          return _json({
            'revenue_total': 350,
            'revenue_series': [
              {'label': 'Fixture', 'value': 350},
            ],
            'top_supporters': [
              {'rank': 1, 'name': 'Fixture', 'value': 350},
            ],
          }, request);
        }),
      );
      addTearDown(client.dispose);
      final dashboard = await SupabaseCreatorAnalyticsRepository(client: client)
          .getDashboard();
      expect(
        dashboard.summary
            .firstWhere((entry) => entry.label == 'Earning credits')
            .value,
        '350.00 credits',
      );
      expect(dashboard.topSupporters.single.value, '350.00 credits');
      expect(dashboard.revenue.single.value, 350);
    },
  );

  testWidgets(
    'payout sheet explains the lock and cannot collect or submit cash',
    (tester) async {
      var submissions = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WalletWithdrawSheet(
              balance: _creditBalance,
              methods: const [],
              onSubmit: (_) async {
                submissions++;
                return const WithdrawalResult(
                  success: true,
                  message: 'Unexpected',
                );
              },
            ),
          ),
        ),
      );
      expect(find.text('Cash payouts unavailable'), findsOneWidget);
      expect(find.text(WalletBalance.payoutNotice), findsOneWidget);
      expect(find.text('Available: 350 credits'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      expect(submissions, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'small wallet renders credits and opens payout information instead of a cash form',
    (tester) async {
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            walletProvider.overrideWith(_LoadedWallet.new),
            currentUserProvider.overrideWithValue(null),
          ],
          child: const MaterialApp(home: Scaffold(body: WalletPage())),
        ),
      );
      await tester.pump();
      expect(find.text('350 credits'), findsWidgets);
      await tester.ensureVisible(find.text('Payout info'));
      await tester.tap(find.text('Payout info'));
      await tester.pumpAndSettle();
      expect(find.text('Cash payouts unavailable'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'accepted withdrawal remains successful when the follow-up refresh fails',
    () async {
      final repository = _Wallet();
      final container = ProviderContainer(
        overrides: [walletRepositoryProvider.overrideWithValue(repository)],
      );
      addTearDown(container.dispose);
      final notifier = container.read(walletProvider.notifier);
      final first = notifier.withdraw(_request);
      expect((await notifier.withdraw(_request)).success, isFalse);
      expect(repository.submissions, 1);
      final record = WithdrawalRecord(
        id: 'withdrawal-fixture',
        amount: 25,
        method: WithdrawalMethodType.bank,
        methodDetail: 'Synthetic bank',
        status: WithdrawalStatus.pending,
        requestedAt: DateTime.utc(2026, 11, 10),
      );
      repository.accepted.complete(
        WithdrawalResult(success: true, message: 'Accepted', record: record),
      );
      expect((await first).success, isTrue);
      expect(container.read(walletProvider).history.single.id, record.id);
      expect(container.read(walletProvider).isSubmitting, isFalse);
    },
  );

  test(
    'ambiguous withdrawal response retries the same server request id',
    () async {
      final ids = <String>[];
      final client = await _signedIn((request) async {
        if (request.url.path.endsWith('/payout_methods')) {
          expect(request.method, 'GET');
          // The repository preserves quoted, case-sensitive legacy columns in
          // PostgREST query keys. Both ownership and destination must be bound.
          expect(request.url.queryParameters['"UserId"'], 'eq.$_owner');
          expect(request.url.queryParameters['"Id"'], 'eq.$_method');
          return _json({
            'Id': _method,
            'Type': 'bank',
            'Name': 'Fixture',
            'Detail': 'Synthetic',
          }, request);
        }
        expect(request.url.path, '/rest/v1/rpc/request_wallet_withdrawal');
        final body = jsonDecode(request.body) as Map;
        expect(
          body.keys,
          unorderedEquals(['p_amount', 'p_method_id', 'p_request_id']),
        );
        expect(body['p_method_id'], _method);
        ids.add(body['p_request_id'] as String);
        if (ids.length == 1)
          throw http.ClientException('response lost after commit');
        return _json({'ok': true, 'id': 'original-withdrawal'}, request);
      });
      final repository = SupabaseWalletRepository(client: client);
      await expectLater(
        repository.requestWithdrawal(_request),
        throwsA(isA<http.ClientException>()),
      );
      expect(ids, hasLength(1));
      expect(
        (await repository.requestWithdrawal(_request)).record?.id,
        'original-withdrawal',
      );
      expect(ids, hasLength(2));
      expect(ids[1], ids[0]);
    },
  );

  test(
    'a successful provider status needs explicit committed coin credit',
    () async {
      final statuses = <Object>[
        {'status': 'success'},
        {'status': 'success', 'credited': false},
        {'status': 'success', 'credited': true},
      ];
      final client = await _signedIn(
        (request) async => _json(statuses.removeAt(0), request),
      );
      final repository = SupabaseWalletRepository(client: client);
      expect(
        await repository.mobileMoneyChargeStatus('fixture-reference'),
        MobileMoneyChargeStatus.pending,
      );
      expect(
        await repository.mobileMoneyChargeStatus('fixture-reference'),
        MobileMoneyChargeStatus.pending,
      );
      expect(
        await repository.mobileMoneyChargeStatus('fixture-reference'),
        MobileMoneyChargeStatus.success,
      );
    },
  );

  test(
    'mobile money retries retain the provider request id until settlement',
    () async {
      final ids = <String>[];
      final client = await _signedIn((request) async {
        final body = jsonDecode(request.body) as Map;
        if (body['mode'] == 'status')
          return _json({'status': 'success', 'credited': true}, request);
        ids.add(body['request_id'] as String);
        if (ids.length == 1) throw http.ClientException('response lost');
        return _json({'reference': 'fixture-reference'}, request);
      });
      final repository = SupabaseWalletRepository(client: client);
      Future<CoinPurchaseResult> buy() => repository.purchaseCoinsMobileMoney(
        coins: 100,
        provider: MobileMoneyProvider.mtn,
        phone: '+233241234567',
        countryCode: 'GH',
      );
      await expectLater(buy(), throwsStateError);
      expect((await buy()).mobileMoneyReference, 'fixture-reference');
      expect(ids[1], ids[0]);
      expect(
        await repository.mobileMoneyChargeStatus('fixture-reference'),
        MobileMoneyChargeStatus.success,
      );
      await buy();
      expect(ids[2], isNot(ids[0]));
    },
  );

  test('checkout navigation rejects untrusted destinations', () {
    const valid = 'https://checkout.stripe.com/c/pay_fixture';
    expect(validatedCheckoutUrl(valid), valid);
    for (final value in [
      'http://checkout.stripe.com/c/pay',
      'https://checkout.stripe.com.evil.test/c/pay',
      'https://evil@checkout.stripe.com/c/pay',
      'javascript:alert(1)',
      'https://checkout.stripe.com:444/c/pay',
    ]) {
      expect(
        () => validatedCheckoutUrl(value),
        throwsA(isA<PaymentUnavailableException>()),
      );
    }
  });

  test(
    'provider quote units and unknown currency labels match server prices',
    () {
      expect(
        const CoinPackage(coins: 500, price: 75, currency: 'GHS').priceLabel,
        'GH₵75',
      );
      expect(
        const CoinPackage(
          coins: 1000,
          price: 13500,
          currency: 'NGN',
        ).priceLabel,
        '₦13,500',
      );
      expect(
        const CoinPackage(coins: 100, price: 145, currency: 'GHS').amountCents,
        14500,
      );
      expect(
        const CoinPackage(coins: 100, price: 1500, currency: 'JPY').amountCents,
        1500,
      );
      expect(
        const CoinPackage(
          coins: 100,
          price: 36800,
          currency: 'UGX',
        ).amountCents,
        3680000,
      );
      expect(
        const CoinPackage(coins: 100, price: 9, currency: 'EUR').priceLabel,
        'EUR 9',
      );
    },
  );
}
