import 'package:flutter_test/flutter_test.dart';
import 'package:ecocast/features/player/engagement_tracker.dart';

void main() {
  test('engagement maps public episode 49 to its UUID for inserts', () {
    const episodeUuid = 'bb057e73-82e1-4ce7-bb9f-386c09421710';
    final mapping = engagementEpisodeUuidIndex([
      {
        'PublicId': 49,
        'Id': episodeUuid,
      },
      {
        'PublicId': 50,
        'Id': 'be3a9bbf-05e1-4c99-877d-59a308607df0',
      },
    ]);

    expect(mapping[49], episodeUuid);
    expect(mapping[50], isNotNull);
    expect(mapping[49], isNot('49'));
  });

  test('invalid identity rows are not used to write UUID columns', () {
    final mapping = engagementEpisodeUuidIndex([
      {'PublicId': 0, 'Id': 'ignored'},
      {'PublicId': null, 'Id': 'ignored'},
      {'PublicId': 49, 'Id': null},
      {'PublicId': 50, 'Id': ''},
      {'PublicId': 51, 'Id': 'f01d36fa-04ce-4ab1-9a91-bf6d6ae5c50c'},
    ]);

    expect(mapping.containsKey(0), isFalse);
    expect(mapping.containsKey(49), isFalse);
    expect(mapping.containsKey(50), isFalse);
    expect(mapping[51], 'f01d36fa-04ce-4ab1-9a91-bf6d6ae5c50c');
  });
}
