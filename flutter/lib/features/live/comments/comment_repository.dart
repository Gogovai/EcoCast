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

/// Optional receipt support for backends returning the persisted message ID.
/// Legacy/demo repositories can continue using the original send interface.
abstract interface class LiveCommentReceiptRepository {
  Future<String?> sendCommentWithReceipt(int roomId, LiveComment comment);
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
class SupabaseLiveCommentRepository
    implements LiveCommentRepository, LiveCommentReceiptRepository {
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
    late final StreamController<LiveComment> controller;
    RealtimeChannel? channel;
    var cancelled = false;
    final ready = Completer<bool>();
    bool isActive() => !cancelled && !controller.isClosed;

    // Install ownership and cancellation before the first asynchronous lookup.
    // Creating a feed without listening does not create a Realtime channel.
    controller = StreamController<LiveComment>(
      onListen: () async {
        try {
          await _setupCommentChannel(
            roomId,
            controller,
            after: after,
            isActive: isActive,
            attachChannel: (value) => channel = value,
            ready: ready,
          );
        } catch (error, stack) {
          if (isActive()) controller.addError(error, stack);
        }
      },
      onCancel: () async {
        cancelled = true;
        if (!ready.isCompleted) ready.complete(false);
        final ownedChannel = channel;
        if (ownedChannel != null) await _client.removeChannel(ownedChannel);
      },
    );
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

  /// Subscribe before replaying history. Changes received during the replay
  /// are applied last, so a slower history lookup cannot resurrect a deleted
  /// message or overwrite a newer pin update.
  Future<void> _setupCommentChannel(
    int roomId,
    StreamController<LiveComment> controller, {
    DateTime? after,
    required bool Function() isActive,
    required void Function(RealtimeChannel) attachChannel,
    required Completer<bool> ready,
  }) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null || !isActive()) return;
    var replaying = true;
    final buffered = <Map<String, dynamic>>[];
    // Enrichment must preserve event order; a delayed profile response must
    // never re-add a message after its delete has already been delivered.
    Future<void> delivery = Future<void>.value();
    void enqueue(Map<String, dynamic> record) {
      if (!isActive()) return;
      delivery = delivery.then((_) async {
        if (isActive()) await _emitComment(roomId, uuid, controller, record);
      });
    }

    final channel = _client.channel(
      'live-comments:$roomId:${DateTime.now().microsecondsSinceEpoch}',
    );
    attachChannel(channel);
    channel
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'live_room_messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'RoomId',
            value: uuid,
          ),
          callback: (payload) {
            if (!isActive()) return;
            final record = payload.eventType == PostgresChangeEvent.delete
                ? {
                    ...payload.oldRecord,
                    'DeletedAt': DateTime.now().toIso8601String(),
                  }
                : payload.newRecord;
            if (replaying) {
              buffered.add(record);
            } else {
              enqueue(record);
            }
          },
        )
        .subscribe((status, error) {
          if (!ready.isCompleted &&
              status == RealtimeSubscribeStatus.subscribed) {
            ready.complete(true);
          } else if (!ready.isCompleted &&
              (status == RealtimeSubscribeStatus.channelError ||
                  status == RealtimeSubscribeStatus.timedOut ||
                  status == RealtimeSubscribeStatus.closed)) {
            ready.completeError(
              error ?? StateError('Could not connect to live comments.'),
            );
          }
        });

    final subscribed = await ready.future.timeout(const Duration(seconds: 15));
    if (!subscribed || !isActive()) return;
    final start = after ?? await _membershipStart(uuid);
    if (!isActive()) return;
    const pageSize = 200;
    var offset = 0;
    while (isActive()) {
      final page = await _client
          .from('live_room_messages')
          .select(
            '"Id","UserId","Message","MessageType","IsPinned","ReplyToId","CreatedAt","DeletedAt"',
          )
          .eq('RoomId', uuid)
          .or(
            'CreatedAt.gte.${start.toUtc().toIso8601String()},UpdatedAt.gte.${start.toUtc().toIso8601String()}',
          )
          .order('"CreatedAt"', ascending: true)
          .order('"Id"', ascending: true)
          .range(offset, offset + pageSize - 1);
      if (!isActive()) return;
      for (final row in page) {
        if (!isActive()) return;
        await _emitComment(roomId, uuid, controller, row);
      }
      if (page.length < pageSize) break;
      offset += pageSize;
    }
    if (!isActive()) return;
    replaying = false;
    for (final record in buffered) {
      enqueue(record);
    }
  }

  Future<void> _emitComment(
    int roomId,
    String roomUuid,
    StreamController<LiveComment> controller,
    Map<String, dynamic> record,
  ) async {
    if (!controller.hasListener || controller.isClosed) return;
    if (record['DeletedAt'] != null) {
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
          isLeave: true,
        ),
      );
      return;
    }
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
      if (!controller.hasListener || controller.isClosed) return;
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
      // comment stream or hide the message itself. Enrichment can recover on
      // the next update; the persisted text must still reach the room.
      debugPrint('Live comment enrich failed: $error');
      if (!controller.hasListener || controller.isClosed) return;
      final type = record['MessageType'] as String? ?? 'chat';
      controller.add(
        LiveComment(
          id: record['Id'] as String? ?? '',
          roomId: roomId,
          authorId: userId,
          authorName: 'Listener',
          authorAvatar: '',
          authorRole: CommentAuthorRole.viewer,
          text: record['Message'] as String? ?? '',
          timestamp: dbDateTime(record['CreatedAt']) ?? DateTime.now(),
          isPinned: record['IsPinned'] as bool? ?? false,
          isJoin: type == 'join',
          isSystem: type == 'system',
          isGift: type == 'gift',
          isHighlighted: type == 'highlight',
          replyToId: record['ReplyToId'] as String?,
        ),
      );
    }
  }

  @override
  Future<void> sendComment(int roomId, LiveComment comment) async {
    await sendCommentWithReceipt(roomId, comment);
  }

  @override
  Future<String?> sendCommentWithReceipt(
    int roomId,
    LiveComment comment,
  ) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null) {
      throw LiveSendException('room_not_found');
    }
    if (comment.replyToId != null &&
        (comment.replyToId!.isEmpty ||
            comment.replyToId!.startsWith('local-'))) {
      throw const LiveSendException('reply_pending');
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
    return result is Map ? result['message_id'] as String? : null;
  }

  Future<void> _moderate(int roomId, String commentId, String action) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null) throw const LiveSendException('room_not_found');
    final result = await _client.rpc(
      'moderate_live_message',
      params: {
        'p_room_id': uuid,
        'p_message_id': commentId,
        'p_action': action,
      },
    );
    if (result is! Map || result['ok'] != true) {
      throw LiveSendException(
        result is Map
            ? result['reason'] as String? ?? 'not_allowed'
            : 'not_allowed',
      );
    }
  }

  @override
  Future<void> setPinned(int roomId, String commentId, bool pinned) =>
      _moderate(roomId, commentId, pinned ? 'pin' : 'unpin');

  @override
  Future<void> deleteComment(int roomId, String commentId) =>
      _moderate(roomId, commentId, 'delete');

  Future<void> _setMuted(int roomId, String userId, bool muted) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null) throw const LiveSendException('room_not_found');
    final result = await _client.rpc(
      'set_live_comment_mute',
      params: {'p_room_id': uuid, 'p_user_id': userId, 'p_muted': muted},
    );
    if (result is! Map || result['ok'] != true) {
      throw LiveSendException(
        result is Map
            ? result['reason'] as String? ?? 'not_allowed'
            : 'not_allowed',
      );
    }
  }

  @override
  Future<void> muteUser(int roomId, String userId, {String? reason}) =>
      _setMuted(roomId, userId, true);

  @override
  Future<void> unmuteUser(int roomId, String userId) =>
      _setMuted(roomId, userId, false);

  @override
  Future<void> blockUser(String userId) async {
    throw UnsupportedError(
      'Use the room moderation controls to block a listener.',
    );
  }

  @override
  Future<void> unblockUser(String userId) async {
    throw UnsupportedError(
      'Use the room moderation controls to unblock a listener.',
    );
  }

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
    if (uuid == null) throw const LiveSendException('room_not_found');
    final updated = await _client
        .from('live_audio_rooms')
        .update({
          'ChatMode': mode.name,
          'SlowModeEnabled': mode == ChatMode.slow,
          'FollowersOnly': mode == ChatMode.followersOnly,
        })
        .eq('"Id"', uuid)
        .select('"Id"');
    if (updated.isEmpty) throw const LiveSendException('not_allowed');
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
    'room_changed' =>
      'The room changed. Send your message in the current room.',
    'send_in_progress' => 'Your previous comment is still sending.',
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
    'reply_pending' => 'Wait for the comment to send before replying.',
    'not_allowed' => 'You do not have permission to change this comment.',
    'comment_deleted' => 'This comment has been deleted.',
    'comment_not_found' => 'This comment is no longer available.',
    _ =>
      reason.contains(' ')
          ? reason
          : 'Could not send your comment. Please try again.',
  };

  @override
  String toString() => 'LiveSendException($reason): $message';
}
