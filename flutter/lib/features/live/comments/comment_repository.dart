import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/utils/db_parse.dart';

import '../../../core/config/supabase_config.dart';
import '../../../repositories/podcast_repository.dart' show photoIdFromUrl;
import 'comment_models.dart';

/// Abstract interface for live room comments.
///
/// Supabase-backed implementation streams new messages over Realtime from
/// `live_room_messages`, sends through the `send_live_message` RPC (bans /
/// slow mode / followers-only enforced server-side), and persists mutes to
/// `live_room_bans`. The mock implementation drives the same interface for
/// demo mode / widget tests.
abstract class LiveCommentRepository {
  /// Stream of new comments for a room.
  Stream<LiveComment> commentStream(int roomId);

  /// Send a comment.
  Future<void> sendComment(int roomId, LiveComment comment);

  /// Pin/unpin a comment.
  Future<void> setPinned(int roomId, String commentId, bool pinned);

  /// Delete a comment.
  Future<void> deleteComment(int roomId, String commentId);

  /// Mute a user in a room.
  Future<void> muteUser(int roomId, String userId, {String? reason});

  /// Unmute a user.
  Future<void> unmuteUser(int roomId, String userId);

  /// Block a user globally.
  Future<void> blockUser(String userId);

  /// Unblock a user.
  Future<void> unblockUser(String userId);

  /// Get muted users for a room.
  Future<List<MutedUser>> getMutedUsers(int roomId);

  /// Get blocked users.
  Future<List<BlockedUser>> getBlockedUsers();

  /// Set the chat mode for a room.
  Future<void> setChatMode(int roomId, ChatMode mode);

  /// Get the current chat mode.
  Future<ChatMode> getChatMode(int roomId);
}

/// Mock implementation backed by an in-memory list with a simulated stream.
class MockLiveCommentRepository implements LiveCommentRepository {
  final Map<int, List<LiveComment>> _comments = {};
  final Map<int, StreamController<LiveComment>> _controllers = {};
  final Map<int, List<MutedUser>> _muted = {};
  final List<BlockedUser> _blocked = [];
  final Map<int, ChatMode> _modes = {};
  int _commentIdCounter = 0;

  // ── Mock data ──────────────────────────────────────────────────────
  static const List<String> _mockNames = [
    'Priya Nair', 'Kenji Tanaka', 'Mike Okafor', 'Emma Clarke',
    'Carlos Ruiz', 'Lena Schmidt', 'Aya Nakamura', 'Sam Wilson',
  ];

  static const List<String> _mockAvatars = [
    '1438761681033-6461ffad8d80', '1472099645785-5658abf4ff4e',
    '1507003211169-0a1dd7228f2d', '1494790108377-be9c29b29330',
    '1500648767791-00dcc994a43e', '1619895862022-09114b41f16f',
    '1534528741775-53994a69daeb', '1517841905240-472988babdf9',
  ];

  static const List<String> _mockMessages = [
    'This is incredible! 🎉',
    'Great insights, thank you!',
    'Can you share the slides?',
    'I have a question about the AI model...',
    'Love this content! 🔥',
    'Coming from the previous episode — so good!',
    'What platform did you use to build this?',
    'The waveform looks amazing!',
    'How do I get started with this?',
    'Mind blown 🤯',
    'Sharing this with my team!',
    'When is the next live session?',
  ];

  @override
  Stream<LiveComment> commentStream(int roomId) {
    _controllers.putIfAbsent(roomId, () {
      // Seed on first listen, not at controller creation — broadcast
      // controllers drop events emitted before a listener attaches.
      return StreamController<LiveComment>.broadcast(
        onListen: () => _seedComments(roomId, _controllers[roomId]!),
      );
    });
    return _controllers[roomId]!.stream;
  }

  void _seedComments(int roomId, StreamController<LiveComment> ctrl) {
    // Join messages
    for (var i = 0; i < 3; i++) {
      final name = _mockNames[i];
      final comment = LiveComment(
        id: 'seed-join-$i',
        roomId: roomId,
        authorId: 'seed-user-$i',
        authorName: name,
        authorAvatar: _mockAvatars[i],
        authorRole: CommentAuthorRole.viewer,
        text: '$name joined',
        timestamp: DateTime.now().subtract(Duration(seconds: 30 - i * 8)),
        isJoin: true,
      );
      _comments.putIfAbsent(roomId, () => []).add(comment);
      ctrl.add(comment);
    }

    // Normal comments
    for (var i = 0; i < 5; i++) {
      final comment = LiveComment(
        id: 'seed-${_commentIdCounter++}',
        roomId: roomId,
        authorId: 'seed-user-${i + 3}',
        authorName: _mockNames[(i + 3) % _mockNames.length],
        authorAvatar: _mockAvatars[(i + 3) % _mockAvatars.length],
        authorRole: i == 0 ? CommentAuthorRole.host : CommentAuthorRole.viewer,
        text: _mockMessages[i % _mockMessages.length],
        timestamp: DateTime.now().subtract(Duration(seconds: 25 - i * 5)),
      );
      _comments.putIfAbsent(roomId, () => []).add(comment);
      ctrl.add(comment);
    }
  }

  @override
  Future<void> sendComment(int roomId, LiveComment comment) async {
    await Future.delayed(const Duration(milliseconds: 20));
    _comments.putIfAbsent(roomId, () => []).add(comment);
    _controllers[roomId]?.add(comment);
  }

  @override
  Future<void> setPinned(int roomId, String commentId, bool pinned) async {
    await Future.delayed(const Duration(milliseconds: 30));
    final list = _comments[roomId];
    if (list == null) return;
    final index = list.indexWhere((c) => c.id == commentId);
    if (index == -1) return;
    list[index] = list[index].copyWith(isPinned: pinned);
  }

  @override
  Future<void> deleteComment(int roomId, String commentId) async {
    await Future.delayed(const Duration(milliseconds: 20));
    _comments[roomId]?.removeWhere((c) => c.id == commentId);
  }

  @override
  Future<void> muteUser(int roomId, String userId, {String? reason}) async {
    await Future.delayed(const Duration(milliseconds: 20));
    _muted.putIfAbsent(roomId, () => []).add(
      MutedUser(
        userId: userId,
        mutedBy: 'host',
        mutedAt: DateTime.now(),
        reason: reason,
      ),
    );
  }

  @override
  Future<void> unmuteUser(int roomId, String userId) async {
    await Future.delayed(const Duration(milliseconds: 20));
    _muted[roomId]?.removeWhere((m) => m.userId == userId);
  }

  @override
  Future<void> blockUser(String userId) async {
    await Future.delayed(const Duration(milliseconds: 20));
    _blocked.add(BlockedUser(
      userId: userId,
      blockedBy: 'host',
      blockedAt: DateTime.now(),
    ));
  }

  @override
  Future<void> unblockUser(String userId) async {
    await Future.delayed(const Duration(milliseconds: 20));
    _blocked.removeWhere((b) => b.userId == userId);
  }

  @override
  Future<List<MutedUser>> getMutedUsers(int roomId) async =>
      Future.delayed(const Duration(milliseconds: 20), () => _muted[roomId] ?? []);

  @override
  Future<List<BlockedUser>> getBlockedUsers() async =>
      Future.delayed(const Duration(milliseconds: 20), () => List.of(_blocked));

  @override
  Future<void> setChatMode(int roomId, ChatMode mode) async {
    await Future.delayed(const Duration(milliseconds: 20));
    _modes[roomId] = mode;
  }

  @override
  Future<ChatMode> getChatMode(int roomId) async =>
      Future.delayed(const Duration(milliseconds: 20), () => _modes[roomId] ?? ChatMode.normal);

  /// Simulate a new incoming comment from a random viewer.
  void simulateViewerComment(int roomId) {
    final rng = math.Random();
    final name = _mockNames[rng.nextInt(_mockNames.length)];
    final avatar = _mockAvatars[rng.nextInt(_mockAvatars.length)];
    final text = _mockMessages[rng.nextInt(_mockMessages.length)];
    final comment = LiveComment(
      id: 'mock-${_commentIdCounter++}',
      roomId: roomId,
      authorId: 'mock-user-${rng.nextInt(100)}',
      authorName: name,
      authorAvatar: avatar,
      authorRole: CommentAuthorRole.viewer,
      text: text,
      timestamp: DateTime.now(),
    );
    _comments.putIfAbsent(roomId, () => []).add(comment);
    _controllers[roomId]?.add(comment);
  }

  void dispose() {
    for (final ctrl in _controllers.values) {
      ctrl.close();
    }
  }
}

// ── Supabase implementation ────────────────────────────────────────────

/// Supabase-backed implementation of the live chat.
///
/// New comments stream over Realtime from `live_room_messages` inserts;
/// sending goes through the `send_live_message` RPC which enforces the room
/// gates (bans, slow mode, followers-only) server-side. Chat modes map onto
/// the room's `ChatMode` / `SlowModeEnabled` / `FollowersOnly` columns.
/// Mutes are stored as `live_room_bans` rows with `reason = 'muted'` (the
/// RPC already rejects banned senders); global blocks aren't supported by
/// the schema, so the per-room block flows through `LiveHostRepository`.
class SupabaseLiveCommentRepository implements LiveCommentRepository {
  SupabaseLiveCommentRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  String get _userId {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw StateError('LiveCommentRepository requires a signed-in user.');
    }
    return user.id;
  }

  Future<String?> _roomUuidByPublicId(int publicId) async {
    final row = await _client
        .from('live_audio_rooms')
        .select('"Id"')
        .eq('PublicId', publicId)
        .maybeSingle();
    return row?['Id'] as String?;
  }

  @override
  Stream<LiveComment> commentStream(int roomId) {
    final controller = StreamController<LiveComment>.broadcast();
    _setupCommentChannel(roomId, controller);
    return controller.stream;
  }

  /// Replays the most recent messages, then subscribes to `live_room_messages`
  /// inserts AND updates (for soft-delete propagation) for the room.
  Future<void> _setupCommentChannel(
    int roomId,
    StreamController<LiveComment> controller,
  ) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null || controller.isClosed) return;
    final recent = await _client
        .from('live_room_messages')
        .select('"Id","UserId","Message","MessageType","IsPinned","ReplyToId","CreatedAt","DeletedAt"')
        .eq('RoomId', uuid)
        .order('"CreatedAt"', ascending: false)
        .limit(20);
    for (final row in recent.reversed) {
      await _emitComment(roomId, uuid, controller, row);
    }
    if (controller.isClosed) return;
    final channel = _client
        .channel('live-comments:$roomId')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'live_room_messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'RoomId',
            value: uuid,
          ),
          callback: (payload) async {
            await _emitComment(roomId, uuid, controller, payload.newRecord);
          },
        )
        // UPDATE events handle soft-delete (DeletedAt changes) and pin changes.
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'live_room_messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'RoomId',
            value: uuid,
          ),
          callback: (payload) async {
            await _onCommentUpdated(roomId, uuid, controller, payload.newRecord);
          },
        )
        .subscribe();
    controller.onCancel = () {
      _client.removeChannel(channel);
    };
  }

  /// Handles UPDATE events — soft-deletes (DeletedAt != null) and
  /// pin state changes. Pin changes are broadcast so other clients
  /// (e.g. a second listener) see the pinned comment update.
  Future<void> _onCommentUpdated(
    int roomId,
    String roomUuid,
    StreamController<LiveComment> controller,
    Map<String, dynamic> record,
  ) async {
    if (!controller.hasListener || controller.isClosed) return;
    final deletedAt = record['DeletedAt'];
    if (deletedAt != null) {
      // Emit a sentinel comment with isLeave=true to signal deletion.
      controller.add(LiveComment(
        id: record['Id'] as String? ?? '',
        roomId: roomId,
        authorId: '',
        authorName: '',
        authorAvatar: '',
        authorRole: CommentAuthorRole.system,
        text: '',
        timestamp: DateTime.now(),
        isLeave: true, // Sentinel: signals deletion to the provider.
      ));
      return;
    }
    // Pin state change — re-emit the comment with updated pin flag so
    // other clients see the pin/unpin without requiring a room re-entry.
    final isPinned = record['IsPinned'] as bool? ?? false;
    final userId = record['UserId'] as String?;
    if (userId == null) return;
    try {
      final profile = await _client
          .from('profiles')
          .select('display_name,avatar_url')
          .eq('id', userId)
          .maybeSingle();
      final member = await _client
          .from('live_room_members')
          .select('"Role"')
          .eq('RoomId', roomUuid)
          .eq('UserId', userId)
          .isFilter('"LeftAt"', null)
          .limit(1)
          .maybeSingle();
      final role = member?['Role'] as String?;
      controller.add(LiveComment(
        id: record['Id'] as String? ?? '',
        roomId: roomId,
        authorId: userId,
        authorName: profile?['display_name'] as String? ?? 'Listener',
        authorAvatar: photoIdFromUrl(profile?['avatar_url'] as String? ?? ''),
        authorRole: switch (role) {
          'host' || 'co_host' => CommentAuthorRole.host,
          'moderator' => CommentAuthorRole.moderator,
          _ => CommentAuthorRole.viewer,
        },
        text: record['Message'] as String? ?? '',
        timestamp: dbDateTime(record['CreatedAt']) ?? DateTime.now(),
        isPinned: isPinned,
        replyToId: record['ReplyToId'] as String?,
      ));
    } catch (_) {
      // A failed lookup must never break the comment stream.
    }
  }

  Future<void> _emitComment(
    int roomId,
    String roomUuid,
    StreamController<LiveComment> controller,
    Map<String, dynamic> record,
  ) async {
    if (!controller.hasListener || controller.isClosed) return;
    final userId = record['UserId'] as String?;
    if (userId == null) return;
    try {
      // `profiles` is public-read; `users` RLS is owner-only.
      final profile = await _client
          .from('profiles')
          .select('display_name,avatar_url')
          .eq('id', userId)
          .maybeSingle();
      final member = await _client
          .from('live_room_members')
          .select('"Role"')
          .eq('RoomId', roomUuid)
          .eq('UserId', userId)
          .isFilter('"LeftAt"', null)
          .order('"JoinedAt"', ascending: false)
          .limit(1)
          .maybeSingle();
      final role = member?['Role'] as String?;
      final type = record['MessageType'] as String? ?? 'chat';
      final replyToId = record['ReplyToId'] as String?;
      String? replyToName;
      if (replyToId != null) {
        // Resolve the parent message author's name from the database.
        final parentMsg = await _client
            .from('live_room_messages')
            .select('"UserId"')
            .eq('"Id"', replyToId)
            .maybeSingle();
        if (parentMsg != null) {
          final parentUserId = parentMsg['UserId'] as String?;
          if (parentUserId != null) {
            final parentProfile = await _client
                .from('profiles')
                .select('display_name')
                .eq('id', parentUserId)
                .maybeSingle();
            replyToName = parentProfile?['display_name'] as String?;
          }
        }
      }
      controller.add(LiveComment(
        id: record['Id'] as String? ?? '',
        roomId: roomId,
        authorId: userId,
        authorName: profile?['display_name'] as String? ?? 'Listener',
        authorAvatar: photoIdFromUrl(profile?['avatar_url'] as String? ?? ''),
        authorRole: switch (role) {
          'host' || 'co_host' => CommentAuthorRole.host,
          'moderator' => CommentAuthorRole.moderator,
          _ => CommentAuthorRole.viewer,
        },
        text: record['Message'] as String? ?? '',
        timestamp: dbDateTime(record['CreatedAt']) ?? DateTime.now(),
        isPinned: record['IsPinned'] as bool? ?? false,
        isJoin: type == 'join',
        isSystem: type == 'system',
        isGift: type == 'gift',
        isHighlighted: type == 'highlight',
        replyToId: replyToId,
        replyToName: replyToName,
      ));
    } catch (error) {
      // A single failed lookup (e.g. missing profile) must never break the
      // comment stream for the whole room.
      debugPrint('Live comment enrich failed: $error');
    }
  }

  @override
  Future<void> sendComment(int roomId, LiveComment comment) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null) return;
    // Resolve reply parent UUID if the comment is a reply.
    String? replyToUuid;
    if (comment.replyToId != null && comment.replyToId!.isNotEmpty) {
      replyToUuid = comment.replyToId;
    }
    // The RPC enforces bans / slow mode / followers-only / reply validation
    // and inserts the row; Realtime then delivers it back through
    // [commentStream].
    await _client.rpc('send_live_message', params: {
      'p_room_id': uuid,
      'p_message': comment.text,
      'p_message_type': 'chat',
      if (replyToUuid case final rid?) 'p_reply_to_id': rid,
    });
  }

  @override
  Future<void> setPinned(int roomId, String commentId, bool pinned) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null) return;
    await _client
        .from('live_room_messages')
        .update({'IsPinned': pinned})
        .eq('"Id"', commentId);
    await _client
        .from('live_audio_rooms')
        .update({'PinnedMessageId': pinned ? commentId : null})
        .eq('"Id"', uuid);
  }

  @override
  Future<void> deleteComment(int roomId, String commentId) async {
    // Soft delete: RLS reads already filter `DeletedAt IS NULL`, and the
    // realtime publication won't rebroadcast the row once deleted.
    await _client.from('live_room_messages').update({
      'DeletedAt': DateTime.now().toUtc(),
    }).eq('"Id"', commentId);
  }

  @override
  Future<void> muteUser(int roomId, String userId, {String? reason}) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null) return;
    await _client.from('live_room_bans').upsert({
      'room_id': uuid,
      'user_id': userId,
      'reason': reason ?? 'muted',
    }, ignoreDuplicates: true);
  }

  @override
  Future<void> unmuteUser(int roomId, String userId) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null) return;
    await _client
        .from('live_room_bans')
        .delete()
        .eq('room_id', uuid)
        .eq('user_id', userId)
        .eq('reason', 'muted');
  }

  @override
  Future<void> blockUser(String userId) async {
    // Global blocks aren't in the schema — per-room blocking is handled by
    // `LiveHostRepository.blockUser(roomId, userId)`.
  }

  @override
  Future<void> unblockUser(String userId) async {}

  @override
  Future<List<MutedUser>> getMutedUsers(int roomId) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null) return const [];
    final rows = await _client
        .from('live_room_bans')
        .select('user_id,reason,created_at')
        .eq('room_id', uuid)
        .eq('reason', 'muted');
    return rows.map((r) {
      return MutedUser(
        userId: r['user_id'] as String,
        mutedBy: _userId,
        mutedAt: dbDateTime(r['created_at']) ?? DateTime.now(),
        reason: r['reason'] as String?,
      );
    }).toList();
  }

  @override
  Future<List<BlockedUser>> getBlockedUsers() async => const [];

  @override
  Future<void> setChatMode(int roomId, ChatMode mode) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null) return;
    await _client.from('live_audio_rooms').update({
      'ChatMode': mode.name,
      'SlowModeEnabled': mode == ChatMode.slow,
      'FollowersOnly': mode == ChatMode.followersOnly,
    }).eq('"Id"', uuid);
  }

  @override
  Future<ChatMode> getChatMode(int roomId) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null) return ChatMode.normal;
    final row = await _client
        .from('live_audio_rooms')
        .select('"ChatMode"')
        .eq('"Id"', uuid)
        .maybeSingle();
    final value = row?['ChatMode'] as String?;
    return ChatMode.values.firstWhere(
      (m) => m.name == value,
      orElse: () => ChatMode.normal,
    );
  }
}

// ── Riverpod providers ────────────────────────────────────────────────

final liveCommentRepositoryProvider = Provider<LiveCommentRepository>((ref) {
  final client = SupabaseConfig.tryResolveClient();
  if (client != null) {
    return SupabaseLiveCommentRepository(client: client);
  }
  return MockLiveCommentRepository();
});

/// Stream of comments for a specific room.
final roomCommentStreamProvider = StreamProvider.family<LiveComment, int>((ref, roomId) {
  final repo = ref.watch(liveCommentRepositoryProvider);
  return repo.commentStream(roomId);
});