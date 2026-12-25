import 'package:ecocast/features/live/bible/bible_repository.dart';
import 'package:ecocast/features/live/bible/scripture_search.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('KJV is available offline for both short and full references', () async {
    final source = BibleRepository();
    final short = await source.searchReference(version: 'KJV', reference: 'mat 3 4');
    final full = await source.searchReference(version: 'KJV', reference: 'Matthew 3:4');
    expect(short?.verses.single.text, contains('raiment'));
    expect(short?.verses.single.text, full?.verses.single.text);
    expect(short?.version, 'KJV');
  });

  TestWidgetsFlutterBinding.ensureInitialized();
  test('shorthand resolves to the exact bundled WEB passage', () async {
    final repo = BibleRepository();
    for (final query in [
      'mat 3 4',
      'Matthew 3:4',
      'Mt. 3:4',
      'Matthew chapter three verse four',
    ]) {
      final p = await repo.searchReference(version: 'WEB', reference: query);
      expect(p?.book, 'Matthew');
      expect(p?.fullText.toLowerCase(), contains('locusts'));
    }
    expect(BibleRepository.parseReference('1 jn 3 4')?.book, '1 John');
    expect(BibleRepository.parseReference('Mat 29 1'), isNull);
    expect(BibleRepository.parseReference('Mat 3:8-2'), isNull);
    expect(
      await repo.searchReference(version: 'WEB', reference: 'Matthew 3:17-18'),
      isNull,
    );
  });
  test(
    'suggests a passage from distinctive words without a book or chapter',
    () async {
      expect(
        await ScriptureIndex.shared.suggest(
          'John wore camel hair and ate locusts with wild honey',
        ),
        contains('Matthew 3:4'),
      );
      expect(await ScriptureIndex.shared.suggest('the and with you'), isEmpty);
    },
  );
}
