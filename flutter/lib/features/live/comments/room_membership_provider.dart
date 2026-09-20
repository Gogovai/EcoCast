import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/supabase_config.dart';
import '../../../repositories/authentication_repository.dart';
import '../../../repositories/fan_club_repository.dart';

/// Whether the signed-in user is an active fan-club member of a room's host.
///
/// Podbean 2025 §14 — Fan Club members get to chat in "members only" rooms
/// and carry the member badge. The live-room models only carry a numeric
/// public room id, so the host's uuid is resolved from `live_audio_rooms`
/// first (the same lookup `LiveHostRepository.getAudience` uses).
///
/// Resolves to `false` in demo mode or on any lookup failure: a room must
/// never become un-chattable because a membership probe failed.
final roomFanClubMembershipProvider = FutureProvider.family<bool, int>((
  ref,
  roomPublicId,
) async {
  final client = SupabaseConfig.tryResolveClient();
  if (client == null) return false;

  final me = ref.watch(currentUserProvider)?.id;
  if (me == null) return false;

  try {
    final room = await client
        .from('live_audio_rooms')
        .select('"HostCreatorId"')
        .eq('"PublicId"', roomPublicId)
        .maybeSingle();
    final hostId = room?['HostCreatorId'] as String?;
    if (hostId == null || hostId == me) return false;
    return await ref.read(fanClubRepositoryProvider).isMember(me, hostId);
  } catch (_) {
    return false;
  }
});
