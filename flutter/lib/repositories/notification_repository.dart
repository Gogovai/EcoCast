import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config/supabase_config.dart';
import '../core/utils/db_parse.dart';
import '../features/notifications/notifications_data.dart';

/// A realtime change to the current user's notifications.
enum NotificationEventType { inserted, updated, deleted }

class NotificationEvent {
  const NotificationEvent(this.type, this.notification);

  final NotificationEventType type;
  final AppNotification notification;
}

/// Abstract interface for notification data.
abstract class NotificationRepository {
  /// Page of notifications (newest first), optionally filtered by channel
  /// and/or unread-only. [offset] + [limit] drive infinite pagination.
  Future<List<AppNotification>> getNotifications({
    int limit = 50,
    int offset = 0,
    NotifChannel? channel,
    bool unreadOnly = false,
  });

  /// Backend text search over the owner's notifications (paged).
  Future<List<AppNotification>> searchNotifications(
    String query, {
    int limit = 50,
    int offset = 0,
  });

  /// Unread (non-archived) count — drives the app badge.
  Future<int> getUnreadCount();

  Future<void> markRead(int id);
  Future<void> markAllRead();
  Future<void> markArchived(int id);
  Future<void> restore(int id);
  Future<void> delete(int id);
  Future<void> deleteAll();

  /// Batch operation for selection mode: 'read' | 'archive' | 'restore' |
  /// 'delete' over a set of ids in one round trip.
  Future<void> bulkAction(List<int> ids, String action);

  /// Live stream of insert / update / delete on the owner's notifications.
  Stream<NotificationEvent> onNotificationsChanged();

  /// Register (or refresh) the device push token for this user.
  Future<void> registerPushToken(String token, {String platform = 'android'});

  Future<void> unregisterPushToken(String token);
}

// ── Mock implementation ────────────────────────────────────────────────

/// In-memory implementation backed by [mockNotifications]. Mutable — tests
/// and demo mode can seed/assert against the live list.
class MockNotificationRepository implements NotificationRepository {
  MockNotificationRepository({List<AppNotification>? seed})
      : _items = List.of(seed ?? mockNotifications);

  final List<AppNotification> _items;
  final StreamController<NotificationEvent> _events =
      StreamController<NotificationEvent>.broadcast();

  @override
  Future<List<AppNotification>> getNotifications({
    int limit = 50,
    int offset = 0,
    NotifChannel? channel,
    bool unreadOnly = false,
  }) async {
    await Future.delayed(const Duration(milliseconds: 30));
    final filtered = _items.where((n) {
      if (n.isArchived) return false;
      if (channel != null && n.channel != channel) return false;
      if (unreadOnly && n.read) return false;
      return true;
    }).toList()
      ..sort((a, b) => (b.createdAt?.millisecondsSinceEpoch ?? b.id)
          .compareTo(a.createdAt?.millisecondsSinceEpoch ?? a.id));
    return filtered.skip(offset).take(limit).toList();
  }

  @override
  Future<List<AppNotification>> searchNotifications(
    String query, {
    int limit = 50,
    int offset = 0,
  }) async {
    await Future.delayed(const Duration(milliseconds: 20));
    final q = query.trim().toLowerCase();
    final matches = _items.where((n) =>
        !n.isArchived &&
        (n.text.toLowerCase().contains(q) ||
            n.title.toLowerCase().contains(q)));
    return matches.skip(offset).take(limit).toList();
  }

  @override
  Future<int> getUnreadCount() async {
    await Future.delayed(const Duration(milliseconds: 10));
    return _items.where((n) => !n.read && !n.isArchived).length;
  }

  @override
  Future<void> markRead(int id) async {
    await Future.delayed(const Duration(milliseconds: 5));
    final i = _items.indexWhere((n) => n.id == id);
    if (i == -1 || _items[i].read) return;
    _items[i] = _items[i].copyWith(read: true, readAt: DateTime.now());
    _emit(NotificationEventType.updated, _items[i]);
  }

  @override
  Future<void> markAllRead() async {
    await Future.delayed(const Duration(milliseconds: 15));
    for (var i = 0; i < _items.length; i++) {
      if (!_items[i].read) {
        _items[i] = _items[i].copyWith(read: true, readAt: DateTime.now());
        _emit(NotificationEventType.updated, _items[i]);
      }
    }
  }

  @override
  Future<void> markArchived(int id) async {
    await Future.delayed(const Duration(milliseconds: 5));
    final i = _items.indexWhere((n) => n.id == id);
    if (i == -1 || _items[i].isArchived) return;
    _items[i] = _items[i].copyWith(isArchived: true);
    _emit(NotificationEventType.updated, _items[i]);
  }

  @override
  Future<void> restore(int id) async {
    await Future.delayed(const Duration(milliseconds: 5));
    final i = _items.indexWhere((n) => n.id == id);
    if (i == -1 || !_items[i].isArchived) return;
    _items[i] = _items[i].copyWith(isArchived: false);
    _emit(NotificationEventType.updated, _items[i]);
  }

  @override
  Future<void> delete(int id) async {
    await Future.delayed(const Duration(milliseconds: 5));
    final removed = _items.where((n) => n.id == id).toList();
    _items.removeWhere((n) => n.id == id);
    for (final n in removed) {
      _emit(NotificationEventType.deleted, n);
    }
  }

  @override
  Future<void> deleteAll() async {
    await Future.delayed(const Duration(milliseconds: 15));
    final removed = List<AppNotification>.of(_items);
    _items.clear();
    for (final n in removed) {
      _emit(NotificationEventType.deleted, n);
    }
  }

  @override
  Future<void> bulkAction(List<int> ids, String action) async {
    await Future.delayed(const Duration(milliseconds: 10));
    for (final id in ids) {
      switch (action) {
        case 'read':
          await markRead(id);
        case 'archive':
          await markArchived(id);
        case 'restore':
          await restore(id);
        case 'delete':
          await delete(id);
      }
    }
  }

  @override
  Stream<NotificationEvent> onNotificationsChanged() => _events.stream;

  @override
  Future<void> registerPushToken(String token,
      {String platform = 'android'}) async {
    await Future.delayed(const Duration(milliseconds: 5));
  }

  @override
  Future<void> unregisterPushToken(String token) async {
    await Future.delayed(const Duration(milliseconds: 5));
  }

  void _emit(NotificationEventType type, AppNotification n) {
    if (!_events.isClosed) _events.add(NotificationEvent(type, n));
  }

  void dispose() {
    _events.close();
  }
}

// ── Supabase implementation ────────────────────────────────────────────

/// Supabase-backed implementation reading from the `notifications` table
/// (private to the signed-in auth user). Mutations go through the Sprint 11
/// owner-scoped RPCs; inserts/updates/deletes arrive via Realtime.
class SupabaseNotificationRepository implements NotificationRepository {
  SupabaseNotificationRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  String get _userId {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw StateError('NotificationRepository requires a signed-in user.');
    }
    return user.id;
  }

  /// Relative display time ("2m", "1h", "Yesterday", …).
  static String _timeFrom(DateTime? createdAt) {
    if (createdAt == null) return '';
    final diff = DateTime.now().difference(createdAt);
    if (diff.inMinutes < 1) return 'now';
    if (diff.inHours < 1) return '${diff.inMinutes}m';
    if (diff.inDays < 1) return '${diff.inHours}h';
    if (diff.inDays == 1) return 'Yesterday';
    if (diff.inDays < 7) return '${diff.inDays}d';
    if (diff.inDays < 30) return '${diff.inDays ~/ 7}w';
    return '${diff.inDays ~/ 30}mo';
  }

  static NotifGroup _groupFrom(DateTime? createdAt) {
    if (createdAt == null) return NotifGroup.earlier;
    final now = DateTime.now();
    final day = DateTime(createdAt.year, createdAt.month, createdAt.day);
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final thisWeek = today.subtract(Duration(days: now.weekday - 1));
    if (day == today) return NotifGroup.today;
    if (day == yesterday) return NotifGroup.yesterday;
    if (!day.isBefore(thisWeek)) return NotifGroup.week;
    return NotifGroup.earlier;
  }

  AppNotification _fromRow(Map<String, dynamic> row) {
    final createdAt = dbDateTime(row['created_at']);
    return AppNotification(
      id: (row['id'] as num).toInt(),
      type: NotifType.fromName(row['type'] as String?),
      title: row['title'] as String? ?? '',
      text: row['body'] as String? ?? '',
      time: _timeFrom(createdAt),
      avatar: row['avatar'] as String? ?? '',
      group: _groupFrom(createdAt),
      channel: NotifChannel.fromName(row['channel'] as String?),
      metadata:
          (row['metadata'] as Map?)?.cast<String, dynamic>() ?? const {},
      isArchived: row['is_archived'] as bool? ?? false,
      read: row['is_read'] as bool? ?? false,
      readAt: dbDateTime(row['read_at']),
      createdAt: createdAt,
    );
  }

  @override
  Future<List<AppNotification>> getNotifications({
    int limit = 50,
    int offset = 0,
    NotifChannel? channel,
    bool unreadOnly = false,
  }) async {
    var query = _client
        .from('notifications')
        .select('id,type,channel,title,body,avatar,is_read,is_archived,read_at,metadata,created_at')
        .eq('user_id', _userId)
        .eq('is_archived', false);
    if (channel != null) query = query.eq('channel', channel.name);
    if (unreadOnly) query = query.eq('is_read', false);
    final rows = await query
        .order('created_at', ascending: false)
        .range(offset, offset + limit - 1);
    return rows.map(_fromRow).toList();
  }

  @override
  Future<List<AppNotification>> searchNotifications(
    String query, {
    int limit = 50,
    int offset = 0,
  }) async {
    final result = await _client.rpc(
      'search_notifications',
      params: {'p_query': query, 'p_limit': limit, 'p_offset': offset},
    );
    final rows = (result as List?) ?? const [];
    return rows
        .map((r) => _fromRow((r as Map).cast<String, dynamic>()))
        .toList();
  }

  @override
  Future<int> getUnreadCount() async {
    final result = await _client.rpc('get_unread_count');
    return (result as num?)?.toInt() ?? 0;
  }

  @override
  Future<void> markRead(int id) async {
    await _client.rpc('mark_notification_read', params: {'p_id': id});
  }

  @override
  Future<void> markAllRead() async {
    await _client.rpc('mark_all_notifications_read');
  }

  @override
  Future<void> markArchived(int id) async {
    await _client.rpc('archive_notification', params: {'p_id': id});
  }

  @override
  Future<void> restore(int id) async {
    await _client.rpc('restore_notification', params: {'p_id': id});
  }

  @override
  Future<void> delete(int id) async {
    await _client.rpc('delete_notification', params: {'p_id': id});
  }

  @override
  Future<void> deleteAll() async {
    final rows = await _client
        .from('notifications')
        .select('id')
        .eq('user_id', _userId)
        .eq('is_archived', false);
    final ids = rows.map((r) => (r['id'] as num).toInt()).toList();
    if (ids.isEmpty) return;
    // Chunked so one request never carries a huge array.
    for (var i = 0; i < ids.length; i += 100) {
      await _client.rpc(
        'bulk_notification_action',
        params: {
          'p_ids': ids.sublist(i, (i + 100).clamp(0, ids.length)),
          'p_action': 'delete',
        },
      );
    }
  }

  @override
  Future<void> bulkAction(List<int> ids, String action) async {
    if (ids.isEmpty) return;
    await _client.rpc(
      'bulk_notification_action',
      params: {'p_ids': ids, 'p_action': action},
    );
  }

  @override
  Stream<NotificationEvent> onNotificationsChanged() {
    final controller = StreamController<NotificationEvent>.broadcast();
    final channel = _client
        .channel('notifications:$_userId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'notifications',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: _userId,
          ),
          callback: (payload) {
            // Deletes deliver the row in `old_record` (new_record is empty),
            // so read the right side or the deleted item can never be
            // matched by id and would linger in the feed.
            final row = payload.eventType == PostgresChangeEvent.delete
                ? (payload.oldRecord.isNotEmpty
                      ? payload.oldRecord
                      : payload.newRecord)
                : payload.newRecord;
            final event = payload.eventType == PostgresChangeEvent.delete
                ? NotificationEventType.deleted
                : payload.eventType == PostgresChangeEvent.update
                    ? NotificationEventType.updated
                    : NotificationEventType.inserted;
            controller.add(NotificationEvent(event, _fromRow(row)));
          },
        )
        .subscribe();
    controller.onCancel = () {
      _client.removeChannel(channel);
    };
    return controller.stream;
  }

  @override
  Future<void> registerPushToken(String token,
      {String platform = 'android'}) async {
    await _client.rpc(
      'register_push_token',
      params: {'p_token': token, 'p_platform': platform},
    );
  }

  @override
  Future<void> unregisterPushToken(String token) async {
    await _client.rpc('unregister_push_token', params: {'p_token': token});
  }
}

// ── Riverpod providers ────────────────────────────────────────────────

final notificationRepositoryProvider = Provider<NotificationRepository>((ref) {
  final client = SupabaseConfig.tryResolveClient();
  if (client != null) {
    return SupabaseNotificationRepository(client: client);
  }
  if (!SupabaseConfig.isConfigured) {
    return MockNotificationRepository();
  }
  throw StateError(
    'Supabase is configured but the client could not be resolved. '
    'Ensure Supabase.init() completed successfully.',
  );
});
