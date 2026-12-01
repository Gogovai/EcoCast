import 'dart:async';

import 'package:ecocast/features/live/comments/comment_input_widget.dart';
import 'package:ecocast/features/live/comments/comment_models.dart';
import 'package:ecocast/features/live/comments/comment_repository.dart';
import 'package:ecocast/features/live/comments/room_membership_provider.dart';
import 'package:flutter/material.dart';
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

Future<void> _pumpComposer(WidgetTester tester, _CommentRepository repo) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        liveCommentRepositoryProvider.overrideWithValue(repo),
        roomFanClubMembershipProvider(7).overrideWith((ref) async => false),
      ],
      child: const MaterialApp(
        home: Scaffold(
          resizeToAvoidBottomInset: true,
          body: Column(
            children: [
              Expanded(child: SizedBox()),
              CommentInputWidget(
                roomId: 7,
                currentUserId: 'test-user',
                currentUserName: 'Test User',
                currentUserAvatar: '',
                currentUserRole: CommentAuthorRole.viewer,
              ),
            ],
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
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
    expect(tester.takeException(), isNull);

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

  testWidgets('retry sends the failed comment while preserving a newer draft', (
    tester,
  ) async {
    final repo = _CommentRepository()
      ..pending = Completer<void>()
      ..reject = true;
    await _pumpComposer(tester, repo);
    final field = find.byType(TextField);
    await tester.enterText(field, 'First comment');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('composer-send')));
    await tester.pump();
    await tester.enterText(field, 'Next comment');
    repo.pending!.complete();
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(field).controller!.text, 'Next comment');
    repo.reject = false;
    await tester.tap(find.byKey(const ValueKey('composer-retry')));
    await tester.pumpAndSettle();
    expect(repo.sent, ['First comment', 'First comment']);
    expect(tester.widget<TextField>(field).controller!.text, 'Next comment');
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
}
