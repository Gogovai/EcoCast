// ═══════════════════════════════════════════════════════════════════
// Comment flow: send → render → confirm, and moderation deletes.
//
// Guards the regression where the live chat overlay decided which comments
// were "new" by comparing feed list lengths. The feed is not append-only
// (deletes and soft-delete sentinels remove rows), so one removal put the
// overlay one behind and the next comment — typically the message the viewer
// had just sent — was never rendered.
//
// Also covers the optimistic echo: a sent message renders immediately and the
// realtime echo (a *different* server id) confirms that same row instead of
// appending a second copy of the text.
// ═══════════════════════════════════════════════════════════════════
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ecocast/features/live/comments/comment_models.dart';
import 'package:ecocast/features/live/comments/comment_overlay.dart';
import 'package:ecocast/features/live/comments/comment_provider.dart';
import 'package:ecocast/features/live/comments/comment_repository.dart';

/// Stands in for Supabase: a send is persisted and echoed back over the
/// comment stream with a *server* id, exactly like the realtime insert in
/// [SupabaseLiveCommentRepository] — the local placeholder id is never
/// returned to the client.
class _ServerEchoCommentRepository implements LiveCommentRepository {
  final _controller = StreamController<LiveComment>.broadcast();
  final _comments = <LiveComment>[];
  int _seq = 0;

  /// When true, sends fail (simulating an RPC / room-rule rejection).
  bool failSends = false;
  Completer<void>? nextSend;

  // Plain broadcast stream (like [SupabaseLiveCommentRepository]) — an
  // `async*` wrapper would attach its listener a microtask late and drop an
  // echo added in the same turn as `startListening`.
  @override
  Stream<LiveComment> commentStream(int roomId) =>
      _controller.stream.where((c) => c.roomId == roomId);

  @override
  Stream<LiveComment> resumeCommentStream(int roomId, {DateTime? after}) =>
      commentStream(roomId);

  /// Pushes a comment from another user (no local placeholder involved).
  void pushFromOther(LiveComment comment) {
    _comments.add(comment);
    _controller.add(comment);
  }

  @override
  Future<void> sendComment(int roomId, LiveComment comment) async {
    final pending = nextSend;
    nextSend = null;
    if (pending != null) await pending.future;
    if (failSends) throw const LiveSendException('chat_muted');
    final stored = LiveComment(
      id: 'srv-${++_seq}',
      roomId: roomId,
      authorId: comment.authorId,
      authorName: comment.authorName,
      authorAvatar: comment.authorAvatar,
      authorRole: comment.authorRole,
      text: comment.text,
      timestamp: comment.timestamp,
      replyToId: comment.replyToId,
      replyToName: comment.replyToName,
    );
    _comments.add(stored);
    _controller.add(stored);
  }

  @override
  Future<void> setPinned(int roomId, String commentId, bool pinned) async {}

  @override
  Future<void> deleteComment(int roomId, String commentId) async {
    _comments.removeWhere((c) => c.id == commentId);
  }

  @override
  Future<void> muteUser(int roomId, String userId, {String? reason}) async {}
  @override
  Future<void> unmuteUser(int roomId, String userId) async {}
  @override
  Future<void> blockUser(String userId) async {}
  @override
  Future<void> unblockUser(String userId) async {}
  @override
  Future<List<MutedUser>> getMutedUsers(int roomId) async => const [];
  @override
  Future<List<BlockedUser>> getBlockedUsers() async => const [];
  @override
  Future<void> setChatMode(int roomId, ChatMode mode) async {}
  @override
  Future<ChatMode> getChatMode(int roomId) async => ChatMode.normal;

  void dispose() => _controller.close();
}

LiveComment _comment(
  String id,
  String text, {
  int roomId = 7,
  String authorId = 'other',
}) => LiveComment(
  id: id,
  roomId: roomId,
  authorId: authorId,
  authorName: 'Other User',
  authorAvatar: '',
  authorRole: CommentAuthorRole.viewer,
  text: text,
  timestamp: DateTime(2026),
);

Future<void> _send(
  ProviderContainer container, {
  required String text,
  String authorId = 'me',
}) {
  return container
      .read(liveCommentProvider.notifier)
      .sendComment(
        authorId: authorId,
        authorName: 'Me',
        authorAvatar: '',
        authorRole: CommentAuthorRole.viewer,
        text: text,
      );
}

/// Pumps the overlay over [container]'s feed and settles the entry
/// animations.
Future<void> _pumpOverlay(
  WidgetTester tester,
  ProviderContainer container,
) async {
  tester.view.physicalSize = const Size(400, 700);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        home: Scaffold(
          body: SizedBox(
            height: 420,
            child: LiveCommentOverlay(
              roomId: 7,
              currentUserId: 'me',
              isHost: true,
              isModerator: true,
              maxVisible: 20,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 200));
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump(const Duration(milliseconds: 500));
}

ProviderContainer _containerFor(_ServerEchoCommentRepository repo) {
  final container = ProviderContainer(
    overrides: [liveCommentRepositoryProvider.overrideWithValue(repo)],
  );
  addTearDown(() {
    container.dispose();
    repo.dispose();
  });
  return container;
}

void main() {
  testWidgets('opening a room never copies the previous room feed', (tester) async {
    final repo = _ServerEchoCommentRepository();
    final container = _containerFor(repo);
    container.read(liveCommentProvider.notifier).startListening(6);
    await _send(container, text: 'Prior room only');
    await tester.idle();
    expect(container.read(liveCommentProvider).comments, isNotEmpty);
    await _pumpOverlay(tester, container);
    await _settle(tester);
    expect(find.textContaining('Prior room only'), findsNothing);
    await _send(container, text: 'Current room only');
    await _settle(tester);
    expect(find.textContaining('Current room only'), findsOneWidget);
  });

  test('an old send failure leaves a new room send in progress', () async {
    final repo = _ServerEchoCommentRepository();
    final container = ProviderContainer(
      overrides: [liveCommentRepositoryProvider.overrideWithValue(repo)],
    );
    addTearDown(container.dispose);
    addTearDown(repo.dispose);
    final notifier = container.read(liveCommentProvider.notifier);
    notifier.startListening(7);
    final oldSend = repo.nextSend = Completer<void>();
    final oldResult = expectLater(
      _send(container, text: 'old room'),
      throwsStateError,
    );
    notifier.startListening(8);
    final newSend = repo.nextSend = Completer<void>();
    final newResult = _send(container, text: 'current room');
    oldSend.completeError(StateError('offline'));
    await oldResult;
    expect(container.read(liveCommentProvider).isSending, isTrue);
    expect(
      container.read(liveCommentProvider).comments.single.text,
      'current room',
    );
    newSend.complete();
    await newResult;
  });

  test('a remote unpin clears the room banner', () async {
    final repo = _ServerEchoCommentRepository();
    final container = ProviderContainer(
      overrides: [liveCommentRepositoryProvider.overrideWithValue(repo)],
    );
    addTearDown(container.dispose);
    addTearDown(repo.dispose);
    final notifier = container.read(liveCommentProvider.notifier);
    notifier.startListening(7);
    final pinned = _comment('srv-pin', 'pinned').copyWith(isPinned: true);
    repo.pushFromOther(pinned);
    await Future<void>.delayed(Duration.zero);
    expect(container.read(liveCommentProvider).pinnedComment?.id, 'srv-pin');
    repo.pushFromOther(pinned.copyWith(isPinned: false));
    await Future<void>.delayed(Duration.zero);
    expect(container.read(liveCommentProvider).pinnedComment, isNull);
  });
  group('Optimistic send', () {
    test(
      'a sent comment is visible immediately, before the server echo',
      () async {
        final repo = _ServerEchoCommentRepository();
        final container = _containerFor(repo);
        container.read(liveCommentProvider.notifier).startListening(7);

        final send = _send(container, text: 'hello live room');

        final state = container.read(liveCommentProvider);
        expect(state.comments.map((c) => c.text), contains('hello live room'));
        expect(state.isSending, isTrue);

        await send;
        expect(container.read(liveCommentProvider).isSending, isFalse);
      },
    );

    test(
      'the server echo confirms the placeholder instead of duplicating it',
      () async {
        final repo = _ServerEchoCommentRepository();
        final container = _containerFor(repo);
        container.read(liveCommentProvider.notifier).startListening(7);

        await _send(container, text: 'confirmed once');
        // Realtime echo is delivered asynchronously.
        await Future<void>.delayed(const Duration(milliseconds: 60));

        final comments = container.read(liveCommentProvider).comments;
        expect(comments.where((c) => c.text == 'confirmed once').length, 1);
        final confirmed = comments.singleWhere(
          (c) => c.text == 'confirmed once',
        );
        // The row carries the server id but keeps the placeholder's feed key so
        // the feed updates that row in place.
        expect(confirmed.id, startsWith('srv-'));
        expect(confirmed.clientRef, startsWith('local-'));
        expect(confirmed.feedKey, confirmed.clientRef);
      },
    );

    test('a rejected send leaves no ghost comment in the feed', () async {
      final repo = _ServerEchoCommentRepository()..failSends = true;
      final container = _containerFor(repo);
      container.read(liveCommentProvider.notifier).startListening(7);

      await expectLater(
        _send(container, text: 'rejected message'),
        throwsA(isA<LiveSendException>()),
      );

      final state = container.read(liveCommentProvider);
      expect(state.comments, isEmpty);
      expect(state.isSending, isFalse);
    });

    test('replies keep their target through the echo', () async {
      final repo = _ServerEchoCommentRepository();
      final container = _containerFor(repo);
      container.read(liveCommentProvider.notifier).startListening(7);

      await repo.sendComment(7, _comment('srv-parent', 'parent message'));
      await Future<void>.delayed(const Duration(milliseconds: 60));

      await container
          .read(liveCommentProvider.notifier)
          .sendComment(
            authorId: 'me',
            authorName: 'Me',
            authorAvatar: '',
            authorRole: CommentAuthorRole.viewer,
            text: 'my reply',
            replyToId: 'srv-parent',
            replyToName: 'Other User',
          );
      await Future<void>.delayed(const Duration(milliseconds: 60));

      final reply = container
          .read(liveCommentProvider)
          .comments
          .singleWhere((c) => c.text == 'my reply');
      expect(reply.replyToId, 'srv-parent');
      expect(reply.replyToName, 'Other User');
    });
  });

  group('Feed rendering', () {
    testWidgets('a comment that arrives right after a delete still renders', (
      tester,
    ) async {
      final repo = _ServerEchoCommentRepository();
      final container = _containerFor(repo);
      await _pumpOverlay(tester, container);
      await tester.pump(const Duration(milliseconds: 100));

      repo.pushFromOther(_comment('a1', 'first message'));
      repo.pushFromOther(_comment('a2', 'second message'));
      await _settle(tester);
      expect(find.text('first message'), findsOneWidget);
      expect(find.text('second message'), findsOneWidget);

      // Moderation removes a comment: the feed shrinks by one.
      await container.read(liveCommentProvider.notifier).deleteComment('a1');
      await _settle(tester);

      // The next comment must still reach the screen.
      repo.pushFromOther(_comment('a3', 'after the delete'));
      await _settle(tester);
      expect(find.text('after the delete'), findsOneWidget);
    });

    testWidgets('a soft-delete sentinel does not stall the feed', (
      tester,
    ) async {
      final repo = _ServerEchoCommentRepository();
      final container = _containerFor(repo);
      await _pumpOverlay(tester, container);
      await tester.pump(const Duration(milliseconds: 100));

      repo.pushFromOther(_comment('b1', 'before sentinel'));
      await _settle(tester);
      expect(find.text('before sentinel'), findsOneWidget);

      // Soft-delete propagation: provider drops the row, feed shrinks.
      repo.pushFromOther(
        LiveComment(
          id: 'b1',
          roomId: 7,
          authorId: '',
          authorName: '',
          authorAvatar: '',
          authorRole: CommentAuthorRole.system,
          text: '',
          timestamp: DateTime(2026),
          isLeave: true,
        ),
      );
      await _settle(tester);

      repo.pushFromOther(_comment('b2', 'after sentinel'));
      await _settle(tester);
      expect(find.text('after sentinel'), findsOneWidget);
    });

    testWidgets('an update to an already rendered row refreshes it in place', (
      tester,
    ) async {
      final repo = _ServerEchoCommentRepository();
      final container = _containerFor(repo);
      await _pumpOverlay(tester, container);
      await tester.pump(const Duration(milliseconds: 100));

      repo.pushFromOther(_comment('c1', 'pinned candidate'));
      await _settle(tester);
      expect(find.text('pinned candidate'), findsOneWidget);

      // Same id, enriched payload — the repo re-emits rows for pin / reply
      // enrichment, and the bubble reads those fields.
      repo.pushFromOther(
        LiveComment(
          id: 'c1',
          roomId: 7,
          authorId: 'other',
          authorName: 'Other User',
          authorAvatar: '',
          authorRole: CommentAuthorRole.viewer,
          text: 'pinned candidate',
          timestamp: DateTime(2026),
          replyToName: 'Aya Nakamura',
        ),
      );
      await _settle(tester);

      // One row, showing the refreshed data.
      expect(find.text('pinned candidate'), findsOneWidget);
      expect(find.textContaining('Aya Nakamura'), findsOneWidget);
    });

    testWidgets('a sent comment renders once, before and after confirmation', (
      tester,
    ) async {
      final repo = _ServerEchoCommentRepository();
      final container = _containerFor(repo);
      await _pumpOverlay(tester, container);
      container.read(liveCommentProvider.notifier).startListening(7);
      await _settle(tester);

      await container
          .read(liveCommentProvider.notifier)
          .sendComment(
            authorId: 'me',
            authorName: 'Me',
            authorAvatar: '',
            authorRole: CommentAuthorRole.viewer,
            text: 'my own message',
          );
      await _settle(tester);
      expect(find.text('my own message'), findsOneWidget);

      // The realtime echo lands with the server id — the same row updates,
      // it must not be shown twice.
      await _settle(tester);
      expect(find.text('my own message'), findsOneWidget);

      final rendered = container
          .read(liveCommentProvider)
          .comments
          .where((c) => c.text == 'my own message');
      expect(rendered.length, 1);
    });
  });
}
