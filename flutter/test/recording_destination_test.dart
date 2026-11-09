import 'package:ecocast/features/creator/recording_destination.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Standalone never links to an implicit or unrelated podcast', () {
    expect(
      resolveRecordingPodcastId(
        RecordingDestination.standalone,
        existingPodcastId: 'old-show-id',
      ),
      isNull,
    );
  });

  test('Existing podcast must be selected explicitly', () {
    expect(
      () => resolveRecordingPodcastId(
        RecordingDestination.existingPodcast,
      ),
      throwsStateError,
    );
    expect(
      resolveRecordingPodcastId(
        RecordingDestination.existingPodcast,
        existingPodcastId: 'owned-show',
      ),
      'owned-show',
    );
  });

  test('New podcast must be created before the recording is linked', () {
    expect(
      () => resolveRecordingPodcastId(RecordingDestination.newPodcast),
      throwsStateError,
    );
    expect(
      resolveRecordingPodcastId(
        RecordingDestination.newPodcast,
        newlyCreatedPodcastId: 'new-show-uuid',
      ),
      'new-show-uuid',
    );
  });

  test('Draft or private podcasts are not Discover destinations', () {
    const draft = OwnedRecordingPodcast(
      id: 'draft-uuid',
      title: 'Private',
      isPublic: false,
      status: 'draft',
    );
    const published = OwnedRecordingPodcast(
      id: 'live-uuid',
      title: 'Public',
      isPublic: true,
      status: 'published',
    );
    expect(draft.discoverable, isFalse);
    expect(published.discoverable, isTrue);
  });
}
