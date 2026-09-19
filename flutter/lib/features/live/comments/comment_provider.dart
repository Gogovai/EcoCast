import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'comment_models.dart';
import 'comment_repository.dart';

class LiveCommentState {
  const LiveCommentState({this.comments = const [], this.pinnedComment, this.chatMode = ChatMode.normal, this.mutedUsers = const [], this.blockedUsers = const [], this.isSending = false});
  final List<LiveComment> comments;
  final LiveComment? pinnedComment;
  final ChatMode chatMode;
  final List<MutedUser> mutedUsers;
  final List<BlockedUser> blockedUsers;
  final bool isSending;

  List<LiveComment> get visibleComments {
    final list = List<LiveComment>.from(comments);
    list.sort((a, b) { if (a.isPinned && !b.isPinned) return -1; if (!a.isPinned && b.isPinned) return 1; return b.timestamp.compareTo(a.timestamp); });
    return list.take(50).toList(growable: false);
  }

  LiveCommentState copyWith({List<LiveComment>? comments, LiveComment? pinnedComment, bool? clearPinned, ChatMode? chatMode, List<MutedUser>? mutedUsers, List<BlockedUser>? blockedUsers, bool? isSending}) => LiveCommentState(comments: comments ?? this.comments, pinnedComment: clearPinned == true ? null : (pinnedComment ?? this.pinnedComment), chatMode: chatMode ?? this.chatMode, mutedUsers: mutedUsers ?? this.mutedUsers, blockedUsers: blockedUsers ?? this.blockedUsers, isSending: isSending ?? this.isSending);
}

class LiveCommentNotifier extends Notifier<LiveCommentState> {
  StreamSubscription<LiveComment>? _subscription;
  int _roomId = 0;

  @override
  LiveCommentState build() { ref.onDispose(_disposeSubscription); return const LiveCommentState(); }

  void startListening(int roomId) {
    if (_roomId == roomId && _subscription != null) return;
    _subscription?.cancel();
    _roomId = roomId;
    state = const LiveCommentState();
    final repo = ref.read(liveCommentRepositoryProvider);
    _subscription = repo.commentStream(roomId).listen(_onComment);
    _loadInitialState(roomId);
  }

  void stopListening() { _subscription?.cancel(); _subscription = null; _roomId = 0; try { state = const LiveCommentState(); } catch (_) {} }
  void _disposeSubscription() { _subscription?.cancel(); _subscription = null; }

  Future<void> _loadInitialState(int roomId) async {
    final repo = ref.read(liveCommentRepositoryProvider);
    try {
      final results = await Future.wait([repo.getChatMode(roomId), repo.getMutedUsers(roomId), repo.getBlockedUsers()]);
      if (_roomId != roomId) return;
      state = state.copyWith(chatMode: results[0] as ChatMode, mutedUsers: results[1] as List<MutedUser>, blockedUsers: results[2] as List<BlockedUser>);
    } catch (_) {}
  }

  void _onComment(LiveComment comment) {
    if (comment.roomId != _roomId) return;
    if (comment.isLeave && comment.authorId.isEmpty) {
      state = state.copyWith(comments: state.comments.where((c) => c.id != comment.id).toList(), clearPinned: state.pinnedComment?.id == comment.id);
      return;
    }
    final updated = List<LiveComment>.from(state.comments);
    final index = updated.indexWhere((c) => c.id == comment.id);
    if (index >= 0) {
      updated[index] = comment;
    } else {
      // Realtime rows receive a server UUID, while an optimistic local
      // message uses a local-* id. Reconcile the two representations by
      // matching the same sender/message within a short time window.
      final optimisticIndex = updated.indexWhere(
        (c) =>
            c.id.startsWith('local-') &&
            c.authorId == comment.authorId &&
            c.text == comment.text &&
            comment.timestamp.difference(c.timestamp).abs() <
                const Duration(seconds: 15),
      );
      if (optimisticIndex >= 0) {
        updated[optimisticIndex] = comment;
      } else {
        updated.add(comment);
      }
    }
    state = state.copyWith(
      comments: updated,
      pinnedComment: comment.isPinned ? comment : state.pinnedComment,
    );
  }

  Future<void> sendComment({int? roomId, required String authorId, required String authorName, required String authorAvatar, required CommentAuthorRole authorRole, required String text, String? replyToId, String? replyToName, List<String> mentionedUserIds = const []}) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty || state.isSending) return;
    final targetRoomId = _roomId != 0 ? _roomId : (roomId ?? 0);
    if (targetRoomId == 0) throw const LiveSendException('room_not_found');
    if (_roomId != targetRoomId) startListening(targetRoomId);
    state = state.copyWith(isSending: true);
    final repo = ref.read(liveCommentRepositoryProvider);
    final comment = LiveComment(id: 'local-${DateTime.now().microsecondsSinceEpoch}', roomId: targetRoomId, authorId: authorId, authorName: authorName, authorAvatar: authorAvatar, authorRole: authorRole, text: trimmed, timestamp: DateTime.now(), replyToId: replyToId, replyToName: replyToName, mentionedUserIds: mentionedUserIds);
    try {
      for (var attempt = 1; attempt <= 3; attempt++) {
        try {
          await repo.sendComment(targetRoomId, comment);

          // The server is the source of truth, but the sender should not
          // have to wait for a Realtime round-trip to see a message they
          // successfully sent. Add the local representation immediately.
          // When Realtime delivers the canonical row, _onComment replaces
          // this optimistic entry instead of creating a duplicate.
          _onComment(comment);
          return;
        } on LiveSendException catch (e) {
          if (e.reason != 'not_member' || attempt == 3) rethrow;
          debugPrint('[comment] membership not settled; retry $attempt');
          await Future<void>.delayed(Duration(milliseconds: 350 * attempt));
        }
      }
    } finally { state = state.copyWith(isSending: false); }
  }

  Future<void> pinComment(String id) async {
    await ref.read(liveCommentRepositoryProvider).setPinned(_roomId, id, true);
    final updated = state.comments.map((comment) => comment.copyWith(isPinned: comment.id == id)).toList(growable: false);
    final pinned = updated.where((comment) => comment.id == id).firstOrNull;
    state = state.copyWith(comments: updated, pinnedComment: pinned);
  }

  Future<void> unpinComment() async {
    final c = state.pinnedComment;
    if (c == null) return;
    await ref.read(liveCommentRepositoryProvider).setPinned(_roomId, c.id, false);
    final updated = state.comments.map((comment) => comment.id == c.id ? comment.copyWith(isPinned: false) : comment).toList(growable: false);
    state = state.copyWith(comments: updated, clearPinned: true);
  }

  Future<void> deleteComment(String id) async {
    await ref.read(liveCommentRepositoryProvider).deleteComment(_roomId, id);
    final wasPinned = state.pinnedComment?.id == id;
    state = state.copyWith(
      comments: state.comments.where((comment) => comment.id != id).toList(growable: false),
      clearPinned: wasPinned,
    );
  }

  Future<void> muteUser(String id, {String? reason}) async { final repo = ref.read(liveCommentRepositoryProvider); await repo.muteUser(_roomId, id, reason: reason); state = state.copyWith(mutedUsers: await repo.getMutedUsers(_roomId)); }
  Future<void> unmuteUser(String id) async { final repo = ref.read(liveCommentRepositoryProvider); await repo.unmuteUser(_roomId, id); state = state.copyWith(mutedUsers: await repo.getMutedUsers(_roomId)); }
  Future<void> blockUser(String id) async { await ref.read(liveCommentRepositoryProvider).blockUser(id); }
  Future<void> unblockUser(String id) async { await ref.read(liveCommentRepositoryProvider).unblockUser(id); }
  Future<void> setChatMode(ChatMode mode) async { final repo = ref.read(liveCommentRepositoryProvider); await repo.setChatMode(_roomId, mode); state = state.copyWith(chatMode: mode); }
}

final liveCommentProvider = NotifierProvider<LiveCommentNotifier, LiveCommentState>(LiveCommentNotifier.new);
