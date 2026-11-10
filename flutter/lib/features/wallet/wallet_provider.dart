library;

/// State management for the Wallet.

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../repositories/settings_repository.dart';
import '../../repositories/wallet_repository.dart';
import 'wallet_data.dart';

class WalletState {
  const WalletState({
    this.balance,
    this.earnings = const [],
    this.transactions = const [],
    this.methods = const [],
    this.history = const [],
    this.packages = const [],
    this.countryCode = 'US',
    this.isLoading = true,
    this.isSubmitting = false,
    this.error,
  });

  final WalletBalance? balance;
  final List<EarningsBreakdown> earnings;
  final List<WalletTransaction> transactions;
  final List<WithdrawalMethod> methods;
  final List<WithdrawalRecord> history;
  final List<CoinPackage> packages;

  /// ISO country code (from the device region) — selects native prices.
  final String countryCode;
  final bool isLoading;
  final bool isSubmitting;

  /// Non-null when the last load failed (drives the error + retry view).
  final String? error;

  WalletState copyWith({
    WalletBalance? balance,
    List<EarningsBreakdown>? earnings,
    List<WalletTransaction>? transactions,
    List<WithdrawalMethod>? methods,
    List<WithdrawalRecord>? history,
    List<CoinPackage>? packages,
    String? countryCode,
    bool? isLoading,
    bool? isSubmitting,
    String? error,
  }) {
    return WalletState(
      balance: balance ?? this.balance,
      earnings: earnings ?? this.earnings,
      transactions: transactions ?? this.transactions,
      methods: methods ?? this.methods,
      history: history ?? this.history,
      packages: packages ?? this.packages,
      countryCode: countryCode ?? this.countryCode,
      isLoading: isLoading ?? this.isLoading,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      error: error,
    );
  }
}

class WalletNotifier extends Notifier<WalletState> {
  /// SharedPreferences key for the manually chosen pricing region.
  static const kRegionPrefsKey = 'ecocast.wallet_region';

  @override
  WalletState build() {
    return const WalletState();
  }

  WalletRepository get _repo => ref.read(walletRepositoryProvider);

  /// ISO country code from the device locale, uppercased; falls back to
  /// US when the locale has no country.
  static String _deviceCountry() {
    final country = WidgetsBinding.instance.platformDispatcher.locale.countryCode;
    return (country == null || country.isEmpty) ? 'US' : country.toUpperCase();
  }

  /// A manually chosen region persisted on this device, if any.
  static Future<String?> _savedRegion() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(kRegionPrefsKey);
    } catch (_) {
      return null; // Persistence unavailable — fall back to device locale.
    }
  }

  /// The region synced to the user's account (follows across devices).
  /// Null when unset or the backend is unavailable (demo mode / offline).
  Future<String?> _accountRegion() async {
    try {
      final region = await ref.read(settingsRepositoryProvider).getPricingRegion();
      return (region == null || region.trim().isEmpty) ? null : region.toUpperCase();
    } catch (_) {
      return null;
    }
  }

  /// Loads the wallet. When [countryCode] is omitted, the region resolves
  /// as: account-synced choice → saved manual choice → device locale → US.
  Future<void> load({String? countryCode}) async {
    final region = countryCode != null
        ? countryCode.toUpperCase()
        : await resolveRegion();
    state = state.copyWith(isLoading: true, error: null, countryCode: region);
    try {
      final results = await Future.wait([
        _repo.getBalance(),
        _repo.getEarningsBreakdown(),
        _repo.getTransactions(),
        _repo.getWithdrawalMethods(),
        _repo.getWithdrawalHistory(),
        _repo.getCoinPackages(countryCode: region),
      ]);
      state = WalletState(
        balance: results[0] as WalletBalance,
        earnings: results[1] as List<EarningsBreakdown>,
        transactions: results[2] as List<WalletTransaction>,
        methods: results[3] as List<WithdrawalMethod>,
        history: results[4] as List<WithdrawalRecord>,
        packages: results[5] as List<CoinPackage>,
        countryCode: region,
        isLoading: false,
      );
    } catch (_) {
      state = state.copyWith(
        isLoading: false,
        error: 'Could not load your wallet. Check your connection and try again.',
      );
    }
  }

  /// The region to price coins with. Priority:
  ///   1. Account-synced choice (follows the user across devices)
  ///   2. Saved manual choice on this device (offline / demo fallback)
  ///   3. Device locale
  ///   4. US fallback
  Future<String> resolveRegion() async {
    final account = await _accountRegion();
    if (account != null) return account;
    final saved = await _savedRegion();
    if (saved != null && saved.trim().isNotEmpty) return saved.toUpperCase();
    return _deviceCountry();
  }

  /// Resolves the saved/device region into state without loading the whole
  /// wallet — used by the Settings page to display the current region.
  Future<void> syncRegion() async {
    final region = await resolveRegion();
    if (region != state.countryCode) {
      state = state.copyWith(countryCode: region);
    }
  }

  /// Sets the pricing region manually. Persists on this device (offline /
  /// demo fallback) and syncs to the account so it follows across devices.
  /// Reloads coin packages so the sheet prices update immediately.
  Future<void> setCountry(String countryCode) async {
    final region = countryCode.toUpperCase();
    if (region == state.countryCode && state.packages.isNotEmpty) return;
    state = state.copyWith(countryCode: region);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(kRegionPrefsKey, region);
    } catch (_) {
      // Local persistence is best-effort; the in-memory region still applies.
    }
    // Account sync is best-effort: offline / demo mode keeps the local copy.
    try {
      await ref.read(settingsRepositoryProvider).savePricingRegion(region);
    } catch (_) {}
    try {
      final packages = await _repo.getCoinPackages(countryCode: region);
      state = state.copyWith(packages: packages);
    } catch (_) {
      // Keep the previously loaded packages — region still recorded.
    }
  }

  /// Submits a withdrawal and refreshes balance + history on success.
  /// Never throws — failures reset the submitting flag so the UI is never
  /// stuck on an in-flight button.
  Future<WithdrawalResult> withdraw(WithdrawalRequest request) async {
    if (state.isSubmitting) {
      return const WithdrawalResult(success: false, message: 'Already processing');
    }
    state = state.copyWith(isSubmitting: true);
    try {
      final result = await _repo.requestWithdrawal(request);
      if (result.success) {
        // The withdrawal is accepted. A failed read must never invite the
        // user to submit another withdrawal for the same funds.
        try {
          final balance = await _repo.getBalance();
          final history = await _repo.getWithdrawalHistory();
          final transactions = await _repo.getTransactions();
          state = state.copyWith(
            balance: balance,
            history: history,
            transactions: transactions,
          );
        } catch (_) {
          final record = result.record;
          if (record != null) {
            state = state.copyWith(history: [record, ...state.history]);
          }
        }
        state = state.copyWith(isSubmitting: false);
      } else {
        state = state.copyWith(isSubmitting: false);
      }
      return result;
    } catch (_) {
      state = state.copyWith(isSubmitting: false);
      return const WithdrawalResult(
        success: false,
        message: 'Could not confirm the withdrawal. Check your history before retrying.',
      );
    }
  }

  /// Purchase coins. Demo mode credits immediately; Supabase mode returns a
  /// Stripe Checkout URL (credited by webhook). The follow-up refresh is
  /// best-effort: a transient read failure after a successful credit must
  /// never turn a successful purchase into a reported failure.
  Future<CoinPurchaseResult> purchaseCoins({
    required int coins,
    required int amountCents,
  }) async {
    final result = await _repo.purchaseCoins(
      coins: coins,
      amountCents: amountCents,
      countryCode: state.countryCode,
    );
    if (result.purchased) {
      try {
        final balance = await _repo.getBalance();
        final transactions = await _repo.getTransactions();
        state = state.copyWith(
          balance: balance,
          transactions: transactions,
        );
      } catch (_) {
        // Coins are already credited — leave the stale balance in place
        // rather than reporting a failure for a completed purchase.
      }
    }
    return result;
  }

  /// Purchase coins via mobile money and wait (up to ~60 s) for the user to
  /// confirm the USSD/STK push on their phone.
  ///
  /// Returns [CoinPurchaseResult.purchased] once the webhook credits the
  /// coins; [CoinPurchaseResult.mobileMoney] with [timedOut] when the user
  /// hasn't confirmed in time (the charge may still complete and credit
  /// automatically). Throws [StateError] when the charge was declined.
  Future<CoinPurchaseResult> purchaseCoinsMobileMoney({
    required int coins,
    required MobileMoneyProvider provider,
    required String phone,
  }) async {
    final created = await _repo.purchaseCoinsMobileMoney(
      coins: coins,
      provider: provider,
      phone: phone,
      countryCode: state.countryCode,
    );
    final reference = created.mobileMoneyReference;
    if (reference == null) return created;

    for (var i = 0; i < 20; i++) {
      await Future.delayed(const Duration(seconds: 3));
      final status = await _repo.mobileMoneyChargeStatus(reference);
      if (status == MobileMoneyChargeStatus.success) {
        try {
          final balance = await _repo.getBalance();
          final transactions = await _repo.getTransactions();
          state = state.copyWith(
            balance: balance,
            transactions: transactions,
          );
        } catch (_) {
          // Coins are already credited server-side — never report a failure
          // for a completed purchase because a refresh hiccuped.
        }
        return const CoinPurchaseResult.purchased();
      }
      if (status == MobileMoneyChargeStatus.failed) {
        throw StateError('The payment was not completed.');
      }
    }
    return CoinPurchaseResult.mobileMoney(reference, timedOut: true);
  }
}

final walletProvider = NotifierProvider<WalletNotifier, WalletState>(
  WalletNotifier.new,
);

/// Buys coins and, when the backend returns a Stripe Checkout URL, opens it
/// in the OS browser (coins arrive via the webhook once payment completes).
/// Demo mode credits immediately and returns [CoinPurchaseResult.purchased].
///
/// This is the single shared checkout launch for every coin top-up entry
/// point (wallet "Add Coins", the live gift sheet's "Add coins") — mirroring
/// how premium entry points share `openPremiumCheckout`. Throws [StateError]
/// when the browser cannot be opened so the calling sheet surfaces a real
/// failure instead of claiming a checkout that never started.
Future<CoinPurchaseResult> openCoinCheckout(
  WidgetRef ref, {
  required int coins,
  required int amountCents,
}) async {
  final notifier = ref.read(walletProvider.notifier);
  final result = await notifier.purchaseCoins(
    coins: coins,
    amountCents: amountCents,
  );
  final checkoutUrl = result.checkoutUrl;
  if (checkoutUrl == null) return result;
  final launched = await launchUrl(
    Uri.parse(checkoutUrl),
    mode: LaunchMode.externalApplication,
  );
  if (!launched) {
    throw StateError('Could not open the payment page');
  }
  return result;
}
