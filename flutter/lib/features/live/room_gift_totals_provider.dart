import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../repositories/gift_repository.dart';

/// Per-sender gift totals for a live room, derived from the room's real
/// `gift_transactions` stream (Supabase Realtime in production).
///
/// Maps the sender's user uuid → total quantity gifted in this room session.
/// Participant ids on the live stage are user uuids, so the participant grid
/// can show genuine gift counts keyed the same way.
final roomGiftTotalsProvider =
    StreamProvider.autoDispose.family<Map<String, int>, int>((ref, roomId) {
  final repo = ref.watch(giftRepositoryProvider);
  return repo
      .giftStream(roomId)
      .map((events) {
    final counts = <String, int>{};
    for (final e in events) {
      final id = e.senderId;
      if (id == null || id.isEmpty) continue;
      counts[id] = (counts[id] ?? 0) + e.quantity;
    }
    return counts;
  });
});
