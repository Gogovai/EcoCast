import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config/supabase_config.dart';
import '../core/utils/db_parse.dart';

/// Ã¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢Â
/// Super Chats Ã¢â‚¬â€ paid, highlighted messages pinned above the live chat feed
/// for a duration proportional to the amount sent (Podbean Ã‚Â§9).
///
/// Backed by the `super_chats` table (see the podbean_feature_parity
/// migration); `room_id` references `live_audio_rooms("PublicId")`, i.e. the
/// same public integer id the chat feed uses.
/// Ã¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢Â

class SuperChat {
  const SuperChat({
    required this.id,
    required this.roomId,
    required this.userId,
    required this.userName,
    required this.userAvatar,
    required this.message,
    required this.amount,
    required this.durationSeconds,
    required this.createdAt,
  });

  final String id;
  final int roomId;
  final String userId;
  final String userName;
  final String userAvatar;
  final String message;

  /// Amount paid, in coins.
  final int amount;

  /// How long the message stays pinned above the feed.
  final int durationSeconds;
  final DateTime createdAt;

  /// How long is left before this super chat scrolls away.
  Duration get remaining {
    final elapsed = DateTime.now().difference(createdAt);
    final left = Duration(seconds: durationSeconds) - elapsed;
    return left.isNegative ? Duration.zero : left;
  }
}

abstract class SuperChatRepository {
  /// Stream of new super chats for a room.
  Stream<SuperChat> stream(int roomId);

  /// Most recent super chats (newest last), used to seed the banner queue.
  Future<List<SuperChat>> recent(int roomId, {int limit = 20});

  /// Sends a super chat. [amount] is charged server-side against the wallet.
  Future<void> send({
    required int roomId,
    required String message,
    required int amount,
    required String userName,
    required String userAvatar,
  });
}

/// Thrown when a super chat is rejected (e.g. insufficient coins).
class SuperChatException implements Exception {
  const SuperChatException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Pinned duration tiers Ã¢â‚¬â€ bigger amounts stay up longer (Podbean behaviour).
int superChatDurationFor(int amount) {
  if (amount >= 500) return 300;
  if (amount >= 200) return 120;
  if (amount >= 100) return 60;
  return 30;
}

// Ã¢â€â‚¬Ã¢â€â‚¬ Supabase implementation Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

class SupabaseSuperChatRepository implements SuperChatRepository {
  SupabaseSuperChatRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  @override
  Stream<SuperChat> stream(int roomId) {
    final controller = StreamController<SuperChat>.broadcast();
    late final RealtimeChannel channel;
    channel = _client
        .channel('super-chats:$roomId')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'super_chats',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'room_id',
            value: roomId,
          ),
          callback: (payload) async {
            if (controller.isClosed) return;
            final chat = await _fromRow(payload.newRecord);
            if (!controller.isClosed) controller.add(chat);
          },
        )
        .subscribe();
    controller.onCancel = () => _client.removeChannel(channel);
    return controller.stream;
  }

  @override
  Future<List<SuperChat>> recent(int roomId, {int limit = 20}) async {
    try {
      final rows = await _client
          .from('super_chats')
          .select()
          .eq('room_id', roomId)
          .order('created_at')
          .limit(limit);
      final chats = <SuperChat>[];
      for (final row in rows) {
        chats.add(await _fromRow(row));
      }
      return chats;
    } catch (e) {
      debugPrint('[superchat] recent failed: $e');
      return const [];
    }
  }

  @override
  Future<void> send({
    required int roomId,
    required String message,
    required int amount,
    required String userName,
    required String userAvatar,
  }) async {
    final user = _client.auth.currentUser;
    if (user == null) throw StateError('Sign in to send a super chat.');
    // The RPC debits the wallet atomically and credits the host; never insert
    // the row directly, or the message would be free.
    final result = await _client.rpc('send_super_chat', params: {
      'p_room_id': roomId,
      'p_message': message.trim(),
      'p_amount': amount,
    });
    if (result is Map && result['ok'] == true) return;
    throw SuperChatException(_reasonMessage(result is Map ? result['reason'] : null));
  }

  static String _reasonMessage(Object? reason) {
    switch (reason) {
      case 'insufficient_coins':
        return 'Not enough coins. Top up to send a super chat.';
      case 'rate_limit':
        return 'You are sending super chats too quickly. Try again shortly.';
      case 'room_missing':
        return 'This live room has ended.';
      case 'empty_message':
        return 'Add a message to your super chat.';
      case 'invalid_amount':
        return 'Choose a valid amount.';
      default:
        return 'Could not send the super chat. Please try again.';
    }
  }

  Future<SuperChat> _fromRow(Map<String, dynamic> row) async {
    final userId = row['user_id'] as String? ?? '';
    var name = 'Listener';
    var avatar = '';
    if (userId.isNotEmpty) {
      try {
        final profile = await _client
            .from('profiles')
            .select('display_name,username,avatar_url')
            .eq('id', userId)
            .maybeSingle();
        name = (profile?['display_name'] as String?) ??
            (profile?['username'] as String?) ??
            'Listener';
        avatar = profile?['avatar_url'] as String? ?? '';
      } catch (_) {
        // Profile lookup is best-effort Ã¢â‚¬â€ never block the message.
      }
    }
    return SuperChat(
      id: '${row['id']}',
      roomId: (row['room_id'] as num?)?.toInt() ?? 0,
      userId: userId,
      userName: name,
      userAvatar: avatar,
      message: row['message'] as String? ?? '',
      amount: (row['amount'] as num?)?.toInt() ?? 0,
      durationSeconds: (row['duration_seconds'] as num?)?.toInt() ?? 30,
      createdAt: dbDateTime(row['created_at']) ?? DateTime.now(),
    );
  }
}

final superChatRepositoryProvider = Provider<SuperChatRepository>((ref) {
  final client = SupabaseConfig.tryResolveClient();
  if (client != null) return SupabaseSuperChatRepository(client: client);
  if (!SupabaseConfig.isConfigured) throw StateError('Supabase is not configured. Build with production credentials.');
  throw StateError('Supabase is configured but unavailable for super chats.');
});

/// Streaming list of super chats shown above the room feed.
final superChatsProvider =
    StreamProvider.family<List<SuperChat>, int>((ref, roomId) {
  final repo = ref.watch(superChatRepositoryProvider);
  final controller = StreamController<List<SuperChat>>();
  final current = <SuperChat>[];
  var seeded = false;
  // Realtime inserts may arrive before the initial history query finishes.
  // Buffer rather than silently discarding paid messages during subscription.
  final pending = <SuperChat>[];

  Future<void> seed() async {
    final history = await repo.recent(roomId);
    if (controller.isClosed) return;
    current
      ..clear()
      ..addAll(history);
    final known = current.map((chat) => chat.id).toSet();
    for (final chat in pending) {
      if (known.add(chat.id)) current.add(chat);
    }
    pending.clear();
    current.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    if (current.length > 50) current.removeRange(0, current.length - 50);
    seeded = true;
    controller.add(List.of(current));
  }

  seed();
  final sub = repo.stream(roomId).listen((chat) {
    // Ignore anything that arrives before the history is seeded so the feed
    // never renders a duplicate or an out-of-order message.
    if (!seeded) {
      pending.add(chat);
      return;
    }
    if (current.any((existing) => existing.id == chat.id)) return;
    current.add(chat);
    if (current.length > 50) current.removeAt(0);
    if (!controller.isClosed) controller.add(List.of(current));
  });

  ref.onDispose(() {
    sub.cancel();
    controller.close();
  });
  return controller.stream;
});
