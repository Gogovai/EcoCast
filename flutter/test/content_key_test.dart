import 'package:ecocast/core/share/content_key.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'playlist uses lowercase UUID column while live and podcasts use Id',
    () {
      expect(ContentKey.idColumn('playlist'), 'id');
      for (final kind in ['live-room', 'podcast', 'episode']) {
        expect(ContentKey.idColumn(kind), 'Id');
      }
    },
  );

  test('profile aliases resolve by identity, legacy handles remain usable', () {
    const uuid = '25a600ff-90d8-4c2b-b400-8080ab1fffff';
    final alias = ContentKey.forId('profile', uuid);
    expect(alias, startsWith('s_'));
    expect(ContentKey.profileHandle(alias), '~$uuid');
    expect(ContentKey.profileHandle('creator_1'), 'creator_1');
  });

  test('opaque links round trip and are scoped to the resource', () {
    const uuid = '25a600ff-90d8-4c2b-b400-8080ab1fffff';
    ContentKey.remember('episode', 12789, uuid);
    final key = ContentKey.forId('episode', '12789');
    expect(key, matches(RegExp(r'^s_[a-zA-Z0-9_-]{22}$')));
    expect(ContentKey.uuidFor(key), uuid);
    expect(() => ContentKey.forId('podcast', '12789'), throwsStateError);
    expect(ContentKey.uuidFor('${key.substring(0, 23)}_'), isNull);
    expect(ContentKey.uuidFor('$key/'), isNull);
    expect(ContentKey.uuidFor('12789'), isNull);
  });
}
