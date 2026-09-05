import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'comment_models.dart';
import 'comment_repository.dart';

/// State holder for the live comment feed of a single room.
///
/// Manages the comment list, pinned comment, chat mode, muted/blocked users,
/// and provides methods for sending, pinning, deleting, muting, and blocking.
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

  /// Only the visible comments (newest first, capped at ~50 for display).
  List<LiveComment> get visibleComments {
    final list = List<LiveComment>.from(comments);
    // Pinned comments stay at the top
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
      pinnedComment: clearPinned == true ? null : (pinnedComment ?? this.pinnedComment),
      chatMode: chatMode ?? this.chatMode,
      mutedUsers: mutedUsers ?? this.mutedUsers,
      blockedUsers: blockedUsers ?? this.blockedUsers,
      isSending: isSending ?? this.isSending,
    );
  }
}

/// Notifier that manages the live comment feed for a single room.
class LiveCommentNotifier extends Notifier<LiveCommentState> {
  StreamSubscription<LiveComment>? _subscription;
  int _roomId = 0;

  @override
  LiveCommentState build() => const LiveCommentState();

  /// Start listening to comments for [roomId].
  ///
  /// Always begins from a fresh slate: switching rooms (or re-entering one)
  /// clears any comments left over from a previous room so messages from
  /// another room can never leak into this feed, and the repository replays
  /// this room's recent history.
  void startListening(int roomId) {
    if (_roomId == roomId && _subscription != null) return;
    _subscription?.cancel();
    _roomId = roomId;
    state = const LiveCommentState();
    final repo = ref.read(liveCommentRepositoryProvider);
    _subscription = repo.commentStream(roomId).listen(_onComment);
    _loadInitialState(roomId);
  }

  /// Stop listening and drop all state for the current room. Call when the
  /// room UI is left so the realtime subscription is torn down instead of
  /// lingering for the app's lifetime.
  void stopListening() {
    _subscription?.cancel();
    _subscription = null;
    _roomId = 0;
    state = const LiveCommentState();
  }

  Future<void> _loadInitialState(int roomId) async {
    final repo = ref.read(liveCommentRepositoryProvider);
    final results = await Future.wait([
      repo.getChatMode(roomId),
      repo.getMutedUsers(roomId),
      repo.getBlockedUsers(),
    ]);
    state = state.copyWith(
      chatMode: results[0] as ChatMode,
      mutedUsers: results[1] as List<MutedUser>,
      blockedUsers: results[2] as List<BlockedUser>,
    );
  }

  void _onComment(LiveComment comment) {
    // Sentinel: soft-delete event from Realtime UPDATE.
    if (comment.isLeave && comment.authorId.isEmpty) {
      final removed = comment.id;
      final updated = state.comments.where((c) => c.id != removed).toList();
      final clearedPinned = state.pinnedComment?.id == removed;
      state = state.copyWith(
        comments: updated,
        clearPinned: clearedPinned,
      );
      return;
    }
    final existing = state.comments.indexWhere((c) => c.id == comment.id);
    final updated = List<LiveComment>.from(state.comments);
    if (existing >= 0) {
      // Same message redelivered (Realtime pin/soft-state UPDATE): update it
      // in place so a comment is never rendered twice.
      updated[existing] = comment;
    } else {
      updated.add(comment);
    }
    state = state.copyWith(
      comments: updated,
      pinnedComment: comment.isPinned ? comment : null,
    );
  }

  // ── Actions ────────────────────────────────────────────────────────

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
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    if (state.isSending) return; // duplicate-submission guard
    state = state.copyWith(isSending: true);
    final repo = ref.read(liveCommentRepositoryProvider);
    final comment = LiveComment(
      id: 'local-${DateTime.now().millisecondsSinceEpoch}',
      roomId: _roomId,
      authorId: authorId,
      authorName: authorName,
      authorAvatar: authorAvatar,
      authorRole: authorRole,
      text: trimmed,
      timestamp: DateTime.now(),
      replyToId: replyToId,
      replyToName: replyToName,
      mentionedUserIds: mentionedUserIds,
    );
    try {
      await repo.sendComment(_roomId, comment);
    } finally {
      // Reset the flag even when the send fails so the UI can retry — the
      // error is rethrown for the caller to surface.
      state = state.copyWith(isSending: false);
    }
  }

  Future<void> pinComment(String commentId) async {
    final repo = ref.read(liveCommentRepositoryProvider);
    await repo.setPinned(_roomId, commentId, true);
    final comment = state.comments.where((c) => c.id == commentId).firstOrNull;
    if (comment != null) {
      state = state.copyWith(pinnedComment: comment.copyWith(isPinned: true));
    }
  }

  Future<void> unpinComment() async {
    final pinned = state.pinnedComment;
    if (pinned == null) return;
    final repo = ref.read(liveCommentRepositoryProvider);
    await repo.setPinned(_roomId, pinned.id, false);
    state = state.copyWith(clearPinned: true);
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
    state = state.copyWith(
      mutedUsers: await repo.getMutedUsers(_roomId),
    );
  }

  Future<void> unmuteUser(String userId) async {
    final repo = ref.read(liveCommentRepositoryProvider);
    await repo.unmuteUser(_roomId, userId);
    state = state.copyWith(
      mutedUsers: await repo.getMutedUsers(_roomId),
    );
  }

  Future<void> blockUser(String userId) async {
    final repo = ref.read(liveCommentRepositoryProvider);
    await repo.blockUser(userId);
    state = state.copyWith(
      blockedUsers: await repo.getBlockedUsers(),
    );
  }

  Future<void> unblockUser(String userId) async {
    final repo = ref.read(liveCommentRepositoryProvider);
    await repo.unblockUser(userId);
    state = state.copyWith(
      blockedUsers: await repo.getBlockedUsers(),
    );
  }

  Future<void> setChatMode(ChatMode mode) async {
    final repo = ref.read(liveCommentRepositoryProvider);
    await repo.setChatMode(_roomId, mode);
    state = state.copyWith(chatMode: mode);
  }
}

/// Provider for a room's live comment state.
final liveCommentProvider = NotifierProvider<LiveCommentNotifier, LiveCommentState>(
  LiveCommentNotifier.new,
);