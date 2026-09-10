import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config/supabase_config.dart';

/// Abstract interface for payments.
///
/// Payments run through the `stripe-checkout` Supabase Edge Function
/// (server-side Stripe secret, never exposed to the client). The client
/// asks for a Checkout Session URL and hands it to the OS browser; the
/// Stripe webhook (handled by the same Edge Function) credits coins /
/// upgrades the creator on `checkout.session.completed`.
abstract class PaymentRepository {
  /// Creates a Stripe Checkout Session URL for a coin top-up.
  ///
  /// Throws [PaymentUnavailableException] when the payment backend is not
  /// deployed/configured yet.
  Future<String> createCoinCheckout({
    required int coins,
    required int amountCents,
  });

  /// Creates a Stripe Checkout Session URL for a Premium (Verified) plan.
  Future<String> createPremiumCheckout({required bool yearly});
}

/// Thrown when the `stripe-checkout` Edge Function is not deployed or the
/// payment provider is unconfigured — the UI shows a graceful message
/// instead of a hard failure.
class PaymentUnavailableException implements Exception {
  const PaymentUnavailableException([this.message = 'Payments are not configured yet.']);

  final String message;

  @override
  String toString() => message;
}

// ── Mock implementation (demo mode / widget tests) ──────────────────────

/// Demo implementation — returns a demo Checkout URL. Real money never
/// moves in demo mode (widget tests / unconfigured backend).
class MockPaymentRepository implements PaymentRepository {
  @override
  Future<String> createCoinCheckout({
    required int coins,
    required int amountCents,
  }) async {
    await Future.delayed(const Duration(milliseconds: 200));
    return 'https://ecocast.app/demo-checkout?coins=$coins';
  }

  @override
  Future<String> createPremiumCheckout({required bool yearly}) async {
    await Future.delayed(const Duration(milliseconds: 200));
    return 'https://ecocast.app/demo-checkout?plan=premium&yearly=$yearly';
  }
}

// ── Supabase implementation ─────────────────────────────────────────────

/// Supabase-backed implementation that calls the `stripe-checkout` Edge
/// Function.
class SupabasePaymentRepository implements PaymentRepository {
  SupabasePaymentRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  Future<String> _checkout(Map<String, Object?> body) async {
    try {
      final result = await _client.functions.invoke('stripe-checkout', body: body);
      final data = result.data;
      if (data is Map && data['url'] is String) {
        return data['url'] as String;
      }
      throw const PaymentUnavailableException(
        'The checkout session did not return a URL.',
      );
    } catch (_) {
      // The Edge Function is not deployed or the provider is unconfigured —
      // surface a graceful message instead of a hard failure.
      throw const PaymentUnavailableException();
    }
  }

  @override
  Future<String> createCoinCheckout({
    required int coins,
    required int amountCents,
  }) {
    return _checkout({
      'mode': 'coins',
      'coins': coins,
      'amount_cents': amountCents,
    });
  }

  @override
  Future<String> createPremiumCheckout({required bool yearly}) {
    return _checkout({
      'mode': 'premium',
      'yearly': yearly,
    });
  }
}

// ── Riverpod provider ───────────────────────────────────────────────────

final paymentRepositoryProvider = Provider<PaymentRepository>((ref) {
  final client = SupabaseConfig.tryResolveClient();
  if (client != null) {
    return SupabasePaymentRepository(client: client);
  }
  if (!SupabaseConfig.isConfigured) {
    return MockPaymentRepository();
  }
  throw StateError(
    'Supabase is configured but the client could not be resolved. '
    'Ensure Supabase.init() completed successfully.',
  );
});
