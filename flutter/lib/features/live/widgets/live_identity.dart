import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/supabase_config.dart';
import '../../../core/widgets/creator_check.dart';

// Combine names mounted in a single frame into bounded reads. Never use
// participant display names or a client-supplied role as verification.
class _VerificationBatch {
  final _pending = <String, Completer<bool>>{};
  Future<bool> lookup(String id) {
    if (_pending.isEmpty) scheduleMicrotask(_flush);
    return (_pending[id] ??= Completer<bool>()).future;
  }

  Future<void> _flush() async {
    final requests = Map.of(_pending);
    _pending.clear();
    final ids = requests.keys.toList();
    final client = SupabaseConfig.tryResolveClient();
    for (var i = 0; i < ids.length; i += 64) {
      final group = ids.skip(i).take(64).toList();
      final verified = <String>{};
      try {
        if (client != null) {
          final rows = await client
              .from('creator_profiles')
              .select('user_id')
              .eq('is_verified', true)
              .inFilter('user_id', group);
          verified.addAll(rows.map((r) => r['user_id'] as String));
        }
      } catch (_) {
        // A failed read must not block chat or grant a check.
      } finally {
        for (final id in group) {
          requests[id]!.complete(verified.contains(id));
        }
      }
    }
  }
}

final _batch = Provider((ref) => _VerificationBatch());
final liveVerifiedProvider = FutureProvider.autoDispose.family<bool, String>(
  (ref, id) => ref.read(_batch).lookup(id),
);

class LiveIdentity extends ConsumerWidget {
  const LiveIdentity(
    this.userId,
    this.child, {
    super.key,
    this.centered = false,
  });
  final String userId;
  final Widget child;
  final bool centered;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (userId.isEmpty || ref.watch(liveVerifiedProvider(userId)).value != true)
      return child;
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: centered
          ? MainAxisAlignment.center
          : MainAxisAlignment.start,
      children: [
        Flexible(child: child),
        const SizedBox(width: 3),
        CreatorCheck(userId, size: centered ? 12 : 15),
      ],
    );
  }
}
