import 'dart:async';

import 'package:ecocast/features/live/bible/bible_models.dart';
import 'package:ecocast/features/live/bible/bible_repository.dart';
import 'package:ecocast/features/live/bible/scripture_broadcast_provider.dart';
import 'package:ecocast/features/live/creator/bible_verse_shield_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _TestBibleRepository extends BibleRepository {
  final requestedVersions = <String>[];

  @override
  Future<ScripturePassage?> searchReference({
    required String version,
    required String reference,
  }) async {
    requestedVersions.add(version);
    final parsed = BibleRepository.parseReference(reference);
    if (parsed == null) return null;
    final verse = BibleVerse(
      version: version,
      book: parsed.book,
      chapter: parsed.chapter,
      verse: parsed.verseStart,
      text: 'Verse text in $version',
    );
    return ScripturePassage(
      version: version,
      book: parsed.book,
      chapter: parsed.chapter,
      verseStart: parsed.verseStart,
      verseEnd: parsed.verseEnd,
      verses: [verse],
    );
  }

  @override
  Future<BibleVerse?> nextVerse({
    required String version,
    required String book,
    required int chapter,
    required int verse,
  }) async => BibleVerse(
    version: version,
    book: book,
    chapter: chapter,
    verse: verse + 1,
    text: 'Next verse text',
  );
}

class _SeededBroadcastNotifier extends ScriptureBroadcastNotifier {
  _SeededBroadcastNotifier(this.initialPassage);

  final ScripturePassage? initialPassage;

  @override
  ScripturePassage? build() => initialPassage;
}

const _initialPassage = ScripturePassage(
  version: 'NIV',
  book: 'John',
  chapter: 3,
  verseStart: 16,
  verseEnd: 16,
  verses: [
    BibleVerse(
      version: 'NIV',
      book: 'John',
      chapter: 3,
      verse: 16,
      text: 'Current verse text',
    ),
  ],
);

Future<void> _pumpScreen(
  WidgetTester tester, {
  required _TestBibleRepository repository,
  ScripturePassage? initialPassage,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        bibleRepositoryProvider.overrideWithValue(repository),
        if (initialPassage != null)
          scriptureBroadcastProvider.overrideWith(
            () => _SeededBroadcastNotifier(initialPassage),
          ),
      ],
      child: const MaterialApp(home: BibleVerseShieldScreen(roomId: 1)),
    ),
  );
  await tester.pumpAndSettle();
}

class _SlowShare extends ScriptureBroadcastNotifier {
  final saved = Completer<void>();
  @override
  Future<void> broadcast(ScripturePassage passage) {
    state = passage;
    return saved.future;
  }
}

void main() {
  testWidgets('Select verse returns to the room before the write completes', (tester) async {
    final share = _SlowShare();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        bibleRepositoryProvider.overrideWithValue(_TestBibleRepository()),
        scriptureBroadcastProvider.overrideWith(() => share),
      ],
      child: MaterialApp(home: Scaffold(body: Consumer(
        builder: (context, ref, _) => TextButton(
          onPressed: () => Navigator.push(context, MaterialPageRoute(
            builder: (_) => const BibleVerseShieldScreen(roomId: 1),
          )),
          child: Text(ref.watch(scriptureBroadcastProvider)?.reference ?? 'Open Bible'),
        ),
      ))),
    ));
    await tester.tap(find.text('Open Bible'));
    await tester.pumpAndSettle();
    final select = find.text('Select verse').first;
    await tester.ensureVisible(select);
    await tester.pumpAndSettle();
    await tester.tap(select);
    await tester.pumpAndSettle();
    expect(find.byType(BibleVerseShieldScreen), findsNothing);
    expect(find.text('Open Bible'), findsNothing);
    expect(share.saved.isCompleted, isFalse);
    share.saved.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('browse versions lists and applies a translation', (
    tester,
  ) async {
    final repository = _TestBibleRepository();
    await _pumpScreen(tester, repository: repository);

    await tester.tap(find.text('Browse versions'));
    await tester.pumpAndSettle();
    expect(find.text('King James Version'), findsOneWidget);

    await tester.tap(find.text('King James Version'));
    await tester.pumpAndSettle();
    expect(repository.requestedVersions, contains('KJV'));
  });

  testWidgets('See all loads the remaining suggested references', (
    tester,
  ) async {
    final repository = _TestBibleRepository();
    await _pumpScreen(tester, repository: repository);

    expect(find.text('Select verse'), findsNWidgets(2));
    await tester.ensureVisible(find.text('See all'));
    await tester.tap(find.text('See all'));
    await tester.pumpAndSettle();

    expect(find.text('Show fewer'), findsOneWidget);
    expect(find.text('Select verse'), findsNWidgets(4));
  });

  testWidgets('help explains the overlay workflow', (tester) async {
    await _pumpScreen(tester, repository: _TestBibleRepository());

    await tester.tap(find.byIcon(Icons.help_outline));
    await tester.pumpAndSettle();
    expect(find.textContaining('Search for a Bible reference'), findsOneWidget);
    expect(find.text('Got it'), findsOneWidget);
  });

  testWidgets('invalid references show a recoverable search message', (
    tester,
  ) async {
    await _pumpScreen(tester, repository: _TestBibleRepository());

    await tester.enterText(find.byType(TextField), 'not a reference');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(find.textContaining('Could not find that passage'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets('next verse updates the shared live-room passage', (
    tester,
  ) async {
    await _pumpScreen(
      tester,
      repository: _TestBibleRepository(),
      initialPassage: _initialPassage,
    );

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();

    expect(find.text('Display John 3:17 in room'), findsOneWidget);
  });
}
