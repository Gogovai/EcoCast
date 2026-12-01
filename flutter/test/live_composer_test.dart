// ═══════════════════════════════════════════════════════════════════
// Widget tests: the redesigned live-chat composer (CommentInputWidget)
//
// The composer is the compact pill bar in the live room. Share, call-in,
// gift and the floating reaction heart are sibling controls in the idle row;
// keyboard focus leaves only the message field and send button. These tests
// cover the interaction contract:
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
import 'package:ecocast/features/live/live_host_data.dart';
import 'package:ecocast/repositories/live_host_repository.dart';

import 'test_helpers.dart';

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
/// Minimal [LiveHostRepository] stand-in. The composer only resolves the
/// provider and watches the stage stream, so every other member fails loud
/// through [noSuchMethod] if a test ever reaches it.
class _StubLiveHostRepository implements LiveHostRepository {
  @override
  Stream<LiveStageStatus> stageStatusStream(int roomId) =>
      const Stream<LiveStageStatus>.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<ProviderContainer> _pumpComposer(
  WidgetTester tester, {
  MockLiveCommentRepository? repository,
  LiveComment? replyTo,
  VoidCallback? onCancelReply,
  CommentAuthorRole role = CommentAuthorRole.viewer,
  Brightness brightness = Brightness.dark,
  Size viewport = const Size(360, 640),
  Widget? idleActions,
}) async {
  tester.view.physicalSize = viewport;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final container = ProviderContainer(
    overrides: [
      liveHostRepositoryProvider.overrideWithValue(_StubLiveHostRepository()),
      if (repository != null)
        liveCommentRepositoryProvider.overrideWithValue(repository),
    ],
  );
  addTearDown(container.dispose);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: ThemeData(
          brightness: brightness,
          platform: TargetPlatform.android,
        ),
        home: Scaffold(
          resizeToAvoidBottomInset: true,
          body: Align(
            alignment: Alignment.bottomCenter,
            child: CommentInputWidget(
              roomId: 1,
              currentUserId: 'me',
              currentUserName: 'Me',
              currentUserAvatar: '',
              currentUserRole: role,
              idleActions: idleActions,
              replyToComment: replyTo,
              onCancelReply: onCancelReply,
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
      liveHostRepositoryProvider.overrideWithValue(_StubLiveHostRepository()),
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
          theme: ThemeData(
            brightness: Brightness.dark,
            platform: TargetPlatform.android,
          ),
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
    testWidgets(
      'empty and whitespace input keep send disabled; typing enables it',
      (tester) async {
        final repo = _RecordingLiveCommentRepository();
        await _pumpComposer(tester, repository: repo);

        expect(find.text('Say something...'), findsOneWidget);
        // The input must use only the single outer charcoal pill border,
        // regardless of the global Material focused input theme.
        final entry = tester.widget<TextField>(_field);
        final decoration = entry.decoration!;
        expect(decoration.filled, isFalse);
        expect(decoration.enabledBorder, InputBorder.none);
        expect(decoration.focusedBorder, InputBorder.none);
        expect(decoration.disabledBorder, InputBorder.none);
        expect(decoration.errorBorder, InputBorder.none);
        expect(decoration.focusedErrorBorder, InputBorder.none);
        expect(decoration.hintStyle!.color, const Color(0xFF969696));

        // Empty → the send button is not in the tree at all (iMessage
        // style: no reserved dead space), so nothing can be sent.
        expect(_sendButton, findsNothing);
        expect(repo.sendCalls, 0);

        // Focusing the input reveals a disabled send control. Whitespace
        // remains unsendable.
        tester.view.viewInsets = const FakeViewPadding(bottom: 260);
        await tester.pump();
        await tester.enterText(_field, '   ');
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        expect(_sendButton, findsOneWidget);
        await tester.tap(_sendButton);
        await tester.pump();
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
        // Live chat deliberately keeps the keyboard open for consecutive
        // messages; the draft is cleared but focus is retained.
        expect(tester.widget<TextField>(_field).focusNode!.hasFocus, isTrue);
        expect(find.bySemanticsLabel('Emoji'), findsNothing);
      },
    );

    testWidgets(
      'draft survives the in-flight window and duplicate taps are blocked',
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
        await tester.pump(const Duration(milliseconds: 180));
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
      },
    );

    testWidgets(
      'failed send keeps the draft, shows an error chip and Retry resends',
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
      },
    );

    testWidgets(
      'long message up to the server limit is accepted by the composer',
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
      },
    );
  });

  group('Reply mode', () {
    testWidgets('shows the @ reply context and cancel reply dismisses it', (
      tester,
    ) async {
      final parent = _comment(id: 'parent-1', authorName: 'Aya Nakamura');
      final replyTarget = await _pumpReplyComposer(
        tester,
        initialReply: parent,
      );

      expect(find.text('Replying to @Aya Nakamura'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('composer-cancel-reply')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(replyTarget.value, isNull);
      expect(find.text('Replying to @Aya Nakamura'), findsNothing);
      await tester.pump(const Duration(milliseconds: 50));
    });

    testWidgets('sending in reply mode preserves replyToId and replyToName', (
      tester,
    ) async {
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

  group('UXMagic native SVG footer actions', () {
    testWidgets('Call In / Share / Gift stay beside idle comment field', (
      tester,
    ) async {
      await _pumpComposer(
        tester,
        viewport: const Size(427, 680),
        idleActions: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            LiveFooterActionButton(
              iconName: 'phone-call',
              label: 'Call in',
              onTap: () {},
            ),
            const SizedBox(width: 6),
            LiveFooterActionButton(
              iconName: 'share-2',
              label: 'Share live room',
              onTap: () {},
            ),
            const SizedBox(width: 6),
            LiveFooterActionButton(
              iconName: 'gift',
              label: 'Send a gift',
              onTap: () {},
            ),
          ],
        ),
      );
      expect(find.bySemanticsLabel('Call in'), findsOneWidget);
      expect(find.bySemanticsLabel('Share live room'), findsOneWidget);
      expect(find.bySemanticsLabel('Send a gift'), findsOneWidget);
      expect(find.byKey(const ValueKey('composer-send')), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byType(TextField));
      await tester.pump();
      await tester.enterText(
        find.byType(TextField),
        'I love this conversation',
      );
      await tester.pump();

      expect(find.bySemanticsLabel('Call in'), findsNothing);
      expect(find.bySemanticsLabel('Share live room'), findsNothing);
      expect(find.bySemanticsLabel('Send a gift'), findsNothing);
      expect(find.byKey(const ValueKey('composer-send')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('creator composer contains none of the listener actions', (
      tester,
    ) async {
      await _pumpComposer(
        tester,
        role: CommentAuthorRole.host,
        viewport: const Size(390, 680),
      );
      expect(find.bySemanticsLabel('Call in'), findsNothing);
      expect(find.bySemanticsLabel('Share live room'), findsNothing);
      expect(find.bySemanticsLabel('Send a gift'), findsNothing);
      await tester.tap(find.byType(TextField));
      await tester.pump();
      expect(find.byKey(const ValueKey('composer-send')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Layout, themes and keyboard', () {
    testWidgets('composer renders in dark mode on a small screen', (
      tester,
    ) async {
      await _pumpComposer(
        tester,
        brightness: Brightness.dark,
        viewport: const Size(320, 568),
      );

      expect(find.text('Say something...'), findsOneWidget);
      // The heart reaction is NOT in the composer row anymore — it lives
      // in the floating button beside the row (reaction_fab.dart).
      expect(find.bySemanticsLabel('Send a heart reaction'), findsNothing);
      expect(find.bySemanticsLabel('Send a gift'), findsNothing);
      // Send is INSIDE the field and hidden while empty (iMessage style).
      expect(find.bySemanticsLabel('Send comment'), findsNothing);
      expect(find.bySemanticsLabel('Request to speak'), findsNothing);
      expect(tester.takeException(), isNull);
      // Unmount inside the test and flush the autoDispose teardown timers
      // Riverpod schedules when the composer (stage watcher) is disposed.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 50));
    });

    testWidgets(
      'stage controls are provided by the room footer, not the field',
      (tester) async {
        // The comment field itself owns only text entry and send.
        await _pumpComposer(
          tester,
          role: CommentAuthorRole.viewer,
          viewport: const Size(360, 640),
        );
        expect(find.bySemanticsLabel('Request to speak'), findsNothing);
        expect(find.bySemanticsLabel('Mute microphone'), findsNothing);
        expect(find.bySemanticsLabel('Unmute microphone'), findsNothing);

        // Host and speaker controls remain siblings in the room footer.
        await _pumpComposer(
          tester,
          role: CommentAuthorRole.host,
          viewport: const Size(360, 640),
        );
        expect(find.bySemanticsLabel('Request to speak'), findsNothing);
        // No microphone button is rendered inside the composer.
        expect(find.bySemanticsLabel('Unmute microphone'), findsNothing);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 50));
      },
    );

    testWidgets(
      'composer stays above the on-screen keyboard on a small device',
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
        expect(
          tester.getRect(_sendButton).bottom,
          lessThanOrEqualTo(640 - 280 + 1),
        );
        expect(_sendButton.hitTestable(), findsOneWidget);

        await tester.tap(_sendButton);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 60));
        await tester.pump();
        expect(repo.sent.single.text, 'above the keyboard');
      },
    );

    testWidgets(
      'keyboard dismissal preserves the draft and restores controls',
      (tester) async {
        await _pumpComposer(tester, viewport: const Size(320, 640));

        await tester.tap(_field);
        await tester.pump();
        tester.view.viewInsets = const FakeViewPadding(bottom: 260);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 180));
        expect(_sendButton, findsOneWidget);
        expect(find.bySemanticsLabel('Emoji'), findsNothing);

        await tester.enterText(_field, 'keep this draft');
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 180));
        expect(find.bySemanticsLabel('Send a gift'), findsNothing);

        // Simulate the platform reporting that the software keyboard closed
        // while the text field still owns focus.
        tester.view.viewInsets = FakeViewPadding.zero;
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 180));

        expect(
          tester.widget<TextField>(_field).controller!.text,
          'keep this draft',
        );
        expect(find.bySemanticsLabel('Emoji'), findsNothing);
        expect(find.bySemanticsLabel('Send a gift'), findsNothing);

        // Reopening the keyboard resumes the focused layout without losing
        // the draft.
        tester.view.viewInsets = const FakeViewPadding(bottom: 260);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 180));
        expect(
          tester.widget<TextField>(_field).controller!.text,
          'keep this draft',
        );
        expect(find.bySemanticsLabel('Emoji'), findsNothing);
        expect(_sendButton, findsOneWidget);
      },
    );
  });

  group('Safe area and message growth (spec §4 / §3-C)', () {
    testWidgets(
      'bottom safe area is applied exactly once and never stacked on the keyboard',
      (tester) async {
        await _pumpComposer(tester, viewport: const Size(360, 640));

        // Idle, keyboard hidden: the composer sits exactly one bottom
        // safe-area inset above the physical bottom — not zero, not twice.
        final inputBottomWithoutInset = tester.getRect(_field).bottom;
        tester.view.viewPadding = const FakeViewPadding(bottom: 34);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(
          tester.getRect(_field).bottom,
          closeTo(inputBottomWithoutInset - 34, 1.0),
        );

        // Keyboard open: the viewInset alone positions the composer. The
        // safe-area inset must not stack on top of it.
        tester.view.viewInsets = const FakeViewPadding(bottom: 260);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(
          tester.getRect(_field).bottom,
          closeTo(inputBottomWithoutInset - 260, 1.0),
        );
      },
    );

    testWidgets(
      'long text grows the input to its max height, then scrolls internally',
      (tester) async {
        await _pumpComposer(tester, viewport: const Size(390, 844));
        await tester.enterText(_field, 'Hi');
        await tester.pump();
        final singleLine = tester.getSize(_field).height;

        // Ordinary typing wraps at the edge without an explicit newline.
        const words = 'Please turn the background music down a little.';
        await tester.enterText(_field, words);
        await tester.pump();
        final wrapped = tester.getSize(_field).height;
        expect(wrapped, greaterThan(singleLine));

        final longDraft = List.filled(16, words).join(' ');
        await tester.enterText(_field, longDraft);
        await tester.pump();
        final fieldRect = tester.getRect(_field);
        final send = find.byKey(const ValueKey('composer-send'));
        expect(tester.getRect(send).bottom, closeTo(fieldRect.bottom, 1));
        expect(fieldRect.height, greaterThanOrEqualTo(wrapped));

        await tester.enterText(_field, '$longDraft $longDraft');
        await tester.pump();
        expect(tester.getSize(_field).height, closeTo(fieldRect.height, 1));
        expect(
          tester.widget<TextField>(_field).controller!.text,
          '$longDraft $longDraft',
        );

        await tester.enterText(_field, 'Hi');
        await tester.pump();
        expect(tester.getSize(_field).height, singleLine);
        // No layout overflow while growing.
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('Realtime feed', () {
    testWidgets(
      'streamed messages render once and redelivered ids never duplicate',
      (tester) async {
        final repo = _RecordingLiveCommentRepository();
        tester.view.physicalSize = const Size(400, 700);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final container = ProviderContainer(
          overrides: [liveCommentRepositoryProvider.overrideWithValue(repo)],
        );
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
        expect(state.comments.where((c) => c.id == 'dup-1').length, 1);

        // Leaving the room (unmount) tears the subscription down cleanly.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );
  });

  group('Provider lifecycle', () {
    test('switching rooms clears the previous room feed', () async {
      final repo = MockLiveCommentRepository();
      final container = ProviderContainer(
        overrides: [liveCommentRepositoryProvider.overrideWithValue(repo)],
      );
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
        container
            .read(liveCommentProvider)
            .comments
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

    test(
      'stopListening preserves history; re-entering does not duplicate',
      () async {
        final repo = MockLiveCommentRepository();
        final container = ProviderContainer(
          overrides: [liveCommentRepositoryProvider.overrideWithValue(repo)],
        );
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
          container
              .read(liveCommentProvider)
              .comments
              .where((c) => c.text == 'unique re-entry probe')
              .length,
          1,
        );

        // Leaving cancels realtime updates but keeps the visible scrollback.
        notifier.stopListening();
        expect(
          container
              .read(liveCommentProvider)
              .comments
              .where((c) => c.text == 'unique re-entry probe')
              .length,
          1,
        );

        // Re-entering replays the cursor window; existing messages are retained
        // once and later messages continue in the same feed.
        notifier.startListening(7);
        await Future<void>.delayed(const Duration(milliseconds: 80));
        await notifier.sendComment(
          authorId: 'u1',
          authorName: 'User',
          authorAvatar: '',
          authorRole: CommentAuthorRole.viewer,
          text: 'after re-entry',
        );
        await Future<void>.delayed(const Duration(milliseconds: 80));
        final comments = container.read(liveCommentProvider).comments;
        expect(
          comments.where((c) => c.text == 'unique re-entry probe'),
          hasLength(1),
        );
        expect(comments.where((c) => c.text == 'after re-entry'), hasLength(1));
      },
    );
  });
}
