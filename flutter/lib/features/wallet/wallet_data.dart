library;

/// Wallet data models and mock data.
///
/// No backend — repository interfaces only. Ready for Supabase integration.

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

// ═══════════════════════════════════════════════════════════════════
// Core models
// ═══════════════════════════════════════════════════════════════════

/// The user's full wallet snapshot.
class WalletBalance {
  const WalletBalance({
    required this.total,
    required this.available,
    required this.pending,
    required this.coins,
    required this.diamonds,
    required this.revenue,
    this.currency = 'USD',
  });

  final double total;
  final double available;
  final double pending;
  final int coins;
  final int diamonds;
  final double revenue;
  final String currency;

  String get totalLabel => '\$${_fmt(total)}';
  String get availableLabel => '\$${_fmt(available)}';
  String get pendingLabel => '\$${_fmt(pending)}';
  String get revenueLabel => '\$${_fmt(revenue)}';

  static String _fmt(double v) =>
      v.toStringAsFixed(v == v.roundToDouble() ? 0 : 2);

  WalletBalance copyWith({
    double? total,
    double? available,
    double? pending,
    int? coins,
    int? diamonds,
    double? revenue,
  }) {
    return WalletBalance(
      total: total ?? this.total,
      available: available ?? this.available,
      pending: pending ?? this.pending,
      coins: coins ?? this.coins,
      diamonds: diamonds ?? this.diamonds,
      revenue: revenue ?? this.revenue,
      currency: currency,
    );
  }
}

/// Where the balance comes from (earnings streams).
enum EarningsSource {
  gifts,
  podcasts,
  live;

  String get label => switch (this) {
        EarningsSource.gifts => 'Gift Earnings',
        EarningsSource.podcasts => 'Podcast Earnings',
        EarningsSource.live => 'Live Earnings',
      };

  IconData get icon => switch (this) {
        EarningsSource.gifts => Icons.card_giftcard_rounded,
        EarningsSource.podcasts => Icons.mic_rounded,
        EarningsSource.live => Icons.sensors_rounded,
      };
}

/// A single earnings stream with its share of the total.
class EarningsBreakdown {
  const EarningsBreakdown({
    required this.source,
    required this.amount,
    required this.monthlyChange,
  });

  final EarningsSource source;
  final double amount;
  final double monthlyChange; // % vs last month (+/-)

  double percentOf(double total) => total > 0 ? amount / total : 0;
}

/// Transaction kind.
enum WalletTransactionType {
  gift,
  podcast,
  live,
  withdrawal,
  topUp,
  referral,
  refund;

  IconData get icon => switch (this) {
        WalletTransactionType.gift => Icons.card_giftcard_rounded,
        WalletTransactionType.podcast => Icons.mic_rounded,
        WalletTransactionType.live => Icons.sensors_rounded,
        WalletTransactionType.withdrawal => Icons.account_balance_wallet_rounded,
        WalletTransactionType.topUp => Icons.add_card_rounded,
        WalletTransactionType.referral => Icons.group_add_rounded,
        WalletTransactionType.refund => Icons.currency_exchange_rounded,
      };
}

/// A coin-store package with its price resolved for the user's country.
///
/// `price`/`currency` come from `coin_package_prices` via the
/// `get_coin_packages(p_country)` RPC (USD `PriceAmount` fallback). The
/// Edge Functions re-resolve the same price server-side, so what the app
/// shows is exactly what the user is charged.
class CoinPackage {
  const CoinPackage({
    required this.coins,
    required this.price,
    this.currency = 'USD',
  });

  final int coins;
  final double price;

  /// ISO 4217 code (USD / GHS / NGN / KES / …).
  final String currency;

  int get amountCents => (price * 100).round();

  /// Human-readable price with the right symbol (e.g. `GH₵145`, `₦13,500`,
  /// `KSh 1,250`, `TSh 26,500`, `USh 36,800`, `R161`, `$9.99`).
  String get priceLabel {
    final amount = _formatPrice(price);
    return switch (currency.toUpperCase()) {
      'GHS' => 'GH₵$amount',
      'NGN' => '₦$amount',
      'KES' => 'KSh $amount',
      'TZS' => 'TSh $amount',
      'UGX' => 'USh $amount',
      'ZAR' => 'R$amount',
      _ => '\$$amount',
    };
  }

  static String _formatPrice(double v) {
    final s = v == v.roundToDouble()
        ? v.toStringAsFixed(0)
        : v.toStringAsFixed(2);
    // Thousands separator for large native prices (e.g. 13,500).
    final parts = s.split('.');
    final digits = parts[0];
    final buf = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) buf.write(',');
      buf.write(digits[i]);
    }
    if (parts.length > 1) buf.write('.${parts[1]}');
    return buf.toString();
  }
}

/// A region a user can pick for coin pricing. Prices are native per country
/// where seeded; every other country falls back to USD. The picker only
/// offers regions that have a distinct price tier.
class CoinRegion {
  const CoinRegion({
    required this.code,
    required this.name,
    required this.currency,
  });

  /// ISO country code (GH / NG / KE / TZ / UG / ZA) or `US` for the USD
  /// fallback tier.
  final String code;
  final String name;
  final String currency;
}

/// Regions offered in the manual pricing picker. `US` is the USD fallback
/// tier used by any country without a native price row.
const List<CoinRegion> coinRegions = [
  CoinRegion(code: 'US', name: 'United States', currency: 'USD'),
  CoinRegion(code: 'GH', name: 'Ghana', currency: 'GHS'),
  CoinRegion(code: 'NG', name: 'Nigeria', currency: 'NGN'),
  CoinRegion(code: 'KE', name: 'Kenya', currency: 'KES'),
  CoinRegion(code: 'TZ', name: 'Tanzania', currency: 'TZS'),
  CoinRegion(code: 'UG', name: 'Uganda', currency: 'UGX'),
  CoinRegion(code: 'ZA', name: 'South Africa', currency: 'ZAR'),
];

/// Mobile-money networks accepted for coin purchases (Paystack GHS
/// `mobile_money.provider` values).
enum MobileMoneyProvider {
  mtn('MTN Mobile Money', 'mtn'),
  vodafone('Vodafone Cash', 'vodafone'),
  tigo('AirtelTigo Money', 'tigo');

  const MobileMoneyProvider(this.label, this.slug);

  final String label;

  /// Paystack `mobile_money.provider` slug.
  final String slug;
}

/// Lifecycle of a mobile-money charge while the user confirms the push.
enum MobileMoneyChargeStatus {
  pending,
  success,
  failed;
}

/// Result of a coin purchase attempt.
///
/// Demo mode credits coins immediately ([purchased] true). Supabase mode
/// either returns a Stripe Checkout URL for the browser ([checkoutUrl]) or a
/// Paystack mobile-money reference ([mobileMoneyReference]) for a USSD/STK
/// push the user confirms on their phone.
class CoinPurchaseResult {
  const CoinPurchaseResult.purchased()
      : purchased = true,
        checkoutUrl = null,
        mobileMoneyReference = null,
        timedOut = false;

  const CoinPurchaseResult.checkout(this.checkoutUrl)
      : purchased = false,
        mobileMoneyReference = null,
        timedOut = false;

  const CoinPurchaseResult.mobileMoney(
    this.mobileMoneyReference, {
    this.timedOut = false,
  })  : purchased = false,
        checkoutUrl = null;

  final bool purchased;
  final String? checkoutUrl;
  final String? mobileMoneyReference;

  /// Mobile money only: the user did not confirm the push within the poll
  /// window. The charge may still complete — the webhook credits coins
  /// automatically — but the UI stops waiting.
  final bool timedOut;
}

/// A single transaction in the ledger.
class WalletTransaction {
  const WalletTransaction({
    required this.id,
    required this.type,
    required this.title,
    required this.subtitle,
    required this.amount,
    required this.date,
    this.positive = true,
    this.amountLabelOverride,
  });

  final String id;
  final WalletTransactionType type;
  final String title;
  final String subtitle;
  final double amount;
  final DateTime date;
  final bool positive;

  /// Replaces the default `$`-formatted label when the raw amount isn't a
  /// currency value (e.g. coin purchases, which are stored in coins).
  final String? amountLabelOverride;

  String get amountLabel =>
      amountLabelOverride ?? '${positive ? '+' : '-'}\$${amount.toStringAsFixed(2)}';
}

/// Withdrawal destination kinds.
enum WithdrawalMethodType {
  bank,
  mobileMoney,
  card;

  String get label => switch (this) {
        WithdrawalMethodType.bank => 'Bank Account',
        WithdrawalMethodType.mobileMoney => 'Mobile Money',
        WithdrawalMethodType.card => 'Card',
      };

  IconData get icon => switch (this) {
        WithdrawalMethodType.bank => Icons.account_balance_rounded,
        WithdrawalMethodType.mobileMoney => Icons.smartphone_rounded,
        WithdrawalMethodType.card => Icons.credit_card_rounded,
      };
}

/// A saved payout destination.
class WithdrawalMethod {
  const WithdrawalMethod({
    required this.id,
    required this.type,
    required this.name,
    required this.detail,
    this.isDefault = false,
  });

  final String id;
  final WithdrawalMethodType type;
  final String name;
  final String detail;
  final bool isDefault;
}

/// Lifecycle of a payout request.
enum WithdrawalStatus {
  pending,
  processing,
  completed,
  failed;

  String get label => switch (this) {
        WithdrawalStatus.pending => 'Pending',
        WithdrawalStatus.processing => 'Processing',
        WithdrawalStatus.completed => 'Completed',
        WithdrawalStatus.failed => 'Failed',
      };

  Color get color => switch (this) {
        WithdrawalStatus.pending => AppColors.amber,
        WithdrawalStatus.processing => AppColors.sky,
        WithdrawalStatus.completed => AppColors.eco,
        WithdrawalStatus.failed => AppColors.coral,
      };
}

/// A past withdrawal request.
class WithdrawalRecord {
  const WithdrawalRecord({
    required this.id,
    required this.amount,
    required this.method,
    required this.methodDetail,
    required this.status,
    required this.requestedAt,
  });

  final String id;
  final double amount;
  final WithdrawalMethodType method;
  final String methodDetail;
  final WithdrawalStatus status;
  final DateTime requestedAt;

  String get amountLabel => '\$${amount.toStringAsFixed(2)}';
}

/// A withdrawal request payload.
class WithdrawalRequest {
  const WithdrawalRequest({
    required this.amount,
    required this.methodId,
  });

  final double amount;
  final String methodId;
}

/// Result of submitting a withdrawal.
class WithdrawalResult {
  const WithdrawalResult({
    required this.success,
    required this.message,
    this.record,
  });

  final bool success;
  final String message;
  final WithdrawalRecord? record;
}

// ═══════════════════════════════════════════════════════════════════
// Mock data
// ═══════════════════════════════════════════════════════════════════

const WalletBalance mockWalletBalance = WalletBalance(
  total: 1284.4,
  available: 842.5,
  pending: 441.9,
  coins: 2350,
  diamonds: 128,
  revenue: 1284.4,
);

const List<EarningsBreakdown> mockEarningsBreakdown = [
  EarningsBreakdown(source: EarningsSource.gifts, amount: 612.4, monthlyChange: 24.6),
  EarningsBreakdown(source: EarningsSource.podcasts, amount: 428.9, monthlyChange: 12.2),
  EarningsBreakdown(source: EarningsSource.live, amount: 243.1, monthlyChange: -4.8),
];

final List<WalletTransaction> mockWalletTransactions = [
  WalletTransaction(
    id: 't1',
    type: WalletTransactionType.gift,
    title: 'Diamond gift — Priya Nair',
    subtitle: 'Live room · 2 min ago',
    amount: 5.0,
    date: DateTime(2026, 8, 4, 14, 32),
  ),
  WalletTransaction(
    id: 't2',
    type: WalletTransactionType.live,
    title: 'Live earnings',
    subtitle: 'Midnight Show · session payout',
    amount: 86.4,
    date: DateTime(2026, 8, 4, 9, 5),
  ),
  WalletTransaction(
    id: 't3',
    type: WalletTransactionType.podcast,
    title: 'Podcast revenue',
    subtitle: 'AI Frontiers · Ep 42 ad share',
    amount: 124.0,
    date: DateTime(2026, 8, 3, 18, 40),
  ),
  WalletTransaction(
    id: 't4',
    type: WalletTransactionType.gift,
    title: 'Rocket gift — Marcus Reed',
    subtitle: 'Live room · 1h ago',
    amount: 7.5,
    date: DateTime(2026, 8, 3, 13, 22),
  ),
  WalletTransaction(
    id: 't5',
    type: WalletTransactionType.withdrawal,
    title: 'Withdrawal to Chase ··4821',
    subtitle: 'Bank transfer',
    amount: 250.0,
    positive: false,
    date: DateTime(2026, 8, 2, 11, 0),
  ),
  WalletTransaction(
    id: 't6',
    type: WalletTransactionType.topUp,
    title: 'Coins purchase',
    subtitle: '2,000 coins pack',
    amount: 19.99,
    positive: false,
    date: DateTime(2026, 8, 1, 20, 15),
  ),
  WalletTransaction(
    id: 't7',
    type: WalletTransactionType.referral,
    title: 'Referral bonus',
    subtitle: 'Sofia Chen joined via your link',
    amount: 2.5,
    date: DateTime(2026, 7, 30, 16, 45),
  ),
];

const List<WithdrawalMethod> mockWithdrawalMethods = [
  WithdrawalMethod(
    id: 'bank_chase',
    type: WithdrawalMethodType.bank,
    name: 'Chase Bank',
    detail: '•••• 4821 · Alex Rivera',
    isDefault: true,
  ),
  WithdrawalMethod(
    id: 'bank_boa',
    type: WithdrawalMethodType.bank,
    name: 'Bank of America',
    detail: '•••• 9034 · Alex Rivera',
  ),
  WithdrawalMethod(
    id: 'momo',
    type: WithdrawalMethodType.mobileMoney,
    name: 'MTN Mobile Money',
    detail: '+233 24 555 1234',
  ),
  WithdrawalMethod(
    id: 'card_visa',
    type: WithdrawalMethodType.card,
    name: 'Visa Debit',
    detail: '•••• 7702 · expires 09/28',
  ),
];

final List<WithdrawalRecord> mockWithdrawalHistory = [
  WithdrawalRecord(
    id: 'w1',
    amount: 250.0,
    method: WithdrawalMethodType.bank,
    methodDetail: 'Chase ·•4821',
    status: WithdrawalStatus.completed,
    requestedAt: DateTime(2026, 7, 25, 10, 0),
  ),
  WithdrawalRecord(
    id: 'w2',
    amount: 120.0,
    method: WithdrawalMethodType.mobileMoney,
    methodDetail: 'MTN ·•1234',
    status: WithdrawalStatus.processing,
    requestedAt: DateTime(2026, 7, 28, 15, 30),
  ),
  WithdrawalRecord(
    id: 'w3',
    amount: 400.0,
    method: WithdrawalMethodType.card,
    methodDetail: 'Visa ·•7702',
    status: WithdrawalStatus.pending,
    requestedAt: DateTime(2026, 7, 30, 9, 20),
  ),
  WithdrawalRecord(
    id: 'w4',
    amount: 85.0,
    method: WithdrawalMethodType.bank,
    methodDetail: 'Chase ·•4821',
    status: WithdrawalStatus.completed,
    requestedAt: DateTime(2026, 7, 18, 12, 45),
  ),
];
