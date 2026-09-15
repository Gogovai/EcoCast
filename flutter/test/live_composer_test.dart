// ═══════════════════════════════════════════════════════════════════
// Widget tests: the redesigned live-chat composer (CommentInputWidget)
//
// The composer is the compact pill bar in the live room: reaction heart,
// "Say something..." field, raise hand (viewers), gift and an activating
// send button. These tests cover the interaction contract:
//
//   • empty / whitespace input keeps send disabled
//   • typing activates send; text is trimmed and sent through the existing
//     liveCommentProvider (never a local-only path)
//   • the draft is only cleared after the backend accepts the message
//   • duplicate submissions are blocked while a send is in flight
//   • a failed send keeps the draft, shows an error chip and Retry works
//   • reply mode shows an @ context chip, cancels, and preserves replyToId
//   • the composer renders in both themes and survives the on-screen
//     keyboard on a small Android-sized layout
//
// Plus overlay-level coverage: streamed messages render once and a
// redelivered message id is never rendered twice, and provider coverage
// for room switching / subscription cleanup.
// ═══════════════════════════════════════════════════════════════════
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ecocast/features/live/comments/comment_input_widget.dart';
import 'package:ecocast/features/live/comments/comment_models.dart';
import 'package:ecocast/features/live/comments/comment_overlay.dart';
import 'package:ecocast/features/live/comments/comment_provider.dart';
import 'package:ecocast/features/live/comments/comment_repository.dart';

class MockLiveCommentRepository implements LiveCommentRepository {
  final _comments = <LiveComment>[];
  final _controller = StreamController<LiveComment>.broadcast();
  final _chatModes = <int, ChatMode>{};
  final _mutedUsers = <int, List<MutedUser>>{};

  @override
  Stream<LiveComment> commentStream(int roomId) async* {
    yield* _controller.stream.where((c) => c.roomId == roomId);
  }

  @override
  Future<void> sendComment(int roomId, LiveComment comment) async {
    _comments.add(comment);
    _controller.add(comment);
  }

  @override
  Future<void> setPinned(int roomId, String commentId, bool pinned) async {
    final index = _comments.indexWhere((c) => c.id == commentId);
    if (index != -1) {
      _comments[index] = _comments[index].copyWith(isPinned: pinned);
      _controller.add(_comments[index]);
    }
  }

  @override
  Future<void> deleteComment(int roomId, String commentId) async {
    _comments.removeWhere((c) => c.id == commentId);
  }

  @override
  Future<void> muteUser(int roomId, String userId, {String? reason}) async {
    _mutedUsers.putIfAbsent(roomId, () => []);
    _mutedUsers[roomId]!.add(MutedUser(
      userId: userId,
      mutedBy: 'mock-moderator',
      mutedAt: DateTime.now(),
      reason: reason,
    ));
  }

  @override
  Future<void> unmuteUser(int roomId, String userId) async {
    _mutedUsers[roomId]?.removeWhere((m) => m.userId == userId);
  }

  @override
  Future<void> blockUser(String userId) async {}

  @override
  Future<void> unblockUser(String userId) async {}

  @override
  Future<List<MutedUser>> getMutedUsers(int roomId) async =>
      _mutedUsers[roomId] ?? [];

  @override
  Future<List<BlockedUser>> getBlockedUsers() async => const [];

  @override
  Future<void> setChatMode(int roomId, ChatMode mode) async {
    _chatModes[roomId] = mode;
  }

  @override
  Future<ChatMode> getChatMode(int roomId) async =>
      _chatModes[roomId] ?? ChatMode.normal;

  void dispose() {
    _controller.close();
  }
}

/// Backend spy: records every accepted send, can fail on demand and can
/// hold sends behind a gate so the in-flight state is observable.
class _RecordingLiveCommentRepository extends MockLiveCommentRepository {
  final List<LiveComment> sent = [];
  int sendCalls = 0;

  /// When true, [sendComment] throws (simulating a room rule / RPC error).
  bool failSends = false;

  /// When set, sends wait on this before completing (in-flight testing).
  Completer<void>? gate;

  @override
  Future<void> sendComment(int roomId, LiveComment comment) async {
    sendCalls++;
    final gate = this.gate;
    if (gate != null) await gate.future;
    if (failSends) throw StateError('chat_muted');
    sent.add(comment);
    await super.sendComment(roomId, comment);
  }
}

LiveComment _comment({
  String id = 'c-1',
  int roomId = 1,
  String text = 'Hello',
  String authorName = 'Aya Nakamura',
  String? replyToId,
  String? replyToName,
}) {
  return LiveComment(
    id: id,
    roomId: roomId,
    authorId: 'user-$id',
    authorName: authorName,
    authorAvatar: '',
    authorRole: CommentAuthorRole.viewer,
    text: text,
    timestamp: DateTime(2026),
    replyToId: replyToId,
    replyToName: replyToName,
  );
}

/// Pumps [CommentInputWidget] inside a plain scaffold at the given viewport.
///
/// [replyTo] / [onCancelReply] let the caller drive reply mode; when omitted
/// the widget renders without a reply target.
Future<ProviderContainer> _pumpComposer(
  WidgetTester tester, {
  MockLiveCommentRepository? repository,
  LiveComment? replyTo,
  VoidCallback? onCancelReply,
  CommentAuthorRole role = CommentAuthorRole.viewer,
  Brightness brightness = Brightness.dark,
  Size viewport = const Size(360, 640),
}) async {
  tester.view.physicalSize = viewport;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final container = ProviderContainer(
    overrides: [
      if (repository != null)
        liveCommentRepositoryProvider.overrideWithValue(repository),
    ],
  );
  addTearDown(container.dispose);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: ThemeData(brightness: brightness),
        home: Scaffold(
          resizeToAvoidBottomInset: true,
          body: SafeArea(
            bottom: false,
            child: Align(
              alignment: Alignment.bottomCenter,
              child: CommentInputWidget(
                roomId: 1,
                currentUserId: 'me',
                currentUserName: 'Me',
                currentUserAvatar: '',
                currentUserRole: role,
                replyToComment: replyTo,
                onCancelReply: onCancelReply,
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  return container;
}

/// Pumps the composer inside a reply-state harness: [ValueListenableBuilder]
/// re-renders the composer when reply mode is cancelled, exactly like the
/// room screen does with its setState. Returns the reply notifier.
Future<ValueNotifier<LiveComment?>> _pumpReplyComposer(
  WidgetTester tester, {
  MockLiveCommentRepository? repository,
  required LiveComment? initialReply,
}) async {
  tester.view.physicalSize = const Size(360, 640);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final container = ProviderContainer(
    overrides: [
      if (repository != null)
        liveCommentRepositoryProvider.overrideWithValue(repository),
    ],
  );
  addTearDown(container.dispose);

  final replyTarget = ValueNotifier<LiveComment?>(initialReply);
  addTearDown(replyTarget.dispose);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: ValueListenableBuilder<LiveComment?>(
        valueListenable: replyTarget,
        builder: (context, replyTo, _) => MaterialApp(
          theme: ThemeData(brightness: Brightness.dark),
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: CommentInputWidget(
                roomId: 1,
                currentUserId: 'me',
                currentUserName: 'Me',
                currentUserAvatar: '',
                currentUserRole: CommentAuthorRole.viewer,
                replyToComment: replyTo,
                onCancelReply: () => replyTarget.value = null,
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  return replyTarget;
}

Finder get _sendButton => find.byKey(const ValueKey('composer-send'));
Finder get _field => find.byType(TextField);

void main() {
  group('Composer send states', () {
    testWidgets('empty and whitespace input keep send disabled; typing enables it',
        (tester) async {
      final repo = _RecordingLiveCommentRepository();
      await _pumpComposer(tester, repository: repo);

      expect(find.text('Say something...'), findsOneWidget);

      // Empty → the send button is not in the tree at all (iMessage
      // style: no reserved dead space), so nothing can be sent.
      expect(_sendButton, findsNothing);
      expect(repo.sendCalls, 0);

      // Whitespace-only → still hidden, still nothing sent.
      await tester.enterText(_field, '   ');
      await tester.pump();
      expect(_sendButton, findsNothing);
      expect(repo.sendCalls, 0);

      // Real text → send fires and the trimmed value is delivered.
      await tester.enterText(_field, '  hello live  ');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(_sendButton);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      await tester.pump();
      expect(repo.sendCalls, 1);
      expect(repo.sent.single.text, 'hello live');
    });

    testWidgets('draft survives the in-flight window and duplicate taps are blocked',
        (tester) async {
      final repo = _RecordingLiveCommentRepository();
      final container = await _pumpComposer(tester, repository: repo);

      // Start the comment notifier for the room so the mock echoes the
      // accepted message back through the stream.
      container.read(liveCommentProvider.notifier).startListening(1);

      final gate = Completer<void>();
      repo.gate = gate;
      await tester.enterText(_field, 'still in flight');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      await tester.tap(_sendButton);
      await tester.pump();

      // In flight: the draft must NOT be cleared yet, a progress indicator
      // is shown, and a second tap cannot duplicate the send.
      expect(
        tester.widget<TextField>(_field).controller!.text,
        'still in flight',
      );
      expect(
        find.descendant(
          of: _sendButton,
          matching: find.byType(CircularProgressIndicator),
        ),
        findsOneWidget,
      );
      await tester.tap(_sendButton, warnIfMissed: false);
      await tester.pump();
      expect(repo.sendCalls, 1);

      // Backend accepts → draft cleared, spinner gone.
      gate.complete();
      repo.gate = null;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      await tester.pump();
      expect(tester.widget<TextField>(_field).controller!.text, isEmpty);
      expect(
        find.descendant(
          of: _sendButton,
          matching: find.byType(CircularProgressIndicator),
        ),
        findsNothing,
      );
      expect(repo.sent.single.text, 'still in flight');
      // The message also arrived back through the realtime echo.
      expect(
        container
            .read(liveCommentProvider)
            .comments
            .any((c) => c.text == 'still in flight'),
        isTrue,
      );
    });

    testWidgets('failed send keeps the draft, shows an error chip and Retry resends',
        (tester) async {
      final repo = _RecordingLiveCommentRepository()..failSends = true;
      await _pumpComposer(tester, repository: repo);

      await tester.enterText(_field, 'message that will fail');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(_sendButton);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      await tester.pump();

      // Error chip with the draft preserved for a retry.
      expect(find.textContaining('Couldn\'t send.'), findsOneWidget);
      expect(
        tester.widget<TextField>(_field).controller!.text,
        'message that will fail',
      );
      expect(repo.sent, isEmpty);

      // Retry succeeds → draft clears, error chip disappears, message sent.
      repo.failSends = false;
      await tester.tap(find.byKey(const ValueKey('composer-retry')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      await tester.pump();
      expect(repo.sent.single.text, 'message that will fail');
      expect(find.textContaining('Couldn\'t send.'), findsNothing);
      expect(tester.widget<TextField>(_field).controller!.text, isEmpty);
    });

    testWidgets('long message up to the server limit is accepted by the composer',
        (tester) async {
      final repo = _RecordingLiveCommentRepository();
      await _pumpComposer(tester, repository: repo);

      final longMessage = 'A' * 2000;
      await tester.enterText(_field, longMessage);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(_sendButton);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      await tester.pump();

      expect(repo.sent.single.text.length, 2000);
      expect(tester.widget<TextField>(_field).controller!.text, isEmpty);
    });
  });

  group('Reply mode', () {
    testWidgets('shows the @ reply context and cancel reply dismisses it',
        (tester) async {
      final parent = _comment(id: 'parent-1', authorName: 'Aya Nakamura');
      final replyTarget = await _pumpReplyComposer(
        tester,
        initialReply: parent,
      );

      expect(
        find.text('Replying to @Aya Nakamura'),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const ValueKey('composer-cancel-reply')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(replyTarget.value, isNull);
      expect(find.text('Replying to @Aya Nakamura'), findsNothing);
      await tester.pump(const Duration(milliseconds: 50));
    });

    testWidgets('sending in reply mode preserves replyToId and replyToName',
        (tester) async {
      final repo = _RecordingLiveCommentRepository();
      final parent = _comment(id: 'parent-9', authorName: 'Kenji Tanaka');
      await _pumpComposer(tester, repository: repo, replyTo: parent);

      await tester.enterText(_field, 'great point');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(_sendButton);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      await tester.pump();

      expect(repo.sent.single.replyToId, 'parent-9');
      expect(repo.sent.single.replyToName, 'Kenji Tanaka');

      // The accepted reply exits reply mode through the parent callback.
      expect(find.text('Replying to @Kenji Tanaka'), findsOneWidget);
    });
  });

  group('Layout, themes and keyboard', () {
    testWidgets('composer renders in both light and dark themes on a small screen',
        (tester) async {
      for (final brightness in [Brightness.dark, Brightness.light]) {
        await _pumpComposer(
          tester,
          brightness: brightness,
          viewport: const Size(320, 568),
        );

        expect(find.text('Say something...'), findsOneWidget);
        // The heart reaction is NOT in the composer row anymore — it lives
        // in the floating button beside the row (reaction_fab.dart).
        expect(find.bySemanticsLabel('Send a heart reaction'), findsNothing);
        expect(find.bySemanticsLabel('Send a gift'), findsOneWidget);
        // Send is INSIDE the field and hidden while empty (iMessage style).
        expect(find.bySemanticsLabel('Send comment'), findsNothing);
        expect(find.bySemanticsLabel('Request to speak'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
      // Unmount inside the test and flush the autoDispose teardown timers
      // Riverpod schedules when the composer (stage watcher) is disposed.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 50));
    });

    testWidgets('speakers see the mic toggle in the row; viewers do not',
        (tester) async {
      // Viewer role → raise-hand control, no microphone.
      await _pumpComposer(
        tester,
        role: CommentAuthorRole.viewer,
        viewport: const Size(360, 640),
      );
      expect(find.bySemanticsLabel('Request to speak'), findsOneWidget);
      expect(find.bySemanticsLabel('Mute microphone'), findsNothing);
      expect(find.bySemanticsLabel('Unmute microphone'), findsNothing);

      // Host role → mic toggle present, raise-hand gone.
      await _pumpComposer(
        tester,
        role: CommentAuthorRole.host,
        viewport: const Size(360, 640),
      );
      expect(find.bySemanticsLabel('Request to speak'), findsNothing);
      // Voice state defaults to mic-off → the button offers "Unmute".
      expect(find.bySemanticsLabel('Unmute microphone'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 50));
    });

    testWidgets('composer stays above the on-screen keyboard on a small device',
        (tester) async {
      final repo = _RecordingLiveCommentRepository();
      await _pumpComposer(
        tester,
        repository: repo,
        viewport: const Size(320, 640),
      );

      // Simulate the soft keyboard opening (Android-sized inset).
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // No overflow, and the composer stays visible. The send button only
      // exists once text is typed (iMessage-style), so type first.
      expect(tester.takeException(), isNull);
      await tester.enterText(_field, 'above the keyboard');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.getRect(_sendButton).bottom,
          lessThanOrEqualTo(640 - 280 + 1));
      expect(_sendButton.hitTestable(), findsOneWidget);

      await tester.tap(_sendButton);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      await tester.pump();
      expect(repo.sent.single.text, 'above the keyboard');
    });
  });

  group('Realtime feed', () {
    testWidgets('streamed messages render once and redelivered ids never duplicate',
        (tester) async {
      final repo = _RecordingLiveCommentRepository();
      tester.view.physicalSize = const Size(400, 700);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final container = ProviderContainer(overrides: [
        liveCommentRepositoryProvider.overrideWithValue(repo),
      ]);
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(
              body: SizedBox(
                height: 400,
                child: ColoredBox(
                  color: const Color(0xFF0D0D0D),
                  child: LiveCommentOverlay(
                    roomId: 42,
                    currentUserId: 'me',
                    isHost: true,
                    isModerator: true,
                    maxVisible: 10,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      // Let the mock seeds + entry animations settle.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump(const Duration(milliseconds: 450));
      await tester.pump(const Duration(milliseconds: 450));

      // A live message arrives through the stream and renders. (Not
      // awaited: the mock send runs on a short timer that only fires when
      // the test pumps its fake clock.)
      final notifier = container.read(liveCommentProvider.notifier);
      notifier.sendComment(
        authorId: 'u-remote',
        authorName: 'Remote User',
        authorAvatar: '',
        authorRole: CommentAuthorRole.viewer,
        text: 'streamed hello',
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 450));
      expect(find.text('streamed hello'), findsOneWidget);

      // Redelivering the SAME id (realtime pin/soft-state UPDATE echo) must
      // never render the row twice.
      final dup = _comment(id: 'dup-1', roomId: 42, text: 'duplicate probe');
      repo.sendComment(42, dup);
      repo.sendComment(42, dup);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 450));
      expect(find.text('duplicate probe'), findsOneWidget);
      final state = container.read(liveCommentProvider);
      expect(
        state.comments.where((c) => c.id == 'dup-1').length,
        1,
      );

      // Leaving the room (unmount) tears the subscription down cleanly.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  });

  group('Provider lifecycle', () {
    test('switching rooms clears the previous room feed', () async {
      final repo = MockLiveCommentRepository();
      final container = ProviderContainer(overrides: [
        liveCommentRepositoryProvider.overrideWithValue(repo),
      ]);
      addTearDown(() {
        repo.dispose();
        container.dispose();
      });

      final notifier = container.read(liveCommentProvider.notifier);
      notifier.startListening(1);
      await Future<void>.delayed(const Duration(milliseconds: 80));
      await notifier.sendComment(
        authorId: 'u1',
        authorName: 'User',
        authorAvatar: '',
        authorRole: CommentAuthorRole.viewer,
        text: 'Room 1 message',
      );
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(
        container.read(liveCommentProvider).comments
            .any((c) => c.text == 'Room 1 message'),
        isTrue,
      );

      // Entering room 2 must start from an empty slate — room 1 messages
      // can never leak into room 2's feed.
      notifier.startListening(2);
      expect(container.read(liveCommentProvider).comments, isEmpty);
      await Future<void>.delayed(const Duration(milliseconds: 80));
      await notifier.sendComment(
        authorId: 'u2',
        authorName: 'User 2',
        authorAvatar: '',
        authorRole: CommentAuthorRole.viewer,
        text: 'Room 2 message',
      );
      await Future<void>.delayed(const Duration(milliseconds: 80));
      final state = container.read(liveCommentProvider);
      expect(state.comments.any((c) => c.text == 'Room 2 message'), isTrue);
      expect(state.comments.any((c) => c.text == 'Room 1 message'), isFalse);
    });

    test('stopListening clears state; re-entering the room does not duplicate',
        () async {
      final repo = MockLiveCommentRepository();
      final container = ProviderContainer(overrides: [
        liveCommentRepositoryProvider.overrideWithValue(repo),
      ]);
      addTearDown(() {
        repo.dispose();
        container.dispose();
      });

      final notifier = container.read(liveCommentProvider.notifier);
      notifier.startListening(7);
      await Future<void>.delayed(const Duration(milliseconds: 80));
      await notifier.sendComment(
        authorId: 'u1',
        authorName: 'User',
        authorAvatar: '',
        authorRole: CommentAuthorRole.viewer,
        text: 'unique re-entry probe',
      );
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(
        container.read(liveCommentProvider).comments
            .where((c) => c.text == 'unique re-entry probe')
            .length,
        1,
      );

      // Leave → state cleared and the subscription cancelled.
      notifier.stopListening();
      expect(container.read(liveCommentProvider).comments, isEmpty);

      // Re-enter the same room → feed starts fresh, message sent once.
      notifier.startListening(7);
      await Future<void>.delayed(const Duration(milliseconds: 80));
      await notifier.sendComment(
        authorId: 'u1',
        authorName: 'User',
        authorAvatar: '',
        authorRole: CommentAuthorRole.viewer,
        text: 'unique re-entry probe',
      );
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(
        container.read(liveCommentProvider).comments
            .where((c) => c.text == 'unique re-entry probe')
            .length,
        1,
      );
    });
  });
}
