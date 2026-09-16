import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint;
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
      pinnedComment: clearPinned == true
          ? null
          : (pinnedComment ?? this.pinnedComment),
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
    try {
      state = const LiveCommentState();
    } catch (_) {
      // Provider already disposed — subscription is cancelled, nothing to do.
    }
  }

  /// Provider-disposal teardown: cancel the realtime subscription without
  /// touching state (state writes are forbidden during disposal).
  void _disposeSubscription() {
    _subscription?.cancel();
    _subscription = null;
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
      pinnedComment: comment.isPinned ? comment : state.pinnedComment,
    );
  }

  // ── Actions ────────────────────────────────────────────────────────

  Future<void> sendComment({
    int? roomId,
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
    // Keep the active subscription authoritative for legacy callers that
    // omit the room or pass a stale route id. The room composer passes the
    // current id explicitly, so production sends still stay room-scoped.
    final targetRoomId = _roomId != 0 ? _roomId : (roomId ?? 0);
    if (targetRoomId == 0) return;
    if (_roomId != targetRoomId) startListening(targetRoomId);
    state = state.copyWith(isSending: true);
    final repo = ref.read(liveCommentRepositoryProvider);
    final comment = LiveComment(
      id: 'local-${DateTime.now().microsecondsSinceEpoch}',
      roomId: targetRoomId,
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
      try {
        await repo.sendComment(targetRoomId, comment);
      } on LiveSendException catch (error) {
        // Membership and Realtime can settle a moment after the room UI is
        // visible. Retry up to 3 times with increasing delays for the
        // transient `not_member` response; all policy errors remain
        // authoritative and are surfaced immediately.
        if (error.reason != 'not_member') rethrow;
        debugPrint('[comment] not_member error, retrying (max 3 attempts)');
        for (int attempt = 1; attempt <= 3; attempt++) {
          await Future<void>.delayed(Duration(milliseconds: 500 * attempt));
          debugPrint('[comment] retry attempt $attempt');
          try {
            await repo.sendComment(targetRoomId, comment);
            debugPrint('[comment] send succeeded on attempt $attempt');
            break;
          } on LiveSendException catch (retryError) {
            if (retryError.reason != 'not_member' || attempt == 3) rethrow;
          }
        }
      }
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
