import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'comment_models.dart';
import 'comment_repository.dart';

/// State holder for the live comment feed of a single room.
class LiveCommentState {
  const LiveCommentState({
    this.comments = const [],
    this.pinnedComment,
    this.chatMode = ChatMode.normal,
    this.mutedUsers = const [],
    this.blockedUsers = const [],
    this.isSending = false,
  });

  final List<LiveComment> comments;
  final LiveComment? pinnedComment;
  final ChatMode chatMode;
  final List<MutedUser> mutedUsers;
  final List<BlockedUser> blockedUsers;
  final bool isSending;

  List<LiveComment> get visibleComments {
    final list = List<LiveComment>.from(comments);
    list.sort((a, b) {
      if (a.isPinned && !b.isPinned) return -1;
      if (!a.isPinned && b.isPinned) return 1;
      return b.timestamp.compareTo(a.timestamp);
    });
    return list.take(50).toList(growable: false);
  }

  LiveCommentState copyWith({
    List<LiveComment>? comments,
    LiveComment? pinnedComment,
    bool? clearPinned,
    ChatMode? chatMode,
    List<MutedUser>? mutedUsers,
    List<BlockedUser>? blockedUsers,
    bool? isSending,
  }) {
    return LiveCommentState(
      comments: comments ?? this.comments,
      pinnedComment:
          clearPinned == true ? null : (pinnedComment ?? this.pinnedComment),
      chatMode: chatMode ?? this.chatMode,
      mutedUsers: mutedUsers ?? this.mutedUsers,
      blockedUsers: blockedUsers ?? this.blockedUsers,
      isSending: isSending ?? this.isSending,
    );
  }
}

class LiveCommentNotifier extends Notifier<LiveCommentState> {
  StreamSubscription<LiveComment>? _subscription;
  int _roomId = 0;

  @override
  LiveCommentState build() {
    ref.onDispose(_disposeSubscription);
    return const LiveCommentState();
  }

  void startListening(int roomId) {
    if (_roomId == roomId && _subscription != null) return;

    _disposeSubscription();
    _roomId = roomId;

    // Never carry comments or room-specific moderation state into another room.
    state = const LiveCommentState();

    final repo = ref.read(liveCommentRepositoryProvider);
    _subscription = repo.commentStream(roomId).listen(_onComment);
    unawaited(_loadInitialState(roomId));
  }

  Future<void> _loadInitialState(int roomId) async {
    final repo = ref.read(liveCommentRepositoryProvider);
    try {
      final results = await Future.wait([
        repo.getChatMode(roomId),
        repo.getMutedUsers(roomId),
        repo.getBlockedUsers(),
      ]);
      if (_roomId != roomId) return;
      state = state.copyWith(
        chatMode: results[0] as ChatMode,
        mutedUsers: results[1] as List<MutedUser>,
        blockedUsers: results[2] as List<BlockedUser>,
      );
    } catch (_) {
      // Keep the safe default state. Server-side rules remain authoritative.
    }
  }

  void _onComment(LiveComment comment) {
    if (comment.roomId != _roomId) return;

    // Sentinel: soft-delete event from Realtime UPDATE.
    if (comment.isLeave && comment.authorId.isEmpty) {
      final removed = comment.id;
      final updated = state.comments.where((c) => c.id != removed).toList();
      state = state.copyWith(
        comments: updated,
        clearPinned: state.pinnedComment?.id == removed,
      );
      return;
    }

    // Realtime may redeliver an event after reconnect. IDs are authoritative.
    if (state.comments.any((existing) => existing.id == comment.id)) {
      return;
    }

    final updated = List<LiveComment>.from(state.comments)..add(comment);
    state = state.copyWith(
      comments: updated,
      pinnedComment: comment.isPinned ? comment : state.pinnedComment,
    );
  }

  void _disposeSubscription() {
    final subscription = _subscription;
    _subscription = null;
    if (subscription != null) {
      unawaited(subscription.cancel());
    }
  }

  /// Explicit lifecycle hook retained for existing tests and callers.
  /// Riverpod also invokes [_disposeSubscription] through [ref.onDispose].
  void disposeNotifier() {
    _disposeSubscription();
    _roomId = 0;
  }

  Future<void> sendComment({
    required String authorId,
    required String authorName,
    required String authorAvatar,
    required CommentAuthorRole authorRole,
    required String text,
    String? replyToId,
    String? replyToName,
    List<String> mentionedUserIds = const [],
  }) async {
    final normalized = text.trim();
    if (normalized.isEmpty || _roomId == 0 || state.isSending) return;

    state = state.copyWith(isSending: true);
    final roomId = _roomId;
    final repo = ref.read(liveCommentRepositoryProvider);
    final comment = LiveComment(
      id: 'local-${DateTime.now().microsecondsSinceEpoch}',
      roomId: roomId,
      authorId: authorId,
      authorName: authorName,
      authorAvatar: authorAvatar,
      authorRole: authorRole,
      text: normalized,
      timestamp: DateTime.now(),
      replyToId: replyToId,
      replyToName: replyToName,
      mentionedUserIds: mentionedUserIds,
    );

    try {
      await repo.sendComment(roomId, comment);
    } finally {
      if (_roomId == roomId) {
        state = state.copyWith(isSending: false);
      }
    }
  }

  Future<void> pinComment(String commentId) async {
    final repo = ref.read(liveCommentRepositoryProvider);
    await repo.setPinned(_roomId, commentId, true);
    final comment = state.comments.where((c) => c.id == commentId).firstOrNull;
    if (comment != null) {
      final pinned = comment.copyWith(isPinned: true);
      state = state.copyWith(
        comments: state.comments
            .map((c) => c.id == commentId ? pinned : c)
            .toList(),
        pinnedComment: pinned,
      );
    }
  }

  Future<void> unpinComment() async {
    final pinned = state.pinnedComment;
    if (pinned == null) return;
    final repo = ref.read(liveCommentRepositoryProvider);
    await repo.setPinned(_roomId, pinned.id, false);
    state = state.copyWith(
      comments: state.comments
          .map((c) => c.id == pinned.id ? c.copyWith(isPinned: false) : c)
          .toList(),
      clearPinned: true,
    );
  }

  Future<void> deleteComment(String commentId) async {
    final repo = ref.read(liveCommentRepositoryProvider);
    await repo.deleteComment(_roomId, commentId);
    state = state.copyWith(
      comments: state.comments.where((c) => c.id != commentId).toList(),
      clearPinned: state.pinnedComment?.id == commentId,
    );
  }

  Future<void> muteUser(String userId, {String? reason}) async {
    final repo = ref.read(liveCommentRepositoryProvider);
    await repo.muteUser(_roomId, userId, reason: reason);
    state = state.copyWith(mutedUsers: await repo.getMutedUsers(_roomId));
  }

  Future<void> unmuteUser(String userId) async {
    final repo = ref.read(liveCommentRepositoryProvider);
    await repo.unmuteUser(_roomId, userId);
    state = state.copyWith(mutedUsers: await repo.getMutedUsers(_roomId));
  }

  Future<void> blockUser(String userId) async {
    final repo = ref.read(liveCommentRepositoryProvider);
    await repo.blockUser(userId);
    state = state.copyWith(blockedUsers: await repo.getBlockedUsers());
  }

  Future<void> unblockUser(String userId) async {
    final repo = ref.read(liveCommentRepositoryProvider);
    await repo.unblockUser(userId);
    state = state.copyWith(blockedUsers: await repo.getBlockedUsers());
  }

  Future<void> setChatMode(ChatMode mode) async {
    final repo = ref.read(liveCommentRepositoryProvider);
    await repo.setChatMode(_roomId, mode);
    state = state.copyWith(chatMode: mode);
  }
}

final liveCommentProvider =
    NotifierProvider<LiveCommentNotifier, LiveCommentState>(
  LiveCommentNotifier.new,
);
