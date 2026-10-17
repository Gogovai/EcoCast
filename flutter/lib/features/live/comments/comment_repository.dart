import 'dart:async';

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

  /// Resume a room feed after [after]. Implementations may use the room's
  /// current membership start time when no cursor is available.
  Stream<LiveComment> resumeCommentStream(int roomId, {DateTime? after}) =>
      commentStream(roomId);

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
  Stream<LiveComment> commentStream(int roomId) => _createCommentStream(roomId);

  @override
  Stream<LiveComment> resumeCommentStream(int roomId, {DateTime? after}) =>
      _createCommentStream(roomId, after: after);

  Stream<LiveComment> _createCommentStream(int roomId, {DateTime? after}) {
    final controller = StreamController<LiveComment>.broadcast();
    _setupCommentChannel(roomId, controller, after: after);
    return controller.stream;
  }

  Future<DateTime> _membershipStart(String roomUuid) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return DateTime.now().toUtc();
    final member = await _client
        .from('live_room_members')
        .select('"JoinedAt"')
        .eq('RoomId', roomUuid)
        .eq('UserId', userId)
        .isFilter('"LeftAt"', null)
        .order('"JoinedAt"', ascending: false)
        .limit(1)
        .maybeSingle();
    return dbDateTime(member?['JoinedAt']) ?? DateTime.now().toUtc();
  }

  /// Subscribes before replaying this listener's room history so inserts
  /// cannot be lost while the history query is in flight. A resumed feed uses
  /// its last comment timestamp; a new feed starts at active membership time.
  Future<void> _setupCommentChannel(
    int roomId,
    StreamController<LiveComment> controller, {
    DateTime? after,
  }) async {
    RealtimeChannel? channel;
    var cancelled = false;
    final subscribed = Completer<void>();
    controller.onCancel = () async {
      cancelled = true;
      if (!subscribed.isCompleted) subscribed.complete();
      final activeChannel = channel;
      if (activeChannel != null) await _client.removeChannel(activeChannel);
    };

    try {
      final uuid = await _roomUuidByPublicId(roomId);
      if (uuid == null || cancelled || controller.isClosed) return;

      channel = _client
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
              await _onCommentUpdated(
                roomId,
                uuid,
                controller,
                payload.newRecord,
              );
            },
          );
      channel.subscribe((status, error) {
        if (status == RealtimeSubscribeStatus.subscribed) {
          if (!subscribed.isCompleted) subscribed.complete();
          return;
        }
        if (cancelled || controller.isClosed) return;
        if (status == RealtimeSubscribeStatus.channelError ||
            status == RealtimeSubscribeStatus.timedOut ||
            status == RealtimeSubscribeStatus.closed) {
          final failure =
              error ?? StateError('Live comment Realtime channel $status.');
          if (!subscribed.isCompleted) {
            subscribed.completeError(failure);
          } else {
            controller.addError(failure);
          }
        }
      });

      await subscribed.future.timeout(const Duration(seconds: 15));
      if (cancelled || controller.isClosed) return;

      final start = after ?? await _membershipStart(uuid);
      const pageSize = 200;
      var offset = 0;
      while (!cancelled && !controller.isClosed) {
        final page = await _client
            .from('live_room_messages')
            .select(
              '"Id","UserId","Message","MessageType","IsPinned","ReplyToId","CreatedAt","DeletedAt"',
            )
            .eq('RoomId', uuid)
            .gte('"CreatedAt"', start.toUtc().toIso8601String())
            .order('"CreatedAt"', ascending: true)
            .range(offset, offset + pageSize - 1);
        for (final row in page) {
          await _emitComment(roomId, uuid, controller, row);
        }
        if (page.length < pageSize) break;
        offset += pageSize;
      }
    } catch (error, stackTrace) {
      final activeChannel = channel;
      if (activeChannel != null) await _client.removeChannel(activeChannel);
      if (!cancelled && !controller.isClosed) {
        controller.addError(error, stackTrace);
      }
    }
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
      controller.add(
        LiveComment(
          id: record['Id'] as String? ?? '',
          roomId: roomId,
          authorId: '',
          authorName: '',
          authorAvatar: '',
          authorRole: CommentAuthorRole.system,
          text: '',
          timestamp: DateTime.now(),
          isLeave: true, // Sentinel: signals deletion to the provider.
        ),
      );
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
      controller.add(
        LiveComment(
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
        ),
      );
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
      controller.add(
        LiveComment(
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
        ),
      );
    } catch (error) {
      // A single failed lookup (e.g. missing profile) must never break the
      // comment stream for the whole room.
      debugPrint('Live comment enrich failed: $error');
    }
  }

  @override
  Future<void> sendComment(int roomId, LiveComment comment) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null) {
      throw LiveSendException('room_not_found');
    }
    // Resolve reply parent UUID if the comment is a reply.
    // Only pass real UUIDs — local IDs (e.g. 'local-...') would crash the
    // UUID cast inside the RPC.
    String? replyToUuid;
    if (comment.replyToId != null &&
        comment.replyToId!.isNotEmpty &&
        !comment.replyToId!.startsWith('local-')) {
      replyToUuid = comment.replyToId;
    }
    // The RPC enforces bans / slow mode / followers-only / reply validation
    // and inserts the row; Realtime then delivers it back through
    // [commentStream].
    final result = await _client.rpc(
      'send_live_message',
      params: {
        'p_room_id': uuid,
        'p_message': comment.text,
        'p_message_type': 'chat',
        'p_reply_to_id': ?replyToUuid,
      },
    );
    // Some deployed RPC versions return {ok: true}, while older versions
    // return a scalar or null after a successful insert. Only an explicit
    // `{ok: false}` is a server rejection; do not turn a successful comment
    // into a client-side error because of the response shape.
    if (result is Map && result['ok'] == false) {
      final reason = result['reason'] as String? ?? 'unknown';
      debugPrint('[comment] send_live_message rejected: $reason');
      throw LiveSendException(reason);
    }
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
    await _client
        .from('live_room_messages')
        .update({'DeletedAt': DateTime.now().toUtc()})
        .eq('"Id"', commentId);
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
    await _client
        .from('live_audio_rooms')
        .update({
          'ChatMode': mode.name,
          'SlowModeEnabled': mode == ChatMode.slow,
          'FollowersOnly': mode == ChatMode.followersOnly,
        })
        .eq('"Id"', uuid);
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
  if (client == null) {
    throw StateError(
      'LiveCommentRepository requires Supabase. Ensure Supabase.init() completed.',
    );
  }
  return SupabaseLiveCommentRepository(client: client);
});

/// Stream of comments for a specific room.
final roomCommentStreamProvider = StreamProvider.family<LiveComment, int>((
  ref,
  roomId,
) {
  final repo = ref.watch(liveCommentRepositoryProvider);
  return repo.commentStream(roomId);
});

/// Exception thrown when the send_live_message RPC returns an error reason.
class LiveSendException implements Exception {
  const LiveSendException(this.reason);
  final String reason;

  String get message => switch (reason) {
    'not_authenticated' => 'You must be logged in to send messages.',
    'empty_message' => 'Message cannot be empty.',
    'message_too_long' => 'Message exceeds the 2000 character limit.',
    'room_not_found' => 'This live room no longer exists.',
    'not_live' => 'The live room is no longer active.',
    'not_member' => 'You must join the room before sending messages.',
    'banned' => 'You have been banned from this room.',
    'muted' => 'The host has muted you in this room.',
    'chat_muted' => 'Chat is muted by the host.',
    'slow_mode' =>
      'Slow mode is active. Please wait before sending another message.',
    'chat_restricted' => 'You cannot send messages in this chat mode.',
    'followers_only' =>
      'This room is followers-only. Follow the host to send messages.',
    'subscribers_only' => 'This room is subscribers-only. Subscribe to the creator to send messages.',
    'reply_cross_room' => 'The message you are replying to was not found.',
    _ => 'Could not send: $reason',
  };

  @override
  String toString() => 'LiveSendException($reason): $message';
}
