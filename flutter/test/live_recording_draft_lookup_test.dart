import 'package:ecocast/features/creator/live_recording_draft_lookup.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('only finalized recording IDs enable Studio Review controls', () {
    expect(recordedDraftIdsFromOwnedRoomRows([
      {'RecordingMetadata': null},
      {'RecordingMetadata': {}},
      {'RecordingMetadata': {'egress_id': 'active', 'egress_active': true}},
      {'RecordingMetadata': {'episode_public_id': -1}},
      {'RecordingMetadata': {'episode_public_id': 'not-a-number'}},
    ]), isEmpty);
  });

  test('saved recording IDs parse, validate and deduplicate', () {
    expect(recordedDraftIdsFromOwnedRoomRows([
      {'RecordingMetadata': {'episode_public_id': 8}},
      {'RecordingMetadata': {'episode_public_id': '16'}},
      {'RecordingMetadata': {'episode_public_id': 8}},
      {'RecordingMetadata': {'episode_public_id': 0}},
    ]), {8, 16});
  });
}
