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
/// payment provider is unconfigured Ã¢â‚¬â€ the UI shows a graceful message
/// instead of a hard failure.
class PaymentUnavailableException implements Exception {
  const PaymentUnavailableException([this.message = 'Payments are not configured yet.']);

  final String message;

  @override
  String toString() => message;
}

/// A hosted Stripe session must open only the provider's HTTPS checkout page.
String validatedCheckoutUrl(String value) {
  final uri = Uri.tryParse(value);
  if (uri == null || uri.scheme != 'https' ||
      uri.host != 'checkout.stripe.com' || uri.userInfo.isNotEmpty ||
      (uri.hasPort && uri.port != 443) || uri.path.isEmpty) {
    throw const PaymentUnavailableException('Checkout did not return a valid payment page.');
  }
  return value;
}

// Ã¢â€â‚¬Ã¢â€â‚¬ Mock implementation (demo mode / widget tests) Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

/// Demo implementation Ã¢â‚¬â€ returns a demo Checkout URL. Real money never
/// moves in demo mode (widget tests / unconfigured backend).

// Ã¢â€â‚¬Ã¢â€â‚¬ Supabase implementation Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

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
        return validatedCheckoutUrl(data['url'] as String);
      }
      throw const PaymentUnavailableException(
        'The checkout session did not return a URL.',
      );
    } on PaymentUnavailableException {
      rethrow;
    } on FunctionException catch (error) {
      if (error.status == 503) throw const PaymentUnavailableException();
      throw const PaymentUnavailableException('Checkout could not start. Check your connection and try again.');
    } catch (_) {
      // The Edge Function is not deployed or the provider is unconfigured Ã¢â‚¬â€
      // surface a graceful message instead of a hard failure.
      throw const PaymentUnavailableException('Checkout could not start. Check your connection and try again.');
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

// Ã¢â€â‚¬Ã¢â€â‚¬ Riverpod provider Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

final paymentRepositoryProvider = Provider<PaymentRepository>((ref) {
  final client = SupabaseConfig.tryResolveClient();
  if (client != null) {
    return SupabasePaymentRepository(client: client);
  }
  if (!SupabaseConfig.isConfigured) {
    throw StateError('Supabase is not configured. Build with production credentials.');
  }
  throw StateError(
    'Supabase is configured but the client could not be resolved. '
    'Ensure Supabase.init() completed successfully.',
  );
});
