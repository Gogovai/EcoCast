import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/supabase_config.dart';
import '../../repositories/authentication_repository.dart';
import '../../repositories/live_repository.dart';
import 'live_data.dart';

/// State of the live room catalog on the Live tab.
class LiveRoomListState {
  const LiveRoomListState({
    this.rooms = const [],
    this.loading = true,
    this.loadingMore = false,
    this.hasMore = false,
    this.error = false,
    this.category = 'All',
    this.search = '',
  });

  final List<LiveRoom> rooms;
  final bool loading;
  final bool loadingMore;
  final bool hasMore;
  final bool error;
  final String category;
  final String search;

  /// True when there is nothing to show and no state is in flight.
  bool get isEmpty => rooms.isEmpty && !loading && !error;

  LiveRoomListState copyWith({
    List<LiveRoom>? rooms,
    bool? loading,
    bool? loadingMore,
    bool? hasMore,
    bool? error,
    String? category,
    String? search,
  }) {
    return LiveRoomListState(
      rooms: rooms ?? this.rooms,
      loading: loading ?? this.loading,
      loadingMore: loadingMore ?? this.loadingMore,
      hasMore: hasMore ?? this.hasMore,
      error: error ?? this.error,
      category: category ?? this.category,
      search: search ?? this.search,
    );
  }
}

/// Owns the live room catalog for the Live tab.
///
/// Fetches the first page on build, refreshes (debounced) whenever the
/// `live_audio_rooms` table changes via Realtime, and supports category
/// filtering, backend search, and offset pagination. The viewer's followed
/// creators are lifted to the top via the `get_live_rooms` RPC.
class LiveRoomListNotifier extends Notifier<LiveRoomListState> {
  static const int _pageSize = 30;

  StreamSubscription<void>? _catalogSub;
  Timer? _debounce;

  @override
  LiveRoomListState build() {
    ref.onDispose(() {
      _catalogSub?.cancel();
      _debounce?.cancel();
    });

    // Only set up realtime subscription when Supabase is available.
    if (SupabaseConfig.isConfigured && SupabaseConfig.tryResolveClient() != null) {
      _catalogSub = ref
          .watch(liveRepositoryProvider)
          .liveRoomsChanged()
          .listen((_) => _scheduleRefresh());
    }

    // A sign-in/out changes the viewer id (following-first ordering); a
    // rebuild is the cleanest way to react — old subscriptions are disposed,
    // and the initial fetch below runs with the new viewer id.
    ref.watch(currentUserProvider);

    // Defer the initial fetch so the notifier isn't mutated during build.
    Future.microtask(refresh);
    return const LiveRoomListState();
  }

  void _scheduleRefresh() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      if (ref.mounted) refresh();
    });
  }

  Future<void> refresh() async {
    state = state.copyWith(loading: state.rooms.isEmpty, error: false);

    // Guard: Supabase configured but client unavailable → clear error.
    if (SupabaseConfig.isConfigured && SupabaseConfig.tryResolveClient() == null) {
      debugPrint('[live_room_list] Supabase client unavailable despite being configured');
      state = state.copyWith(loading: false, error: true);
      return;
    }

    final viewerId = ref.read(currentUserProvider)?.id;
    try {
      final rooms = await ref.read(liveRepositoryProvider).getLiveRooms(
            limit: _pageSize,
            offset: 0,
            search: state.search,
            viewerId: viewerId,
            category: state.category,
          );
      if (!ref.mounted) return;
      state = state.copyWith(
        rooms: rooms,
        loading: false,
        hasMore: rooms.length >= _pageSize,
      );
    } catch (e, st) {
      debugPrint('[live_room_list] refresh failed: $e\n$st');
      if (!ref.mounted) return;
      state = state.copyWith(loading: false, error: true);
    }
  }

  Future<void> loadMore() async {
    if (state.loading || state.loadingMore || !state.hasMore) return;
    state = state.copyWith(loadingMore: true);
    final viewerId = ref.read(currentUserProvider)?.id;
    try {
      final more = await ref.read(liveRepositoryProvider).getLiveRooms(
            limit: _pageSize,
            offset: state.rooms.length,
            search: state.search,
            viewerId: viewerId,
            category: state.category,
          );
      if (!ref.mounted) return;
      state = state.copyWith(
        rooms: [...state.rooms, ...more],
        loadingMore: false,
        hasMore: more.length >= _pageSize,
      );
    } catch (e, st) {
      debugPrint('[live_room_list] loadMore failed: $e\n$st');
      if (!ref.mounted) return;
      state = state.copyWith(loadingMore: false);
    }
  }

  void setCategory(String category) {
    if (state.category == category) return;
    state = state.copyWith(category: category);
    refresh();
  }

  void setSearch(String search) {
    if (state.search == search) return;
    state = state.copyWith(search: search);
    refresh();
  }
}

/// Live room catalog for the Live tab (realtime, paginated, searchable).
final liveRoomListProvider =
    NotifierProvider<LiveRoomListNotifier, LiveRoomListState>(
      LiveRoomListNotifier.new,
    );
