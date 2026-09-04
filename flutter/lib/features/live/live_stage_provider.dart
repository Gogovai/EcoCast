import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../repositories/authentication_repository.dart';
import '../../repositories/live_host_repository.dart';
import '../../repositories/live_repository.dart';
import 'live_host_data.dart';

/// The current user's stage state in a room (listener / pending / speaker /
/// rejected), streamed from realtime member + speaker-request changes.
///
/// autoDispose: the room screen / HUD hold it while mounted; leaving the
/// room disposes it and tears down the Supabase realtime channel.
final liveStageStatusProvider =
    StreamProvider.autoDispose.family<LiveStageStatus, int>((ref, roomId) {
  final repo = ref.watch(liveHostRepositoryProvider);
  return repo.stageStatusStream(roomId);
});

/// The room's live status ('live' / 'ended') — the room screen watches this
/// to close gracefully when the host ends the room or cleanup finishes it.
/// autoDispose so the realtime channel is removed when the room closes.
final liveRoomStatusProvider =
    StreamProvider.autoDispose.family<String?, int>((ref, roomId) {
  final repo = ref.watch(liveRepositoryProvider);
  return repo.roomStatusStream(roomId);
});

/// The current user's membership role in [roomId] ('host', 'co_host',
/// 'speaker', 'moderator' or 'listener'), resolved from the room roster.
///
/// Used to grant moderators chat-moderation controls. Falls back to
/// 'listener' when the roster can't be resolved or the user isn't a member
/// (e.g. the mock roster, which only knows simulated audience members).
final liveRoomMyRoleProvider =
    FutureProvider.autoDispose.family<String, int>((ref, roomId) async {
  final me = ref.watch(currentUserProvider)?.id;
  if (me == null) return 'listener';
  final repo = ref.watch(liveHostRepositoryProvider);
  try {
    final audience = await repo.getAudience(roomId);
    for (final member in audience) {
      if (member.id == me) return member.role;
    }
  } catch (_) {
    // A failed roster lookup must never break the room.
  }
  return 'listener';
});
