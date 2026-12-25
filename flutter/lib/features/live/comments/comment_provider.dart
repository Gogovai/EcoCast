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
  StreamSubscription<({int roomId, ChatMode mode})>? _modeSub;
  int _modeVersion = 0;
  int _roomId = 0;
  int _lastRoomId = 0;
  int _session = 0;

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
    final session = ++_session;
    _subscription?.cancel();
    _modeSub?.cancel();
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
    if (repo is SupabaseLiveCommentRepository) {
      _modeSub = repo.modes.stream.listen((event) {
        if (_isCurrent(session) &&
            event.roomId == roomId &&
            event.mode != state.chatMode) {
          _modeVersion++;
          state = state.copyWith(chatMode: event.mode);
        }
      });
    }
    _subscription = repo
        .resumeCommentStream(roomId, after: lastCommentTime)
        .listen(
          (comment) {
            if (_isCurrent(session)) _onComment(comment);
          },
          onError: (Object error, StackTrace stack) {
            debugPrint('[live_comment] stream failed: $error');
          },
        );
    _loadInitialState(roomId, session);
  }

  void stopListening({int? roomId}) {
    if (!ref.mounted || (roomId != null && roomId != _roomId)) return;
    _session++;
    _subscription?.cancel();
    _modeSub?.cancel();
    _subscription = null;
    _roomId = 0;
    state = state.copyWith(
      isSending: false,
      comments: state.comments
          .where((comment) => !_pendingLocalIds.contains(comment.id))
          .toList(),
    );
    _pendingLocalIds.clear();
  }

  void _disposeSubscription() {
    _session++;
    _subscription?.cancel();
    _modeSub?.cancel();
    _subscription = null;
    _pendingLocalIds.clear();
  }

  bool _isCurrent(int session) => ref.mounted && session == _session;

  Future<void> _loadInitialState(int roomId, int session) async {
    final repo = ref.read(liveCommentRepositoryProvider);
    try {
      final version = _modeVersion;
      final results = await Future.wait([
        repo.getChatMode(roomId),
        repo.getMutedUsers(roomId),
        repo.getBlockedUsers(),
      ]);
      if (!_isCurrent(session)) return;
      state = state.copyWith(
        chatMode: version == _modeVersion
            ? results[0] as ChatMode
            : state.chatMode,
        mutedUsers: results[1] as List<MutedUser>,
        blockedUsers: results[2] as List<BlockedUser>,
      );
    } catch (_) {}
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
    final wasPinned = state.pinnedComment?.id == comment.id;
    state = state.copyWith(
      comments: comment.isPinned
          ? updated
                .map(
                  (item) => item.id != comment.id && item.isPinned
                      ? item.copyWith(isPinned: false)
                      : item,
                )
                .toList()
          : updated,
      pinnedComment: comment.isPinned ? comment : null,
      clearPinned: wasPinned && !comment.isPinned,
    );
  }

  /// Index of the in-flight placeholder that [comment] confirms — same author
  /// and text, not confirmed yet. Returns -1 when the echo is unrelated.
  int _pendingIndexOf(List<LiveComment> comments, LiveComment comment) {
    if (_pendingLocalIds.isEmpty) return -1;
    return comments.indexWhere(
      (c) =>
          _pendingLocalIds.contains(c.id) &&
          c.authorId == comment.authorId &&
          c.text == comment.text &&
          c.replyToId == comment.replyToId,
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
    if (targetRoomId == 0 || (_roomId != 0 && _roomId != targetRoomId)) {
      throw const LiveSendException('room_not_found');
    }
    if (state.isSending) throw const LiveSendException('send_in_progress');
    if (_roomId != targetRoomId) startListening(targetRoomId);
    final session = _session;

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
        if (!_isCurrent(session)) return;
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
      if (_isCurrent(session)) {
        _pendingLocalIds.remove(localId);
        state = state.copyWith(
          comments: state.comments
              .where((c) => c.feedKey != localId)
              .toList(growable: false),
        );
      }
      rethrow;
    } finally {
      if (_isCurrent(session)) state = state.copyWith(isSending: false);
    }
  }

  Future<void> pinComment(String id) async {
    final session = _session;
    await ref.read(liveCommentRepositoryProvider).setPinned(_roomId, id, true);
    if (!_isCurrent(session)) return;
    final updated = state.comments
        .map((comment) => comment.copyWith(isPinned: comment.id == id))
        .toList(growable: false);
    final pinned = updated.where((comment) => comment.id == id).firstOrNull;
    state = state.copyWith(comments: updated, pinnedComment: pinned);
  }

  Future<void> unpinComment() async {
    final session = _session;
    final c = state.pinnedComment;
    if (c == null) return;
    await ref
        .read(liveCommentRepositoryProvider)
        .setPinned(_roomId, c.id, false);
    if (!_isCurrent(session)) return;
    final updated = state.comments
        .map(
          (comment) =>
              comment.id == c.id ? comment.copyWith(isPinned: false) : comment,
        )
        .toList(growable: false);
    state = state.copyWith(comments: updated, clearPinned: true);
  }

  Future<void> deleteComment(String id) async {
    final session = _session;
    await ref.read(liveCommentRepositoryProvider).deleteComment(_roomId, id);
    if (!_isCurrent(session)) return;
    final wasPinned = state.pinnedComment?.id == id;
    state = state.copyWith(
      comments: state.comments
          .where((comment) => comment.id != id)
          .toList(growable: false),
      clearPinned: wasPinned,
    );
  }

  Future<void> muteUser(String id, {String? reason}) => _updateMutedUsers(
    (repo, roomId) => repo.muteUser(roomId, id, reason: reason),
  );
  Future<void> unmuteUser(String id) =>
      _updateMutedUsers((repo, roomId) => repo.unmuteUser(roomId, id));
  Future<void> _updateMutedUsers(
    Future<void> Function(LiveCommentRepository, int) update,
  ) async {
    final roomId = _roomId;
    final session = _session;
    final repo = ref.read(liveCommentRepositoryProvider);
    await update(repo, roomId);
    if (!_isCurrent(session)) return;
    final users = await repo.getMutedUsers(roomId);
    if (_isCurrent(session)) state = state.copyWith(mutedUsers: users);
  }

  Future<void> blockUser(String id) async {
    await ref.read(liveCommentRepositoryProvider).blockUser(id);
  }

  Future<void> unblockUser(String id) async {
    await ref.read(liveCommentRepositoryProvider).unblockUser(id);
  }

  Future<void> setChatMode(ChatMode mode) async {
    final session = _session;
    await ref.read(liveCommentRepositoryProvider).setChatMode(_roomId, mode);
    if (_isCurrent(session)) {
      _modeVersion++;
      state = state.copyWith(chatMode: mode);
    }
  }
}

final liveCommentProvider =
    NotifierProvider<LiveCommentNotifier, LiveCommentState>(
      LiveCommentNotifier.new,
    );
