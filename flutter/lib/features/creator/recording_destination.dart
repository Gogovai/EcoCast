/// The creator chooses where a finalized live recording appears. Drafts
/// remain unpublished until the creator explicitly presses Publish.
enum RecordingDestination {
  standalone,
  existingPodcast,
  newPodcast,
}

class OwnedRecordingPodcast {
  const OwnedRecordingPodcast({
    required this.id,
    required this.title,
    required this.isPublic,
    required this.status,
  });

  final String id;
  final String title;
  final bool isPublic;
  final String status;

  bool get discoverable => isPublic && status == 'published';
}

/// Validates explicit destinations before the episode update is attempted.
/// Do not reuse a podcast created implicitly during recording finalization
/// when the creator selected "Standalone".
String? resolveRecordingPodcastId(
  RecordingDestination destination, {
  String? existingPodcastId,
  String? newlyCreatedPodcastId,
}) {
  switch (destination) {
    case RecordingDestination.standalone:
      return null;
    case RecordingDestination.existingPodcast:
      final id = existingPodcastId?.trim();
      if (id == null || id.isEmpty) {
        throw StateError('Choose a podcast to publish under.');
      }
      return id;
    case RecordingDestination.newPodcast:
      final id = newlyCreatedPodcastId?.trim();
      if (id == null || id.isEmpty) {
        throw StateError('Create the podcast before saving the recording.');
      }
      return id;
  }
}
