import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../repositories/notification_repository.dart';
import '../../repositories/offline_cache_repository.dart';
import 'notifications_data.dart';

/// State for the Notification Center.
class NotificationsState {
  const NotificationsState({
    this.items = const [],
    this.isLoading = true,
    this.isRefreshing = false,
    this.loadingMore = false,
    this.hasMore = false,
    this.isOffline = false,
    this.error,
    this.channel,
    this.unreadOnly = false,
    this.query = '',
    this.isSearching = false,
    this.isSelectMode = false,
    this.selected = const {},
  });

  final List<AppNotification> items;

  /// First load in flight (drives the skeleton).
  final bool isLoading;

  /// Pull-to-refresh in flight.
  final bool isRefreshing;
  final bool loadingMore;

  /// Whether a next page exists (infinite scroll).
  final bool hasMore;

  /// True when the current items were served from the offline cache.
  final bool isOffline;

  /// Non-null when the last load failed (error + retry view).
  final String? error;

  /// Active channel filter (null = All).
  final NotifChannel? channel;

  /// Unread-only toggle.
  final bool unreadOnly;

  /// Active search text.
  final String query;
  final bool isSearching;

  final bool isSelectMode;
  final Set<int> selected;

  bool get isEmpty => items.isEmpty && !isLoading && error == null;

  NotificationsState copyWith({
    List<AppNotification>? items,
    bool? isLoading,
    bool? isRefreshing,
    bool? loadingMore,
    bool? hasMore,
    bool? isOffline,
    String? Function()? error,
    NotifChannel? Function()? channel,
    bool? unreadOnly,
    String? query,
    bool? isSearching,
    bool? isSelectMode,
    Set<int>? selected,
  }) {
    return NotificationsState(
      items: items ?? this.items,
      isLoading: isLoading ?? this.isLoading,
      isRefreshing: isRefreshing ?? this.isRefreshing,
      loadingMore: loadingMore ?? this.loadingMore,
      hasMore: hasMore ?? this.hasMore,
      isOffline: isOffline ?? this.isOffline,
      error: error != null ? error() : this.error,
      channel: channel != null ? channel() : this.channel,
      unreadOnly: unreadOnly ?? this.unreadOnly,
      query: query ?? this.query,
      isSearching: isSearching ?? this.isSearching,
      isSelectMode: isSelectMode ?? this.isSelectMode,
      selected: selected ?? this.selected,
    );
  }
}

class NotificationsNotifier extends Notifier<NotificationsState> {
  static const int _pageSize = 30;

  StreamSubscription<NotificationEvent>? _realtimeSub;
  Timer? _searchDebounce;
  bool _disposed = false;

  NotificationRepository get _repo => ref.read(notificationRepositoryProvider);
  OfflineCacheRepository get _cache => ref.read(offlineCacheRepositoryProvider);

  @override
  NotificationsState build() {
    ref.onDispose(() {
      _disposed = true;
      _searchDebounce?.cancel();
      _realtimeSub?.cancel();
    });
    _subscribeRealtime();
    // Fire the first page load; failures land in [NotificationsState.error]
    // (never an infinite spinner) with the offline cache as fallback.
    Future.microtask(load);
    return const NotificationsState();
  }

  // ── Loading / pagination ──────────────────────────────────────────

  Future<void> load() async {
    _searchDebounce?.cancel();
    state = state.copyWith(
      isLoading: state.items.isEmpty,
      isRefreshing: state.items.isNotEmpty,
      isSearching: state.query.isNotEmpty,
      error: () => null,
    );
    try {
      final items = await _fetch(0);
      if (_disposed) return;
      final hasMore = items.length >= _pageSize;
      state = state.copyWith(
        items: items,
        isLoading: false,
        isRefreshing: false,
        isSearching: false,
        hasMore: hasMore,
        isOffline: false,
        error: () => null,
      );
      // Warm the offline cache only for the unfiltered feed. Best-effort:
      // a Hive hiccup (uninitialized box, teardown) must never surface as an
      // unhandled async error.
      if (state.channel == null && !state.unreadOnly && state.query.isEmpty) {
        unawaited(
          _cache
              .write<List<dynamic>>(
                CacheArea.notifications,
                CacheArea.singleKey,
                items.map((n) => n.toJson()).toList(),
              )
              .catchError((_) {}),
        );
      }
    } catch (_) {
      if (_disposed) return;
      final cached = await _cachedItems();
      if (_disposed) return;
      if (cached.isNotEmpty) {
        // Offline fallback: show the last known feed with a banner.
        state = state.copyWith(
          items: cached,
          isLoading: false,
          isRefreshing: false,
          isSearching: false,
          hasMore: false,
          isOffline: true,
          error: () => null,
        );
      } else {
        state = state.copyWith(
          isLoading: false,
          isRefreshing: false,
          isSearching: false,
          error: () => 'Could not load notifications. Check your connection and try again.',
        );
      }
    }
  }

  Future<void> refresh() => load();

  Future<void> loadMore() async {
    if (state.isLoading ||
        state.isRefreshing ||
        state.loadingMore ||
        !state.hasMore ||
        state.error != null) {
      return;
    }
    state = state.copyWith(loadingMore: true);
    try {
      final more = await _fetch(state.items.length);
      if (_disposed) return;
      final seen = <int>{for (final n in state.items) n.id};
      final merged = [...state.items];
      for (final n in more) {
        if (seen.add(n.id)) merged.add(n);
      }
      state = state.copyWith(
        items: merged,
        loadingMore: false,
        hasMore: more.length >= _pageSize,
      );
    } catch (_) {
      if (_disposed) return;
      state = state.copyWith(loadingMore: false);
    }
  }

  Future<List<AppNotification>> _fetch(int offset) {
    if (state.query.trim().isNotEmpty) {
      return _repo.searchNotifications(
        state.query.trim(),
        limit: _pageSize,
        offset: offset,
      );
    }
    return _repo.getNotifications(
      limit: _pageSize,
      offset: offset,
      channel: state.channel,
      unreadOnly: state.unreadOnly,
    );
  }

  Future<List<AppNotification>> _cachedItems() async {
    try {
      final raw = await _cache.readData<List<dynamic>>(
        CacheArea.notifications,
        CacheArea.singleKey,
      );
      if (raw == null) return const [];
      return raw
          .whereType<Map>()
          .map((m) => AppNotification.fromJson(m.cast<String, dynamic>()))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  // ── Filters / search ──────────────────────────────────────────────

  void setChannel(NotifChannel? channel) {
    if (state.channel == channel) return;
    state = state.copyWith(channel: () => channel, unreadOnly: false);
    load();
  }

  void toggleUnreadOnly() {
    state = state.copyWith(
      unreadOnly: !state.unreadOnly,
      channel: () => state.channel,
    );
    load();
  }

  void setQuery(String query) {
    _searchDebounce?.cancel();
    state = state.copyWith(query: query, isSearching: query.isNotEmpty);
    _searchDebounce = Timer(const Duration(milliseconds: 350), () {
      if (_disposed) return;
      load();
    });
  }

  void clearSearch() {
    _searchDebounce?.cancel();
    if (state.query.isEmpty) return;
    state = state.copyWith(query: '', isSearching: false);
    load();
  }

  // ── Selection mode ────────────────────────────────────────────────

  void enterSelectMode() {
    state = state.copyWith(isSelectMode: true, selected: const {});
  }

  void exitSelectMode() {
    state = state.copyWith(isSelectMode: false, selected: const {});
  }

  void toggleSelect(int id) {
    final selected = {...state.selected};
    if (!selected.add(id)) selected.remove(id);
    state = state.copyWith(selected: selected);
  }

  void selectAllVisible() {
    state = state.copyWith(selected: {for (final n in state.items) n.id});
  }

  // ── Mutations (optimistic) ────────────────────────────────────────

  void markRead(int id) {
    _optimistic((n) => n.id == id, (n) => n.copyWith(read: true));
    unawaited(_repo.markRead(id).catchError((_) {}));
  }

  Future<void> markAllRead() async {
    final updated = [
      for (final n in state.items)
        if (!n.read) n.copyWith(read: true) else n,
    ];
    state = state.copyWith(items: updated);
    try {
      await _repo.markAllRead();
    } catch (_) {
      if (_disposed) return;
      load(); // roll back to server truth on failure
    }
  }

  /// Archives a notification: drops it from the active feed immediately
  /// (the row stays on the server, restorable) and syncs the flag. On a
  /// failure the item is put back so the feed never silently loses rows.
  void archive(int id) {
    final before = state.items;
    state = state.copyWith(
      items: [
        for (final n in state.items)
          if (n.id != id) n,
      ],
      selected: {...state.selected}..remove(id),
    );
    unawaited(
      _repo.markArchived(id).catchError((_) {
        if (!_disposed) state = state.copyWith(items: before);
      }),
    );
  }

  void restore(int id) {
    _optimistic((n) => n.id == id, (n) => n.copyWith(isArchived: false));
    unawaited(_repo.restore(id).catchError((_) {}));
  }

  void delete(int id) {
    final before = state.items;
    state = state.copyWith(
      items: [
        for (final n in state.items)
          if (n.id != id) n,
      ],
      selected: {...state.selected}..remove(id),
    );
    unawaited(
      _repo.delete(id).catchError((_) {
        if (!_disposed) state = state.copyWith(items: before);
      }),
    );
  }

  void deleteAll() {
    final before = state.items;
    state = state.copyWith(
      items: const [],
      selected: const {},
      isSelectMode: false,
    );
    unawaited(() async {
      try {
        await _repo.deleteAll();
        // A deleted message must not reappear from Hive in offline mode.
        try {
          await _cache.remove(CacheArea.notifications, CacheArea.singleKey);
        } catch (_) {
          // Database delete already succeeded; do not roll it back locally.
        }
      } catch (_) {
        if (!_disposed) state = state.copyWith(items: before);
      }
    }());
  }

  /// Selection-mode bulk action: 'read' | 'archive' | 'delete'.
  Future<void> bulkAction(String action) async {
    final ids = state.selected.toList();
    if (ids.isEmpty) return;
    final before = state.items;
    final updated = [
      for (final n in state.items)
        ...switch (action) {
          'read' => [if (ids.contains(n.id)) n.copyWith(read: true) else n],
          'archive' => [
            if (ids.contains(n.id)) n.copyWith(isArchived: true) else n,
          ],
          // Only the selected ids leave the feed — everything else stays.
          'delete' => [if (!ids.contains(n.id)) n],
          _ => [n],
        },
    ];
    state = state.copyWith(
      items: updated,
      selected: const {},
      isSelectMode: false,
    );
    try {
      await _repo.bulkAction(ids, action);
    } catch (_) {
      if (_disposed) return;
      state = state.copyWith(items: before);
    }
  }

  void _optimistic(
    bool Function(AppNotification n) matches,
    AppNotification Function(AppNotification n) update,
  ) {
    state = state.copyWith(
      items: [
        for (final n in state.items)
          if (matches(n)) update(n) else n,
      ],
    );
  }

  // ── Realtime ──────────────────────────────────────────────────────

  void _subscribeRealtime() {
    _realtimeSub = _repo.onNotificationsChanged().listen(_applyEvent);
  }

  void _applyEvent(NotificationEvent event) {
    if (_disposed) return;
    final n = event.notification;
    switch (event.type) {
      case NotificationEventType.inserted:
        if (n.isArchived) return;
        if (!_matchesFilter(n)) return;
        state = state.copyWith(
          items: [n, ...state.items.where((i) => i.id != n.id)],
        );
      case NotificationEventType.updated:
        // An archived row leaves the active feed (cross-device archive);
        // anything else replaces in place (read state, title edits…).
        final matches = _matchesFilter(n);
        final updated = <AppNotification>[];
        for (final i in state.items) {
          if (i.id != n.id) {
            updated.add(i);
          } else if (!n.isArchived) {
            updated.add(matches ? n : i);
          }
          // archived → dropped from the active feed
        }
        state = state.copyWith(items: updated);
      case NotificationEventType.deleted:
        state = state.copyWith(
          items: [
            for (final i in state.items)
              if (i.id != n.id) i,
          ],
        );
    }
  }

  bool _matchesFilter(AppNotification n) {
    if (state.channel != null && n.channel != state.channel) return false;
    if (state.unreadOnly && n.read) return false;
    final q = state.query.trim().toLowerCase();
    if (q.isNotEmpty &&
        !n.text.toLowerCase().contains(q) &&
        !n.title.toLowerCase().contains(q)) {
      return false;
    }
    return true;
  }
}

final notificationsProvider =
    NotifierProvider<NotificationsNotifier, NotificationsState>(
      NotificationsNotifier.new,
    );
