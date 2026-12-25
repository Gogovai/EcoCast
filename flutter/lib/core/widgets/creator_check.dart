import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/supabase_config.dart';

/// Only verified accounts render a check. The server owns the extra gold
/// distinction. Cache one roster across cards on the same screen.
final goldCreatorsProvider = FutureProvider.autoDispose<Set<String>>((
  ref,
) async {
  final client = SupabaseConfig.tryResolveClient();
  if (client == null) return {};
  final rows = await client.from('creator_gold_badges').select('user_id');
  return rows.map((row) => row['user_id'] as String).toSet();
});

class CreatorCheck extends ConsumerWidget {
  const CreatorCheck(this.userId, {super.key, this.size = 16});
  final String userId;
  final double size;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final gold =
        ref.watch(goldCreatorsProvider).value?.contains(userId) ?? false;
    return Icon(
      Icons.verified_rounded,
      size: size,
      color: gold ? const Color(0xFFFFC64B) : const Color(0xFF489BFF),
      semanticLabel: gold ? 'Gold verified' : 'Verified',
    );
  }
}
