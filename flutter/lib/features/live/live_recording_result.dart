/// Identifies a completed live-recording draft returned by finalization.
/// A successful HTTP response is insufficient: an actual positive public ID
/// must be present before the creator can be sent to the review editor.
int? finalizedRecordingEpisodeId(Object? payload) {
  if (payload is! Map || payload['ok'] != true || payload['pending'] == true) {
    return null;
  }

  final nested = payload['episode'];
  final raw = payload['episode_public_id'] ??
      payload['episode_id'] ??
      payload['episodeId'] ??
      payload['public_id'] ??
      payload['publicId'] ??
      (nested is Map ? (nested['PublicId'] ?? nested['publicId']) : null);

  final id = raw is int ? raw : int.tryParse(raw?.toString() ?? '');
  return id != null && id > 0 ? id : null;
}

/// Returns the editor path only for recordings actually saved to the backend.
String? recordingReviewPath(int? episodeId) =>
    episodeId != null && episodeId > 0
        ? '/live-recording/$episodeId'
        : null;

  
/// Only a host-initiated Egress recording is eligible for finalization.
/// Merely starting or ending a Live Room must NEVER create an episode/podcast.
/// A saved draft is already finalized and only needs the private editor.
bool hasUnfinalizedServerRecording(Object? metadata) {
  if (metadata is! Map) return false;
  final id = metadata['egress_id'];
  final path = metadata['egress_storage_path'];
  final draftId = metadata['episode_public_id'];
  final hasDraft = (draftId is int && draftId > 0) ||
      (int.tryParse(draftId?.toString() ?? '') ?? 0) > 0;
  return !hasDraft &&
      id is String && id.trim().isNotEmpty &&
      path is String && path.trim().isNotEmpty;
}
