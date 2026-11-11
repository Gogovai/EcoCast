/// Maps server-owned Live Room recording metadata into saved episode IDs.
/// Call only with rooms fetched using an authenticated creator ID. A room's
/// mere existence or Live status must never yield an episode draft.
Set<int> recordedDraftIdsFromOwnedRoomRows(
  Iterable<Map<String, dynamic>> rooms,
) {
  final ids = <int>{};
  for (final room in rooms) {
    final metadata = room['RecordingMetadata'];
    if (metadata is! Map) continue;
    final raw = metadata['episode_public_id'];
    final id = raw is int ? raw : int.tryParse(raw?.toString() ?? '');
    if (id != null && id > 0) ids.add(id);
  }
  return ids;
}
