import 'package:ecocast/features/live/live_recording_result.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('finalized server recording opens its editor', () {
    final id = finalizedRecordingEpisodeId({
      'ok': true,
      'episode_public_id': 42,
      'audio_url': 'https://example.test/live.mp3',
    });
    expect(id, 42);
    expect(recordingReviewPath(id), '/live-recording/42');
  });

  test('local finalizer supports a safe nested ID', () {
    expect(
      finalizedRecordingEpisodeId({
        'ok': true,
        'episode': {'PublicId': '75'},
      }),
      75,
    );
  });

  test('failed, pending, and missing IDs never open the editor', () {
    expect(finalizedRecordingEpisodeId({'ok': false, 'episode_public_id': 1}), isNull);
    expect(finalizedRecordingEpisodeId({'ok': true}), isNull);
    expect(finalizedRecordingEpisodeId({'ok': true, 'episode_public_id': 0}), isNull);
    expect(finalizedRecordingEpisodeId({'pending': true, 'episode_public_id': 1}), isNull);
    expect(finalizedRecordingEpisodeId({'ok': true, 'pending': true, 'episode_public_id': 1}), isNull);
    expect(finalizedRecordingEpisodeId({'ok': true, 'episode_public_id': 1.5}), isNull);
    expect(recordingReviewPath(null), isNull);
    expect(recordingReviewPath(-1), isNull);
  });
  test('ending a normal, unrecorded Live Room never starts finalization', () {
    expect(hasUnfinalizedServerRecording(null), isFalse);
    expect(hasUnfinalizedServerRecording({}), isFalse);
    expect(hasUnfinalizedServerRecording({'egress_active': false}), isFalse);
    expect(hasUnfinalizedServerRecording({
      'egress_active': false,
      'episode_public_id': 0,
    }), isFalse);
  });

  test('only explicit Egress recording metadata can produce a draft', () {
    expect(hasUnfinalizedServerRecording({
      'egress_id': 'egress-1',
      'egress_storage_path': 'creator/live_10.mp3',
      'egress_active': true,
    }), isTrue);
    // Network interruption after stopping Egress: recovery still allowed.
    expect(hasUnfinalizedServerRecording({
      'egress_id': 'egress-1',
      'egress_storage_path': 'creator/live_10.mp3',
      'egress_active': false,
    }), isTrue);
    expect(hasUnfinalizedServerRecording({
      'egress_id': 'egress-1',
      'egress_storage_path': 'creator/live_10.mp3',
      'episode_public_id': 42,
    }), isFalse);
    expect(hasUnfinalizedServerRecording({
      'egress_id': 'egress-1',
      'egress_storage_path': '',
    }), isFalse);
  });

}
