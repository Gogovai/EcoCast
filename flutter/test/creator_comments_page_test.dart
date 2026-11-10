import 'dart:async';

import 'package:ecocast/features/creator/creator_comments_page.dart';
import 'package:ecocast/repositories/creator_comments_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

final _comment = CreatorComment(
  id: 41,
  episodePublicId: 12,
  episodeTitle: 'A standalone episode',
  body: 'An important listener thought',
  likes: 0,
  createdAt: DateTime.utc(2026, 11, 10),
  authorName: 'A listener',
  authorAvatar: '',
);

class _Repository extends Fake implements CreatorCommentsRepository {
  final List<Future<List<CreatorComment>>> loads = [];
  bool removed = true;
  int deleteCalls = 0;
  Completer<bool>? deleteGate;

  @override
  Future<List<CreatorComment>> getComments() =>
      loads.isEmpty ? Future.value([_comment]) : loads.removeAt(0);

  @override
  Future<bool> deleteComment(int commentId) async {
    deleteCalls++;
    expect(commentId, _comment.id);
    final gate = deleteGate;
    if (gate != null) return gate.future;
    return removed;
  }
}

Future<void> _pumpPage(WidgetTester tester, _Repository repository) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        creatorCommentsRepositoryProvider.overrideWithValue(repository),
      ],
      child: const MaterialApp(home: CreatorCommentsPage()),
    ),
  );
  await tester.pump();
  await tester.pump();
}

Future<void> _confirmDelete(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Delete comment'));
  await tester.pump(const Duration(milliseconds: 250));
  await tester.tap(find.widgetWithText(TextButton, 'Delete'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 200));
}

void main() {
  testWidgets('false deletion preserves the row and explains how to retry', (
    tester,
  ) async {
    final repository = _Repository()..removed = false;
    await _pumpPage(tester, repository);
    await _confirmDelete(tester);

    expect(repository.deleteCalls, 1);
    expect(find.text(_comment.body), findsOneWidget);
    expect(
      find.text('Comment was not deleted. Refresh and try again.'),
      findsOneWidget,
    );
    expect(
      tester
          .widget<IconButton>(
            find.byKey(ValueKey('delete-comment-${_comment.id}')),
          )
          .onPressed,
      isNotNull,
    );
  });

  testWidgets('a refresh started before deletion cannot resurrect its row', (
    tester,
  ) async {
    final repository = _Repository();
    await _pumpPage(tester, repository);
    final refresh = Completer<List<CreatorComment>>();
    repository.loads.add(refresh.future);
    await tester.tap(find.byTooltip('Refresh comments'));
    await tester.pump();
    await _confirmDelete(tester);
    expect(find.text(_comment.body), findsNothing);

    refresh.complete([_comment]);
    await tester.pump();
    await tester.pump();
    expect(find.text(_comment.body), findsNothing);
    expect(find.text('No comments yet'), findsOneWidget);
  });

  testWidgets('the newest refresh result wins over an older failed request', (
    tester,
  ) async {
    final repository = _Repository();
    await _pumpPage(tester, repository);
    final first = Completer<List<CreatorComment>>();
    final second = Completer<List<CreatorComment>>();
    repository.loads.addAll([first.future, second.future]);
    await tester.tap(find.byTooltip('Refresh comments'));
    await tester.pump();
    await tester.tap(find.byTooltip('Refresh comments'));
    await tester.pump();
    second.complete([]);
    await tester.pump();
    first.completeError(StateError('stale network failure'));
    await tester.pump();

    expect(find.text('No comments yet'), findsOneWidget);
    expect(find.textContaining('Could not'), findsNothing);
  });

  testWidgets(
    'a pending delete disables its row action and prevents duplicates',
    (tester) async {
      final repository = _Repository()..deleteGate = Completer<bool>();
      await _pumpPage(tester, repository);
      await _confirmDelete(tester);
      expect(repository.deleteCalls, 1);
      expect(
        tester
            .widget<IconButton>(
              find.byKey(ValueKey('delete-comment-${_comment.id}')),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(find.byTooltip('Delete comment'), warnIfMissed: false);
      await tester.pump();
      expect(repository.deleteCalls, 1);
      repository.deleteGate!.complete(true);
      await tester.pump();
      expect(find.text(_comment.body), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
