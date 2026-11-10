import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:ecocast/features/live/comments/comment_input_widget.dart';
import 'package:ecocast/features/live/comments/comment_models.dart';
import 'package:ecocast/features/live/comments/comment_repository.dart';
import 'package:ecocast/features/live/comments/room_membership_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _CommentRepository implements LiveCommentRepository {
  final sent = <String>[];
  Completer<void>? pending;
  bool reject = false;

  @override
  Stream<LiveComment> resumeCommentStream(int roomId, {DateTime? after}) =>
      const Stream<LiveComment>.empty();

  @override
  Future<ChatMode> getChatMode(int roomId) async => ChatMode.normal;

  @override
  Future<List<MutedUser>> getMutedUsers(int roomId) async => [];

  @override
  Future<List<BlockedUser>> getBlockedUsers() async => [];

  @override
  Future<void> sendComment(int roomId, LiveComment comment) async {
    sent.add(comment.text);
    if (pending != null) await pending!.future;
    if (reject) throw const LiveSendException('chat_muted');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _pumpComposer(
  WidgetTester tester,
  _CommentRepository repo, {
  Size size = const Size(390, 844),
  double textScale = 1,
  LiveComment? reply,
  VoidCallback? onCancelReply,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        liveCommentRepositoryProvider.overrideWithValue(repo),
        roomFanClubMembershipProvider(7).overrideWith((ref) async => false),
      ],
      child: MaterialApp(
        theme: ThemeData.dark(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(
          backgroundColor: const Color(0xFF151515),
          resizeToAvoidBottomInset: true,
          body: Column(
            children: [
              Expanded(child: SizedBox()),
              RepaintBoundary(
                key: const ValueKey('composer-capture'),
                child: ColoredBox(
                  color: const Color(0xFF151515),
                  child: CommentInputWidget(
                    roomId: 7,
                    currentUserId: 'test-user',
                    currentUserName: 'Test User',
                    currentUserAvatar: '',
                    currentUserRole: CommentAuthorRole.viewer,
                    replyToComment: reply,
                    onCancelReply: onCancelReply,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

Future<void> _capture(WidgetTester tester, String filename) async {
  final directory = Platform.environment['ECOCAST_COMMENT_CAPTURE_DIR'];
  if (directory == null) return;
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(const ValueKey('composer-capture')),
  );
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    await Directory(directory).create(recursive: true);
    await File('$directory/$filename')
        .writeAsBytes(bytes!.buffer.asUint8List());
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final fonts = FontLoader('Satoshi')
      ..addFont(rootBundle.load('assets/fonts/Satoshi-Regular.ttf'))
      ..addFont(rootBundle.load('assets/fonts/Satoshi-Medium.ttf'))
      ..addFont(rootBundle.load('assets/fonts/Satoshi-Bold.ttf'));
    await fonts.load();
  });
  testWidgets('keyboard opens with send action, preserves draft on dismissal', (
    tester,
  ) async {
    final repo = _CommentRepository();
    await _pumpComposer(tester, repo);
    expect(find.text('Say something...'), findsOneWidget);
    expect(find.byKey(const ValueKey('composer-send')), findsNothing);

    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'I love this conversation');
    tester.view.viewInsets = const FakeViewPadding(bottom: 320);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('composer-send')), findsOneWidget);
    expect(find.text('I love this conversation'), findsOneWidget);
    expect(
      tester.getSize(find.byKey(const ValueKey('composer-send'))).width,
      greaterThanOrEqualTo(44),
    );
    expect(tester.takeException(), isNull);
    await _capture(tester, 'live-composer-keyboard-390.png');

    tester.view.viewInsets = const FakeViewPadding();
    await tester.pumpAndSettle();
    expect(find.text('I love this conversation'), findsOneWidget);
    tester.view.resetViewInsets();
  });

  testWidgets('blank input cannot send and Return submits exactly once', (
    tester,
  ) async {
    final repo = _CommentRepository();
    await _pumpComposer(tester, repo);
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '   ');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pump();
    expect(repo.sent, isEmpty);

    await tester.enterText(find.byType(TextField), 'A real comment');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pump();
    expect(repo.sent, ['A real comment']);
    expect(find.text('A real comment'), findsNothing);
  });

  testWidgets('failed sends keep draft; pending sends cannot duplicate', (
    tester,
  ) async {
    final repo = _CommentRepository()..reject = true;
    await _pumpComposer(tester, repo);
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Keep my message');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('composer-send')));
    await tester.pumpAndSettle();
    expect(find.text('Keep my message'), findsOneWidget);
    expect(find.byKey(const ValueKey('composer-retry')), findsOneWidget);

    repo.reject = false;
    repo.pending = Completer<void>();
    await tester.tap(find.byKey(const ValueKey('composer-retry')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('composer-send')));
    await tester.pump();
    expect(repo.sent.length, 2); // first rejected, second in flight
    repo.pending!.complete();
    await tester.pumpAndSettle();
    expect(find.text('Keep my message'), findsNothing);
  });

  testWidgets('editing during a pending send does not erase new draft', (
    tester,
  ) async {
    final repo = _CommentRepository()..pending = Completer<void>();
    await _pumpComposer(tester, repo);
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'First comment');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('composer-send')));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'Next comment');
    repo.pending!.complete();
    await tester.pumpAndSettle();
    expect(find.text('Next comment'), findsOneWidget);
    expect(repo.sent, ['First comment']);
  });

  testWidgets(
    'reply and actionable error fit a narrow window with large text',
    (tester) async {
      final repo = _CommentRepository()..reject = true;
      var cancelled = false;
      await _pumpComposer(
        tester,
        repo,
        size: const Size(320, 640),
        textScale: 1.8,
        reply: LiveComment(
          id: 'parent',
          roomId: 7,
          authorId: 'other',
          authorName: 'A listener with a long display name',
          authorAvatar: '',
          authorRole: CommentAuthorRole.viewer,
          text: 'The conversation is open to everyone.',
          timestamp: DateTime(2026),
        ),
        onCancelReply: () => cancelled = true,
      );
      await tester.enterText(
        find.byType(TextField),
        'Keep the conversation going',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('composer-send')));
      await tester.pumpAndSettle();
      expect(find.text('Chat is muted by the host.'), findsOneWidget);
      expect(find.text('Keep the conversation going'), findsOneWidget);
      final cancel = find.byKey(const ValueKey('composer-cancel-reply'));
      final retry = find.byKey(const ValueKey('composer-retry'));
      for (final control in [cancel, retry]) {
        final bounds = tester.getSize(control);
        expect(bounds.width, greaterThanOrEqualTo(44));
        expect(bounds.height, greaterThanOrEqualTo(44));
      }
      expect(tester.takeException(), isNull);
      await _capture(tester, 'live-composer-reply-error-large-text-320.png');
      await tester.tap(cancel);
      expect(cancelled, isTrue);
    },
  );
}
