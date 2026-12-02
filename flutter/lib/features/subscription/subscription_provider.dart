// ═══════════════════════════════════════════════════════════════════
// Premium subscription state + checkout helper.
//
// The authority is server-side: `has_active_premium()` (SECURITY DEFINER)
// returns whether the signed-in user has an active Stripe subscription.
// RLS uses the same function to hide premium episodes, so the app never
// trusts a client-side flag — this provider just mirrors the server.
// ═══════════════════════════════════════════════════════════════════
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/supabase_config.dart';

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
