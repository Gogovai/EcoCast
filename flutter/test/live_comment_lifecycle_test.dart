import 'dart:async';

import 'package:ecocast/features/live/comments/comment_models.dart';
import 'package:ecocast/features/live/comments/comment_provider.dart';
import 'package:ecocast/features/live/comments/comment_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Repository implements LiveCommentRepository {
  final streams = <int, StreamController<LiveComment>>{};
  final sent = <LiveComment>[];
  Completer<void>? pendingSend;
  Completer<void>? pendingPin;
  bool rejectDelete = false;

  StreamController<LiveComment> stream(int room) => streams.putIfAbsent(
    room,
    () => StreamController<LiveComment>.broadcast(sync: true),
  );

  @override
  Stream<LiveComment> commentStream(int roomId) => stream(roomId).stream;

  @override
  Stream<LiveComment> resumeCommentStream(int roomId, {DateTime? after}) =>
      commentStream(roomId);

  @override
  Future<void> sendComment(int roomId, LiveComment comment) async {
    sent.add(comment);
    await pendingSend?.future;
  }

  @override
  Future<ChatMode> getChatMode(int roomId) async => ChatMode.normal;
  @override
  Future<List<MutedUser>> getMutedUsers(int roomId) async => [];
  @override
  Future<List<BlockedUser>> getBlockedUsers() async => [];
  @override
  Future<void> setPinned(int roomId, String id, bool pinned) async {
    await pendingPin?.future;
  }

  @override
  Future<void> deleteComment(int roomId, String id) async {
    if (rejectDelete) throw const LiveSendException('not_allowed');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  void dispose() {
    for (final controller in streams.values) {
      unawaited(controller.close());
    }
  }
}

class _ReceiptRepository extends _Repository
    implements LiveCommentReceiptRepository {
  final receipt = Completer<String?>();

  @override
  Future<String?> sendCommentWithReceipt(int roomId, LiveComment comment) {
    sent.add(comment);
    return receipt.future;
  }
}

LiveComment _comment(
  String id, {
  int room = 7,
  String text = 'A comment',
  String? reply,
  bool deleted = false,
}) => LiveComment(
  id: id,
  roomId: room,
  authorId: deleted ? '' : 'me',
  authorName: 'Listener',
  authorAvatar: '',
  authorRole: deleted ? CommentAuthorRole.system : CommentAuthorRole.viewer,
  text: deleted ? '' : text,
  timestamp: DateTime(2026),
  replyToId: reply,
  isLeave: deleted,
);

ProviderContainer _container(_Repository repo) {
  final container = ProviderContainer(
    overrides: [liveCommentRepositoryProvider.overrideWithValue(repo)],
  );
  addTearDown(() {
    container.dispose();
    repo.dispose();
  });
  return container;
}

Future<void> _send(LiveCommentNotifier notifier, {String? reply}) =>
    notifier.sendComment(
      authorId: 'me',
      authorName: 'Me',
      authorAvatar: '',
      authorRole: CommentAuthorRole.viewer,
      text: 'A comment',
      replyToId: reply,
    );

void main() {
  test(
    'a receipt confirms its server ID without consuming another device',
    () async {
      final repo = _ReceiptRepository();
      final container = _container(repo);
      final notifier = container.read(liveCommentProvider.notifier)
        ..startListening(7);
      final pending = _send(notifier);
      final localKey = container
          .read(liveCommentProvider)
          .comments
          .single
          .feedKey;

      // Identical text and author do not prove this is our pending send.
      repo.stream(7).add(_comment('other-device'));
      expect(container.read(liveCommentProvider).comments, hasLength(2));
      repo.stream(7).add(_comment('our-server-id'));
      repo.receipt.complete('our-server-id');
      await pending;

      final comments = container.read(liveCommentProvider).comments;
      expect(
        comments.map((c) => c.id),
        unorderedEquals(['other-device', 'our-server-id']),
      );
      expect(
        comments.singleWhere((c) => c.id == 'our-server-id').feedKey,
        localKey,
      );
    },
  );

  test(
    'moderation arriving before a send receipt never restores the bubble',
    () async {
      final repo = _ReceiptRepository();
      final container = _container(repo);
      final notifier = container.read(liveCommentProvider.notifier)
        ..startListening(7);
      final pending = _send(notifier);
      repo.stream(7).add(_comment('server-id', deleted: true));
      repo.receipt.complete('server-id');
      await pending;

      expect(container.read(liveCommentProvider).comments, isEmpty);
      expect(container.read(liveCommentProvider).isSending, isFalse);
    },
  );

  test(
    'legacy echo with a different reply does not consume a pending send',
    () async {
      final repo = _Repository()..pendingSend = Completer<void>();
      final container = _container(repo);
      final notifier = container.read(liveCommentProvider.notifier)
        ..startListening(7);
      final pending = _send(notifier, reply: 'parent-one');
      repo.stream(7).add(_comment('other-reply', reply: 'parent-two'));
      expect(container.read(liveCommentProvider).comments, hasLength(2));
      repo.stream(7).add(_comment('our-reply', reply: 'parent-one'));
      repo.pendingSend!.complete();
      await pending;

      final comments = container.read(liveCommentProvider).comments;
      expect(
        comments.map((c) => c.id),
        unorderedEquals(['other-reply', 'our-reply']),
      );
      expect(
        comments.singleWhere((c) => c.id == 'our-reply').clientRef,
        startsWith('local-'),
      );
    },
  );

  test(
    'a late receipt from a previous room cannot change the current feed',
    () async {
      final repo = _ReceiptRepository();
      final container = _container(repo);
      final notifier = container.read(liveCommentProvider.notifier)
        ..startListening(7);
      final pending = _send(notifier);
      notifier.startListening(8);
      repo.stream(8).add(_comment('room-eight', room: 8));
      repo.receipt.complete('room-seven');
      await pending;

      expect(
        container.read(liveCommentProvider).comments.single.id,
        'room-eight',
      );
      expect(container.read(liveCommentProvider).isSending, isFalse);
    },
  );

  test('a replaced overlay lease cannot stop the current subscription', () {
    final repo = _Repository();
    final container = _container(repo);
    final notifier = container.read(liveCommentProvider.notifier);
    final oldLease = Object();
    final currentLease = Object();
    notifier.startListening(7, lease: oldLease);
    notifier.startListening(7, lease: currentLease);
    notifier.stopListening(expectedRoomId: 7, expectedLease: oldLease);
    repo.stream(7).add(_comment('still-connected'));
    expect(
      container.read(liveCommentProvider).comments.single.id,
      'still-connected',
    );

    notifier.stopListening(expectedRoomId: 7, expectedLease: currentLease);
    expect(repo.stream(7).hasListener, isFalse);
  });

  test('late pin completion cannot pin a comment in the next room', () async {
    final repo = _Repository()..pendingPin = Completer<void>();
    final container = _container(repo);
    final notifier = container.read(liveCommentProvider.notifier)
      ..startListening(7);
    repo.stream(7).add(_comment('seven'));
    final pin = notifier.pinComment('seven');
    notifier.startListening(8);
    repo.stream(8).add(_comment('eight', room: 8));
    repo.pendingPin!.complete();
    await pin;
    expect(container.read(liveCommentProvider).pinnedComment, isNull);
    expect(container.read(liveCommentProvider).comments.single.id, 'eight');
  });

  test('failed moderation keeps the message; successful deletion rejects stale echoes', () async {
    final repo = _Repository()..rejectDelete = true;
    final container = _container(repo);
    final notifier = container.read(liveCommentProvider.notifier)
      ..startListening(7);
    repo.stream(7).add(_comment('message'));
    await expectLater(
      notifier.deleteComment('message'),
      throwsA(isA<LiveSendException>()),
    );
    expect(container.read(liveCommentProvider).comments.single.id, 'message');

    repo.rejectDelete = false;
    await notifier.deleteComment('message');
    repo.stream(7).add(_comment('message'));
    expect(container.read(liveCommentProvider).comments, isEmpty);
  });

  test(
    'a pending local reply is rejected before sending or adding a bubble',
    () async {
      final repo = _Repository();
      final container = _container(repo);
      final notifier = container.read(liveCommentProvider.notifier)
        ..startListening(7);
      await expectLater(
        _send(notifier, reply: 'local-pending'),
        throwsA(isA<LiveSendException>()),
      );
      expect(repo.sent, isEmpty);
      expect(container.read(liveCommentProvider).comments, isEmpty);
    },
  );
}
