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
  int _generation = 0;
  Object? _lease;

  bool _isCurrent(int roomId, int generation) =>
      ref.mounted && _roomId == roomId && _generation == generation;

  /// Placeholder ids of optimistic sends that the server echo has not
  /// confirmed yet. Cleared when switching rooms or disposing the provider.
  final Set<String> _pendingLocalIds = <String>{};
  final Set<String> _awaitingReceiptIds = <String>{};
  final Set<String> _deletedMessageIds = <String>{};

  @override
  LiveCommentState build() {
    ref.onDispose(_disposeSubscription);
    return const LiveCommentState();
  }

  void startListening(int roomId, {Object? lease}) {
    _lease = lease;
    if (_roomId == roomId && _subscription != null) return;
    final generation = ++_generation;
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
      _deletedMessageIds.clear();
      state = const LiveCommentState();
    }
    state = state.copyWith(
      isSending: false,
      comments: state.comments
          .where((comment) => !_pendingLocalIds.contains(comment.id))
          .toList(growable: false),
    );
    _pendingLocalIds.clear();
    _awaitingReceiptIds.clear();
    final repo = ref.read(liveCommentRepositoryProvider);
    _subscription = repo
        .resumeCommentStream(roomId, after: lastCommentTime)
        .listen(
          (comment) {
            if (_isCurrent(roomId, generation)) _onComment(comment);
          },
          onError: (Object error, StackTrace stack) {
            // Channel setup errors must not become uncaught zone errors.
            debugPrint('Live comment stream failed: $error');
          },
        );
    _loadInitialState(roomId, generation);
  }

  void stopListening({int? expectedRoomId, Object? expectedLease}) {
    if (expectedRoomId != null && _roomId != expectedRoomId) return;
    if (expectedLease != null && !identical(_lease, expectedLease)) return;
    ++_generation;
    _lease = null;
    _subscription?.cancel();
    _subscription = null;
    _roomId = 0;
  }

  void _disposeSubscription() {
    ++_generation;
    _roomId = 0;
    _lease = null;
    _subscription?.cancel();
    _subscription = null;
    _pendingLocalIds.clear();
    _awaitingReceiptIds.clear();
    _deletedMessageIds.clear();
  }

  Future<void> _loadInitialState(int roomId, int generation) async {
    final repo = ref.read(liveCommentRepositoryProvider);
    try {
      final results = await Future.wait([
        repo.getChatMode(roomId),
        repo.getMutedUsers(roomId),
        repo.getBlockedUsers(),
      ]);
      if (!_isCurrent(roomId, generation)) return;
      state = state.copyWith(
        chatMode: results[0] as ChatMode,
        mutedUsers: results[1] as List<MutedUser>,
        blockedUsers: results[2] as List<BlockedUser>,
      );
    } catch (_) {}
  }

  void _onComment(LiveComment comment) {
    if (comment.roomId != _roomId) return;
    if (comment.isLeave && comment.authorId.isEmpty) {
      _deletedMessageIds.add(comment.id);
      state = state.copyWith(
        comments: state.comments.where((c) => c.id != comment.id).toList(),
        clearPinned: state.pinnedComment?.id == comment.id,
      );
      return;
    }
    // A moderation event may beat the send RPC's receipt back to this
    // device. Never restore the deleted bubble from that late receipt.
    if (_deletedMessageIds.contains(comment.id)) {
      if (comment.clientRef != null) {
        _pendingLocalIds.remove(comment.clientRef);
        state = state.copyWith(
          comments: state.comments
              .where((c) => c.feedKey != comment.clientRef)
              .toList(growable: false),
        );
      }
      return;
    }
    final updated = List<LiveComment>.from(state.comments);
    var index = comment.clientRef != null
        ? updated.indexWhere((c) => c.feedKey == comment.clientRef)
        : -1;
    if (index < 0) index = updated.indexWhere((c) => c.id == comment.id);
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
      updated.removeWhere((c) => c.id == comment.id && !identical(c, comment));
    } else {
      updated.add(comment);
    }
    if (comment.isPinned) {
      for (var i = 0; i < updated.length; i++) {
        if (updated[i].id != comment.id && updated[i].isPinned) {
          updated[i] = updated[i].copyWith(isPinned: false);
        }
      }
    }
    state = state.copyWith(
      comments: updated,
      pinnedComment: comment.isPinned ? comment : null,
      clearPinned: !comment.isPinned && state.pinnedComment?.id == comment.id,
    );
  }

  /// Index of the in-flight placeholder that [comment] confirms — same author
  /// and text, not confirmed yet. Returns -1 when the echo is unrelated.
  int _pendingIndexOf(List<LiveComment> comments, LiveComment comment) {
    if (_pendingLocalIds.isEmpty) return -1;
    // Prefer an explicit correlation token when the backend supplies one.
    // Without it, match the complete content and reply target. Author/time
    // alone can consume an unrelated message sent from another device.
    return comments.indexWhere(
      (c) =>
          _pendingLocalIds.contains(c.id) &&
          c.authorId == comment.authorId &&
          (comment.clientRef != null
              ? c.clientRef == comment.clientRef
              : !_awaitingReceiptIds.contains(c.id) &&
                    c.text == comment.text &&
                    c.replyToId == comment.replyToId),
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
    if (trimmed.isEmpty) return;
    final targetRoomId = roomId ?? _roomId;
    if (targetRoomId == 0) throw const LiveSendException('room_not_found');
    if (_roomId != 0 && _roomId != targetRoomId) {
      throw const LiveSendException('room_changed');
    }
    if (state.isSending) throw const LiveSendException('send_in_progress');
    if (trimmed.runes.length > 2000) {
      throw const LiveSendException('message_too_long');
    }
    if (replyToId != null &&
        (replyToId.isEmpty || replyToId.startsWith('local-'))) {
      throw const LiveSendException('reply_pending');
    }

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
    // Current membership and settings are enforced in the Supabase send
    // transaction. A stale local mode or pending membership probe must not
    // reject an otherwise permitted send.
    final repo = ref.read(liveCommentRepositoryProvider);
    if (!allowed && repo is! SupabaseLiveCommentRepository) {
      throw LiveSendException(reason ?? 'chat_restricted');
    }

    if (_roomId != targetRoomId) startListening(targetRoomId);
    final generation = _generation;
    state = state.copyWith(isSending: true);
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
    if (repo is LiveCommentReceiptRepository) _awaitingReceiptIds.add(localId);
    state = state.copyWith(comments: [...state.comments, comment]);
    try {
      for (var attempt = 1; attempt <= 3; attempt++) {
        if (!_isCurrent(targetRoomId, generation)) {
          throw const LiveSendException('room_changed');
        }
        try {
          if (repo is LiveCommentReceiptRepository) {
            final serverId = await (repo as LiveCommentReceiptRepository)
                .sendCommentWithReceipt(targetRoomId, comment);
            if (_isCurrent(targetRoomId, generation)) {
              _awaitingReceiptIds.remove(localId);
              if (serverId != null) {
                final echoed = state.comments
                    .where((c) => c.id == serverId)
                    .firstOrNull;
                _onComment(
                  (echoed ?? comment.copyWith(id: serverId)).copyWith(
                    clientRef: localId,
                  ),
                );
              } else {
                // Older RPCs have no receipt; reconcile an echo that already
                // arrived using complete content and reply identity.
                final echoed = state.comments
                    .where(
                      (c) =>
                          c.id != localId &&
                          c.authorId == authorId &&
                          c.text == trimmed &&
                          c.replyToId == replyToId,
                    )
                    .lastOrNull;
                if (echoed != null)
                  _onComment(echoed.copyWith(clientRef: localId));
              }
            }
          } else {
            await repo.sendComment(targetRoomId, comment);
          }
          return;
        } on LiveSendException catch (e) {
          if (e.reason != 'not_member' || attempt == 3) rethrow;
          debugPrint('[comment] membership not settled; retry $attempt');
          await Future<void>.delayed(Duration(milliseconds: 350 * attempt));
        }
      }
    } catch (_) {
      // A rejected send must not leave a ghost message in the feed.
      if (_isCurrent(targetRoomId, generation)) {
        _pendingLocalIds.remove(localId);
        _awaitingReceiptIds.remove(localId);
        state = state.copyWith(
          comments: state.comments
              .where((c) => c.feedKey != localId)
              .toList(growable: false),
        );
      }
      rethrow;
    } finally {
      if (_isCurrent(targetRoomId, generation)) {
        state = state.copyWith(isSending: false);
      }
    }
  }

  Future<void> pinComment(String id) async {
    final roomId = _roomId;
    final generation = _generation;
    await ref.read(liveCommentRepositoryProvider).setPinned(roomId, id, true);
    if (!_isCurrent(roomId, generation)) return;
    final updated = state.comments
        .map((comment) => comment.copyWith(isPinned: comment.id == id))
        .toList(growable: false);
    final pinned = updated.where((comment) => comment.id == id).firstOrNull;
    state = state.copyWith(comments: updated, pinnedComment: pinned);
  }

  Future<void> unpinComment() async {
    final c = state.pinnedComment;
    if (c == null) return;
    final roomId = _roomId;
    final generation = _generation;
    await ref
        .read(liveCommentRepositoryProvider)
        .setPinned(roomId, c.id, false);
    if (!_isCurrent(roomId, generation)) return;
    final updated = state.comments
        .map(
          (comment) =>
              comment.id == c.id ? comment.copyWith(isPinned: false) : comment,
        )
        .toList(growable: false);
    state = state.copyWith(comments: updated, clearPinned: true);
  }

  Future<void> deleteComment(String id) async {
    final roomId = _roomId;
    final generation = _generation;
    await ref.read(liveCommentRepositoryProvider).deleteComment(roomId, id);
    if (!_isCurrent(roomId, generation)) return;
    _deletedMessageIds.add(id);
    final wasPinned = state.pinnedComment?.id == id;
    state = state.copyWith(
      comments: state.comments
          .where((comment) => comment.id != id)
          .toList(growable: false),
      clearPinned: wasPinned,
    );
  }

  Future<void> muteUser(String id, {String? reason}) async {
    final roomId = _roomId;
    final generation = _generation;
    final repo = ref.read(liveCommentRepositoryProvider);
    await repo.muteUser(roomId, id, reason: reason);
    if (!_isCurrent(roomId, generation)) return;
    final muted = await repo.getMutedUsers(roomId);
    if (_isCurrent(roomId, generation))
      state = state.copyWith(mutedUsers: muted);
  }

  Future<void> unmuteUser(String id) async {
    final roomId = _roomId;
    final generation = _generation;
    final repo = ref.read(liveCommentRepositoryProvider);
    await repo.unmuteUser(roomId, id);
    if (!_isCurrent(roomId, generation)) return;
    final muted = await repo.getMutedUsers(roomId);
    if (_isCurrent(roomId, generation))
      state = state.copyWith(mutedUsers: muted);
  }

  Future<void> blockUser(String id) async {
    await ref.read(liveCommentRepositoryProvider).blockUser(id);
  }

  Future<void> unblockUser(String id) async {
    await ref.read(liveCommentRepositoryProvider).unblockUser(id);
  }

  Future<void> setChatMode(ChatMode mode) async {
    final roomId = _roomId;
    final generation = _generation;
    await ref.read(liveCommentRepositoryProvider).setChatMode(roomId, mode);
    if (_isCurrent(roomId, generation)) state = state.copyWith(chatMode: mode);
  }
}

final liveCommentProvider =
    NotifierProvider<LiveCommentNotifier, LiveCommentState>(
      LiveCommentNotifier.new,
    );
