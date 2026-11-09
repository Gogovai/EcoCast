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
