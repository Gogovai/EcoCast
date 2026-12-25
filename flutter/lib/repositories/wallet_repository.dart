library;

/// Wallet / earnings / payout repository.
///
/// Abstract interface with two implementations:
///   Ã¢â‚¬Â¢ `MockWalletRepository` Ã¢â‚¬â€ in-memory demo state (used in demo mode /
///     widget tests when no backend is configured).
///   Ã¢â‚¬Â¢ `SupabaseWalletRepository` Ã¢â‚¬â€ reads the creator economy tables
///     (`coins`, `creator_wallets`, `wallet_transactions`,
///     `payout_methods`, `withdrawals`) through the SECURITY DEFINER RPCs
///     (`get_wallet_snapshot`, `purchase_coins`, `request_withdrawal`).

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config/supabase_config.dart';
import '../features/wallet/wallet_data.dart';

/// Abstract interface for wallet / earnings / payout data.
abstract class WalletRepository {
  /// Full balance snapshot (available, pending, coins, diamonds, revenue).
  Future<WalletBalance> getBalance();

  /// Earnings broken down by source (gifts, podcasts, live).
  Future<List<EarningsBreakdown>> getEarningsBreakdown();

  /// Recent transaction history.
  Future<List<WalletTransaction>> getTransactions();

  /// Saved payout destinations (banks, mobile money, cards).
  Future<List<WithdrawalMethod>> getWithdrawalMethods();

  /// Withdrawal history with statuses.
  Future<List<WithdrawalRecord>> getWithdrawalHistory();

  /// Submit a withdrawal request.
  Future<WithdrawalResult> requestWithdrawal(WithdrawalRequest request);

  /// Coin-store packages offered in the Add Coins sheet, priced for
  /// [countryCode] (native price row when one exists, USD fallback).
  Future<List<CoinPackage>> getCoinPackages({String countryCode = 'US'});

  /// Purchase coins. Demo mode credits immediately; Supabase mode creates a
  /// Paystack checkout session (coins are credited by the webhook after
  /// payment Ã¢â‚¬â€ the app never credits coins itself). [countryCode] selects
  /// the native price/currency charged by the Edge Function.
  Future<CoinPurchaseResult> purchaseCoins({
    required int coins,
    required int amountCents,
    required String countryCode,
  });

  /// Purchase coins via mobile money (Paystack). Demo mode credits
  /// immediately and returns a mock reference; Supabase mode initiates a
  /// Paystack charge and returns its reference Ã¢â‚¬â€ the user confirms the
  /// USSD/STK push on their phone and the webhook credits the coins.
  /// [countryCode] selects the native GHS price charged by the Edge
  /// Function (mobile money is a Ghana channel).
  Future<CoinPurchaseResult> purchaseCoinsMobileMoney({
    required int coins,
    required int amountCents,
    required MobileMoneyProvider provider,
    required String phone,
    required String countryCode,
  });

  /// Polls a pending mobile-money charge's status (used while the user
  /// confirms the push).
  Future<MobileMoneyChargeStatus> mobileMoneyChargeStatus(String reference);
}

// Ã¢â€â‚¬Ã¢â€â‚¬ Supabase implementation Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

/// Supabase-backed implementation.
///
/// Reads the creator-economy tables through the SECURITY DEFINER RPCs that
/// own the money math (`get_wallet_snapshot`, `purchase_coins`,
/// `request_withdrawal`) and the owner-scoped SELECT tables
/// (`wallet_transactions`, `payout_methods`, `withdrawals`). The earnings
/// breakdown by source has no backing table yet Ã¢â‚¬â€ it stays on the demo
/// constants, matching how the creator repository keeps presentation copy.
class SupabaseWalletRepository implements WalletRepository {
  SupabaseWalletRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  String get _userId {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw StateError('WalletRepository requires a signed-in user.');
    }
    return user.id;
  }

  // Ã¢â€â‚¬Ã¢â€â‚¬ Balance Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  Future<Map<String, dynamic>> _snapshot() async {
    final result = await _client.rpc('get_wallet_snapshot');
    if (result is! Map) {
      throw StateError('get_wallet_snapshot returned an unexpected shape.');
    }
    return Map<String, dynamic>.from(result);
  }

  static WalletBalance _balanceFromSnapshot(Map<String, dynamic> s) {
    final lifetime = (s['lifetime'] as num?)?.toDouble() ?? 0;
    final available = (s['available'] as num?)?.toDouble() ?? 0;
    final pending = (s['pending'] as num?)?.toDouble() ?? 0;
    return WalletBalance(
      total: lifetime,
      available: available,
      pending: pending,
      coins: (s['coins'] as num?)?.toInt() ?? 0,
      diamonds: (s['diamonds'] as num?)?.toInt() ?? 0,
      revenue: lifetime,
      currency: s['currency'] as String? ?? 'USD',
    );
  }

  @override
  Future<WalletBalance> getBalance() async => _balanceFromSnapshot(await _snapshot());

  /// Earnings by source derived from the ledger (gift / podcast / live /
  /// referral rows) Ã¢â‚¬â€ never mock data.
  @override
  Future<List<EarningsBreakdown>> getEarningsBreakdown() async {
    final rows = await _client
        .from('wallet_transactions')
        .select('"TransactionType","Amount","Status","CreatedAt"')
        .eq('Status', 'completed')
        .limit(200);
    final sums = <String, double>{};
    for (final r in rows) {
      final type = r['TransactionType'] as String? ?? '';
      if (type == 'withdrawal' || type == 'topUp' || type == 'refund') continue;
      sums[type] = (sums[type] ?? 0) + ((r['Amount'] as num?)?.toDouble() ?? 0);
    }
    return [
      EarningsBreakdown(
        source: EarningsSource.gifts,
        amount: sums['gift'] ?? 0,
        monthlyChange: 0,
      ),
      EarningsBreakdown(
        source: EarningsSource.podcasts,
        amount: sums['podcast'] ?? 0,
        monthlyChange: 0,
      ),
      EarningsBreakdown(
        source: EarningsSource.live,
        amount: (sums['live'] ?? 0) + (sums['referral'] ?? 0),
        monthlyChange: 0,
      ),
    ];
  }

  // Ã¢â€â‚¬Ã¢â€â‚¬ Transactions Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  @override
  Future<List<WalletTransaction>> getTransactions() async {
    final rows = await _client
        .from('wallet_transactions')
        .select('"Id","TransactionType","Amount","Description","Status","CreatedAt"')
        .order('"CreatedAt"', ascending: false)
        .limit(50);
    return rows.map(_transactionFromRow).toList();
  }

  WalletTransaction _transactionFromRow(Map<String, dynamic> row) {
    final type = _mapTransactionType(row['TransactionType'] as String?);
    final status = (row['Status'] as String?) ?? 'completed';
    // Money in for the creator: gift credits. Purchases and withdrawals out.
    final positive = type == WalletTransactionType.gift ||
        type == WalletTransactionType.podcast ||
        type == WalletTransactionType.live ||
        type == WalletTransactionType.referral;
    // Coin purchases are stored in coins (not currency) Ã¢â‚¬â€ label them as such.
    final isTopUp = type == WalletTransactionType.topUp;
    final rawAmount = (row['Amount'] as num?)?.toDouble() ?? 0;
    return WalletTransaction(
      id: (row['Id'] as String?) ?? '',
      type: type,
      title: (row['Description'] as String?) ?? _transactionTitle(type),
      subtitle: _statusLabel(status),
      amount: rawAmount,
      positive: positive,
      amountLabelOverride: isTopUp
          ? '+${rawAmount.round()} coins'
          : null,
      date: _parseDate(row['CreatedAt']) ?? DateTime.now(),
    );
  }

  static WalletTransactionType _mapTransactionType(String? raw) =>
      switch (raw) {
        'gift' => WalletTransactionType.gift,
        'podcast' => WalletTransactionType.podcast,
        'withdrawal' => WalletTransactionType.withdrawal,
        'topUp' => WalletTransactionType.topUp,
        'referral' => WalletTransactionType.referral,
        'live' => WalletTransactionType.live,
        'refund' => WalletTransactionType.refund,
        // Unknown future types get a neutral label rather than a wrong one.
        _ => WalletTransactionType.live,
      };

  static String _transactionTitle(WalletTransactionType type) =>
      switch (type) {
        WalletTransactionType.gift => 'Gift earnings',
        WalletTransactionType.podcast => 'Podcast earnings',
        WalletTransactionType.live => 'Live earnings',
        WalletTransactionType.withdrawal => 'Withdrawal',
        WalletTransactionType.topUp => 'Coins purchase',
        WalletTransactionType.referral => 'Referral bonus',
        WalletTransactionType.refund => 'Purchase refund',
      };

  // Ã¢â€â‚¬Ã¢â€â‚¬ Payout methods Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  @override
  Future<List<WithdrawalMethod>> getWithdrawalMethods() async {
    final rows = await _client
        .from('payout_methods')
        .select('"Id","Type","Name","Detail","IsDefault"')
        .eq('"UserId"', _userId)
        .order('"IsDefault"', ascending: false);
    return rows.map((row) {
      return WithdrawalMethod(
        id: row['Id'] as String,
        type: _mapMethodType(row['Type'] as String?),
        name: row['Name'] as String? ?? '',
        detail: row['Detail'] as String? ?? '',
        isDefault: (row['IsDefault'] as bool?) ?? false,
      );
    }).toList();
  }

  static WithdrawalMethodType _mapMethodType(String? raw) =>
      switch (raw?.toLowerCase()) {
        'mobilemoney' || 'mobile_money' || 'momo' => WithdrawalMethodType.mobileMoney,
        'card' => WithdrawalMethodType.card,
        _ => WithdrawalMethodType.bank,
      };

  // Ã¢â€â‚¬Ã¢â€â‚¬ Withdrawal history Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  @override
  Future<List<WithdrawalRecord>> getWithdrawalHistory() async {
    final rows = await _client
        .from('withdrawals')
        .select('"Id","Amount","Status","Note","CreatedAt","Currency"')
        .eq('"CreatorId"', _userId)
        .order('"CreatedAt"', ascending: false)
        .limit(30);
    return rows.map((row) {
      final note = (row['Note'] as String?) ?? '';
      return WithdrawalRecord(
        currency: row['Currency'] as String,
        id: (row['Id'] as String?) ?? '',
        amount: (row['Amount'] as num?)?.toDouble() ?? 0,
        method: _methodTypeFromDetail(note),
        methodDetail: note,
        status: _mapWithdrawalStatus(row['Status'] as String?),
        requestedAt: _parseDate(row['CreatedAt']) ?? DateTime.now(),
      );
    }).toList();
  }

  /// The DB stores the payout detail in `Note` (e.g. `MTN Mobile Money Ã‚Â·
  /// +233 Ã¢â‚¬Â¦`); infer the method kind from its wording.
  static WithdrawalMethodType _methodTypeFromDetail(String note) {
    final n = note.toLowerCase();
    if (n.contains('mobile') || n.contains('momo') || n.contains('mtn')) {
      return WithdrawalMethodType.mobileMoney;
    }
    if (n.contains('card') || n.contains('visa') || n.contains('mastercard')) {
      return WithdrawalMethodType.card;
    }
    return WithdrawalMethodType.bank;
  }

  static WithdrawalStatus _mapWithdrawalStatus(String? raw) =>
      switch (raw?.toLowerCase()) {
        'processing' => WithdrawalStatus.processing,
        'completed' => WithdrawalStatus.completed,
        'rejected' || 'failed' => WithdrawalStatus.failed,
        _ => WithdrawalStatus.pending,
      };

  // Ã¢â€â‚¬Ã¢â€â‚¬ Withdrawal request Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  @override
  Future<WithdrawalResult> requestWithdrawal(WithdrawalRequest request) async {
    // Resolve the chosen payout method so the RPC gets human-readable detail.
    final method = await _client
        .from('payout_methods')
        .select('"Id","Type","Name","Detail"')
        .eq('"Id"', request.methodId)
        .maybeSingle();

    final result = await _client.rpc('request_withdrawal', params: {
      'p_amount': request.amount,
      'p_method': (method?['Name'] as String?) ?? 'account',
      'p_method_detail': (method?['Detail'] as String?) ?? '',
    });

    if (result is Map && (result['ok'] as bool? ?? false)) {
      return WithdrawalResult(
        success: true,
        message: 'Withdrawal requested',
        record: WithdrawalRecord(
          currency: 'GHS',
          id: (result['id'] as String?) ?? '',
          amount: request.amount,
          method: _mapMethodType(method?['Type'] as String?),
          methodDetail: (method?['Detail'] as String?) ?? '',
          status: WithdrawalStatus.pending,
          requestedAt: DateTime.now(),
        ),
      );
    }

    final reason = result is Map ? result['reason'] as String? : null;
    return WithdrawalResult(
      success: false,
      message: _withdrawalError(reason),
    );
  }

  static String _withdrawalError(String? reason) => switch (reason) {
        'min_amount' => 'Minimum withdrawal is GHS 100',
        'currency_unavailable' => 'Withdrawals require a GHS wallet',
        'insufficient_funds' => 'Amount exceeds available balance',
        _ => 'Withdrawal could not be processed. Please try again.',
      };

  // Ã¢â€â‚¬Ã¢â€â‚¬ Coin packages + purchase Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  /// Packages come from the `get_coin_packages(p_country)` RPC, which
  /// resolves the native price/currency for the caller's country (USD
  /// `PriceAmount` fallback) Ã¢â‚¬â€ exactly what the Edge Functions charge.
  @override
  Future<List<CoinPackage>> getCoinPackages({String countryCode = 'US'}) async {
    final rows = await _client.rpc('get_coin_packages', params: {
      'p_country': countryCode.toUpperCase(),
    });
    if (rows is! List) return const [];
    return rows.map((r) {
      final row = Map<String, dynamic>.from(r as Map);
      return CoinPackage(
        coins: (row['CoinAmount'] as num?)?.toInt() ?? 0,
        price: (row['price'] as num?)?.toDouble() ?? 0,
        currency: (row['currency'] as String?) ?? 'USD',
      );
    }).where((p) => p.coins > 0 && p.price > 0).toList();
  }

  /// Real purchases go through the Paystack checkout Edge Function Ã¢â‚¬â€ the app
  /// never credits coins directly (the old `purchase_coins` RPC is revoked
  /// for clients). Returns a Checkout URL for the OS browser.
  @override
  Future<CoinPurchaseResult> purchaseCoins({
    required int coins,
    required int amountCents,
    required String countryCode,
  }) async {
    try {
      final result = await _client.functions.invoke('mobile-money-checkout', body: {
        'mode': 'checkout',
        'coins': coins,
        'amount_cents': amountCents,
        'country_code': countryCode.toUpperCase(),
      });
      final data = result.data;
      if (data is Map && data['url'] is String) {
        final url = Uri.tryParse(data['url'] as String);
        if (url == null || url.scheme != 'https' || url.host != 'checkout.paystack.com' ||
            url.userInfo.isNotEmpty || url.port != 443) {
          throw StateError('Invalid payment destination.');
        }
        return CoinPurchaseResult.checkout(url.toString());
      }
      throw StateError('Checkout session did not return a URL.');
    } catch (_) {
      // Payments not configured/deployed Ã¢â‚¬â€ surface a graceful message.
      throw StateError('Payments are not configured yet.');
    }
  }

  /// Real purchases go through the `mobile-money-checkout` Edge Function Ã¢â‚¬â€
  /// the app never credits coins directly (the webhook does after the user
  /// confirms the USSD/STK push). Returns the Paystack charge reference.
  @override
  Future<CoinPurchaseResult> purchaseCoinsMobileMoney({
    required int coins,
    required int amountCents,
    required MobileMoneyProvider provider,
    required String phone,
    required String countryCode,
  }) async {
    try {
      final result = await _client.functions.invoke('mobile-money-checkout', body: {
        'mode': 'coins',
        'amount_cents': amountCents,
        'coins': coins,
        'provider': provider.slug,
        'phone': phone,
        'country_code': countryCode.toUpperCase(),
      });
      final data = result.data;
      if (data is Map && data['reference'] is String) {
        return CoinPurchaseResult.mobileMoney(data['reference'] as String);
      }
      throw StateError('Paystack did not return a reference.');
    } catch (_) {
      // Edge function not configured/deployed Ã¢â‚¬â€ surface a graceful message.
      throw StateError('Mobile money is not configured yet.');
    }
  }

  @override
  Future<MobileMoneyChargeStatus> mobileMoneyChargeStatus(String reference) async {
    try {
      final result = await _client.functions.invoke('mobile-money-checkout', body: {
        'mode': 'status',
        'reference': reference,
      });
      final data = result.data;
      return switch (data is Map ? data['status'] as String? : null) {
        'success' => MobileMoneyChargeStatus.success,
        'failed' || 'abandoned' || 'timeout' => MobileMoneyChargeStatus.failed,
        _ => MobileMoneyChargeStatus.pending,
      };
    } catch (_) {
      // Transient lookup failures keep the charge as pending Ã¢â‚¬â€ the poll
      // will retry rather than declare a live charge failed.
      return MobileMoneyChargeStatus.pending;
    }
  }

  // Ã¢â€â‚¬Ã¢â€â‚¬ Helpers Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  static DateTime? _parseDate(Object? value) {
    if (value is DateTime) return value.toLocal();
    if (value is String) return DateTime.tryParse(value)?.toLocal();
    return null;
  }

  static String _statusLabel(String status) => switch (status) {
        'pending' => 'Pending',
        'completed' => 'Completed',
        'rejected' => 'Rejected',
        _ => status,
      };
}

// Ã¢â€â‚¬Ã¢â€â‚¬ Riverpod provider Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

final walletRepositoryProvider = Provider<WalletRepository>((ref) {
  final client = SupabaseConfig.tryResolveClient();
  if (client != null) {
    return SupabaseWalletRepository(client: client);
  }
  if (!SupabaseConfig.isConfigured) {
    throw StateError('Supabase is not configured. Build with production credentials.');
  }
  throw StateError(
    'Supabase is configured but the client could not be resolved. '
    'Ensure Supabase.init() completed successfully.',
  );
});
