// ═══════════════════════════════════════════════════════════════════
// Premium subscription state + checkout helper.
//
// The authority is server-side: `has_active_premium()` (SECURITY DEFINER)
// returns whether the signed-in user has an active Stripe subscription.
// RLS uses the same function to hide premium episodes, so the app never
// trusts a client-side flag — this provider just mirrors the server.
// ═══════════════════════════════════════════════════════════════════
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/supabase_config.dart';
import '../../repositories/payment_repository.dart';

/// Whether the signed-in user has an active Premium subscription.
/// `false` in demo mode, when signed out, or on any error (fail closed).
final premiumSubscriberProvider = FutureProvider<bool>((ref) async {
  final client = SupabaseConfig.tryResolveClient();
  if (client == null) return false;
  final user = client.auth.currentUser;
  if (user == null) return false;
  try {
    final result = await client.rpc('has_active_premium');
    return result == true;
  } catch (_) {
    return false;
  }
});

/// Opens the Stripe Premium checkout (monthly or yearly) in the browser.
/// Throws when the checkout session cannot be created (e.g. the edge
/// function is not deployed or the price is not configured).
Future<void> openPremiumCheckout(WidgetRef ref, {required bool yearly}) async {
  final repo = ref.read(paymentRepositoryProvider);
  final url = await repo.createPremiumCheckout(yearly: yearly);
  await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
}