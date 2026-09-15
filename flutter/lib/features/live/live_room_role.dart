/// The capabilities a user has inside one live room.
enum LiveRoomRole { host, listener, approvedSpeaker }

/// Resolves the base room role from authoritative user and room ownership.
///
/// Approved-speaker promotion is handled separately by the server/member
/// state; ownership always wins for the room creator.
LiveRoomRole resolveLiveRoomRole({
  required String? currentUserId,
  required String? hostUserId,
}) {
  if (currentUserId != null &&
      currentUserId.isNotEmpty &&
      currentUserId == hostUserId) {
    return LiveRoomRole.host;
  }
  return LiveRoomRole.listener;
}