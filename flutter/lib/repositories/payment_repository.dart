import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/config/supabase_config.dart';

/// Until store-specific billing approval, digital coin purchases run on web.
final paystackCoinsAvailableProvider = FutureProvider.autoDispose<bool>((ref) async {
  if (!kIsWeb) return false;
  final client = SupabaseConfig.tryResolveClient();
  if (client?.auth.currentUser == null) return false;
  final response = await client!.functions.invoke(
    'mobile-money-checkout', body: {'mode': 'availability'},
  );
  return response.data is Map && response.data['coins'] == true;
});
