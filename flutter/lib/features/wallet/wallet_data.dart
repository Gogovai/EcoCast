library;

/// Supabase wallet models: native coin prices and coin-credit earnings.

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

// â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
// Core models
// â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•

/// Coin-denominated earning credits. These balances have no assigned cash value.
class WalletBalance {
  const WalletBalance({
    required this.total,
    required this.available,
    required this.pending,
    required this.coins,
    required this.diamonds,
    required this.revenue,
    this.currency,
    this.earningsUnit = 'coin_credits',
    this.payoutPolicyStatus = 'not_configured',
  });

  final double total;
  final double available;
  final double pending;
  final int coins;
  final int diamonds;
  final double revenue;

  /// Reserved for a future, explicitly approved cash-conversion policy.
  final String? currency;
  final String earningsUnit;
  final String payoutPolicyStatus;

  // A provider key or policy row cannot enable the former coin-as-cash flow.
  // Activation also needs reviewed conversion and historical reconciliation.
  bool get canWithdraw => false;

  static const payoutNotice =
      'Cash payouts are unavailable until the payout currency, coin value, and prior balances are confirmed.';

  String get totalLabel => '${_fmt(total)} credits';
  String get availableLabel => '${_fmt(available)} credits';
  String get pendingLabel => '${_fmt(pending)} credits';
  String get revenueLabel => '${_fmt(revenue)} credits';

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
      earningsUnit: earningsUnit,
      payoutPolicyStatus: payoutPolicyStatus,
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

  String get amountLabel => '${amount.toStringAsFixed(2)} credits';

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

  /// ISO 4217 code (USD / GHS / NGN / KES / â€¦).
  final String currency;

  /// Provider API units. Stripe uses whole units for zero-decimal currencies;
  /// UGX and ISK retain their special two-decimal API representation.
  int get amountCents {
    const zeroDecimal = {
      'BIF',
      'CLP',
      'DJF',
      'GNF',
      'JPY',
      'KMF',
      'KRW',
      'MGA',
      'PYG',
      'RWF',
      'VND',
      'VUV',
      'XAF',
      'XOF',
      'XPF',
    };
    return (price * (zeroDecimal.contains(currency.toUpperCase()) ? 1 : 100))
        .round();
  }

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
      'USD' => '\$$amount',
      _ => '${currency.toUpperCase()} $amount',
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
enum MobileMoneyChargeStatus { pending, success, failed }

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
  }) : purchased = false,
       checkoutUrl = null;

  final bool purchased;
  final String? checkoutUrl;
  final String? mobileMoneyReference;

  /// Mobile money only: the user did not confirm the push within the poll
  /// window. The charge may still complete â€” the webhook credits coins
  /// automatically â€” but the UI stops waiting.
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

  /// Purchased/refunded coins use their own unit. Creator ledger entries use
  /// earning credits; neither quantity is a cash amount.
  final String? amountLabelOverride;

  String get amountLabel =>
      amountLabelOverride ??
      '${positive ? '+' : '-'}${amount.toStringAsFixed(2)} credits';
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

  /// Legacy requests reserve earning credits; their cash value is unreconciled.
  String get amountLabel => '${amount.toStringAsFixed(2)} credits';
}

/// A withdrawal request payload.
class WithdrawalRequest {
  const WithdrawalRequest({required this.amount, required this.methodId});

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
