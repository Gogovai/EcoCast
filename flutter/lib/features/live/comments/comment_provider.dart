import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'comment_models.dart';
import 'comment_moderation_service.dart';
import 'comment_repository.dart';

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
    return list.take(200).toList(growable: false);
  }

  LiveCommentState copyWith({
    List<LiveComment>? comments,
    LiveComment? pinnedComment,
    bool? clearPinned,
    ChatMode? chatMode,
    List<MutedUser>? mutedUsers,
    List<BlockedUser>? blockedUsers,
    bool? isSending,
  }) => LiveCommentState(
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

class LiveCommentNotifier extends Notifier<LiveCommentState> {
  StreamSubscription<LiveComment>? _subscription;
  int _roomId = 0;
  int _lastRoomId = 0;

  /// Placeholder ids of optimistic sends that the server echo has not
  /// confirmed yet. Cleared when switching rooms or disposing the provider.
  final Set<String> _pendingLocalIds = <String>{};

  @override
  LiveCommentState build() {
    ref.onDispose(_disposeSubscription);
    return const LiveCommentState();
  }

  void startListening(int roomId) {
    if (_roomId == roomId && _subscription != null) return;
    _subscription?.cancel();
    final isResumingRoom = _lastRoomId == roomId;
    final lastCommentTime = isResumingRoom
        ? state.comments
              .where((comment) => !comment.id.startsWith('local-'))
              .map((comment) => comment.timestamp)
              .fold<DateTime?>(
                null,
                (latest, timestamp) =>
                    latest == null || timestamp.isAfter(latest)
                    ? timestamp
                    : latest,
              )
        : null;
    _roomId = roomId;
    _lastRoomId = roomId;
    if (!isResumingRoom) {
      _pendingLocalIds.clear();
      state = const LiveCommentState();
    }
    final repo = ref.read(liveCommentRepositoryProvider);
    _subscription = repo
        .resumeCommentStream(roomId, after: lastCommentTime)
        .listen(
          _onComment,
          onError: (Object error, StackTrace stackTrace) {
            debugPrint(
              '[live-comment] Realtime stream failed: $error\n$stackTrace',
            );
          },
        );
    _loadInitialState(roomId);
  }

  void stopListening() {
    _subscription?.cancel();
    _subscription = null;
    _roomId = 0;
  }

  void _disposeSubscription() {
    _subscription?.cancel();
    _subscription = null;
    _pendingLocalIds.clear();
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
    } catch (error, stackTrace) {
      if (_roomId == roomId) {
        debugPrint(
          '[live-comment] Initial room state failed: $error\n$stackTrace',
        );
      }
    }
  }

  void _onComment(LiveComment comment) {
    if (comment.roomId != _roomId) return;
    if (comment.isLeave && comment.authorId.isEmpty) {
      state = state.copyWith(
        comments: state.comments.where((c) => c.id != comment.id).toList(),
        clearPinned: state.pinnedComment?.id == comment.id,
      );
      return;
    }
    final updated = List<LiveComment>.from(state.comments);
    var index = updated.indexWhere((c) => c.id == comment.id);
    if (index < 0) {
      index = _pendingIndexOf(updated, comment);
    }
    if (index >= 0) {
      // Confirming a send: keep the placeholder's feed key so the row the
      // sender already sees is updated in place instead of duplicated.
      final localRef = updated[index].clientRef;
      if (localRef != null && comment.clientRef == null) {
        comment = comment.copyWith(clientRef: localRef);
      }
      _pendingLocalIds.remove(updated[index].id);
      updated[index] = comment;
    } else {
      updated.add(comment);
    }
    state = state.copyWith(
      comments: updated,
      pinnedComment: comment.isPinned ? comment : state.pinnedComment,
    );
  }

  /// Index of the in-flight placeholder that [comment] confirms — same author
  /// and text, not confirmed yet. Returns -1 when the echo is unrelated.
  int _pendingIndexOf(List<LiveComment> comments, LiveComment comment) {
    if (_pendingLocalIds.isEmpty) return -1;
    // First try exact match (author + text).
    var index = comments.indexWhere(
      (c) =>
          _pendingLocalIds.contains(c.id) &&
          c.authorId == comment.authorId &&
          c.text == comment.text,
    );
    if (index >= 0) return index;
    // Fallback: match by author + timestamp proximity (within 5 seconds)
    // to handle text encoding differences between local and server versions.
    return comments.indexWhere(
      (c) =>
          _pendingLocalIds.contains(c.id) &&
          c.authorId == comment.authorId &&
          c.timestamp.difference(comment.timestamp).inSeconds.abs() < 5,
    );
  }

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
    bool isSubscribed = false,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty || state.isSending) return;
    final targetRoomId = _roomId != 0 ? _roomId : (roomId ?? 0);
    if (targetRoomId == 0) throw const LiveSendException('room_not_found');

    // Enforce chat mode restrictions.
    final moderation = ref.read(commentModerationServiceProvider);
    final isHost = authorRole == CommentAuthorRole.host;
    final isModerator = authorRole == CommentAuthorRole.moderator;
    final isMuted = state.mutedUsers.any((m) => m.userId == authorId);
    final isBlocked = state.blockedUsers.any((b) => b.userId == authorId);
    final lastComment = state.comments
        .where((c) => c.authorId == authorId && !c.isSystem)
        .map((c) => c.timestamp)
        .fold<DateTime?>(null, (a, b) => a == null || b.isAfter(a) ? b : a);
    final (allowed, reason, _) = moderation.check(
      mode: state.chatMode,
      isBlocked: isBlocked,
      isMuted: isMuted,
      isFollowing: true,
      isSubscribed: isSubscribed,
      isHost: isHost,
      isModerator: isModerator,
      lastCommentTime: lastComment,
    );
    if (!allowed) throw LiveSendException(reason ?? 'chat_restricted');

    if (_roomId != targetRoomId) startListening(targetRoomId);
    state = state.copyWith(isSending: true);
    final repo = ref.read(liveCommentRepositoryProvider);
    final localId = 'local-${DateTime.now().microsecondsSinceEpoch}';
    final comment = LiveComment(
      id: localId,
      clientRef: localId,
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
    // Render the message straight away — the room must never look like the
    // send did nothing while the RPC and its realtime echo are in flight.
    // The echo replaces this placeholder in place (see [_onComment]).
    _pendingLocalIds.add(localId);
    state = state.copyWith(comments: [...state.comments, comment]);
    try {
      for (var attempt = 1; attempt <= 3; attempt++) {
        try {
          await repo.sendComment(targetRoomId, comment);
          return;
        } on LiveSendException catch (e) {
          if (e.reason != 'not_member' || attempt == 3) rethrow;
          debugPrint('[comment] membership not settled; retry $attempt');
          await Future<void>.delayed(Duration(milliseconds: 350 * attempt));
        }
      }
    } catch (_) {
      // A rejected send must not leave a ghost message in the feed.
      _pendingLocalIds.remove(localId);
      state = state.copyWith(
        comments: state.comments
            .where((c) => c.feedKey != localId)
            .toList(growable: false),
      );
      rethrow;
    } finally {
      state = state.copyWith(isSending: false);
    }
  }

  Future<void> pinComment(String id) async {
    await ref.read(liveCommentRepositoryProvider).setPinned(_roomId, id, true);
    final updated = state.comments
        .map((comment) => comment.copyWith(isPinned: comment.id == id))
        .toList(growable: false);
    final pinned = updated.where((comment) => comment.id == id).firstOrNull;
    state = state.copyWith(comments: updated, pinnedComment: pinned);
  }

  Future<void> unpinComment() async {
    final c = state.pinnedComment;
    if (c == null) return;
    await ref
        .read(liveCommentRepositoryProvider)
        .setPinned(_roomId, c.id, false);
    final updated = state.comments
        .map(
          (comment) =>
              comment.id == c.id ? comment.copyWith(isPinned: false) : comment,
        )
        .toList(growable: false);
    state = state.copyWith(comments: updated, clearPinned: true);
  }

  Future<void> deleteComment(String id) async {
    await ref.read(liveCommentRepositoryProvider).deleteComment(_roomId, id);
    final wasPinned = state.pinnedComment?.id == id;
    state = state.copyWith(
      comments: state.comments
          .where((comment) => comment.id != id)
          .toList(growable: false),
      clearPinned: wasPinned,
    );
  }

  Future<void> muteUser(String id, {String? reason}) async {
    final repo = ref.read(liveCommentRepositoryProvider);
    await repo.muteUser(_roomId, id, reason: reason);
    state = state.copyWith(mutedUsers: await repo.getMutedUsers(_roomId));
  }

  Future<void> unmuteUser(String id) async {
    final repo = ref.read(liveCommentRepositoryProvider);
    await repo.unmuteUser(_roomId, id);
    state = state.copyWith(mutedUsers: await repo.getMutedUsers(_roomId));
  }

  Future<void> blockUser(String id) async {
    await ref.read(liveCommentRepositoryProvider).blockUser(id);
  }

  Future<void> unblockUser(String id) async {
    await ref.read(liveCommentRepositoryProvider).unblockUser(id);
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
