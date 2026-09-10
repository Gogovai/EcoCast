import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config/supabase_config.dart';
import '../features/home/home_data.dart';
import 'podcast_repository.dart' show photoIdFromUrl;

/// Abstract interface for follow/unfollow operations.
///
/// Follow targets are creators, addressed through the app content ids the UI
/// already holds (podcast public ids resolve to the owning creator server-side).
abstract class FollowRepository {
  /// Follow the creator of the podcast identified by [podcastId].
  Future<void> follow(int podcastId);

  /// Unfollow the creator of the podcast identified by [podcastId].
  Future<void> unfollow(int podcastId);

  /// Whether the current user follows the creator of [podcastId].
  Future<bool> isFollowing(int podcastId);

  /// Formatted follower count for the podcast's creator.
  Future<String> getFollowerCount(int podcastId);

  /// Creators the current user follows.
  Future<List<Creator>> getFollowing();

  // ── User-uuid keyed follow (profiles) ──────────────────────────────

  /// Follow [userId] directly (profile follow button).
  Future<void> followUser(String userId);

  /// Unfollow [userId] directly (profile follow button).
  Future<void> unfollowUser(String userId);

  /// Whether the current user follows [userId].
  Future<bool> isFollowingUser(String userId);

  /// Realtime: emits `true`/`false` whenever the current user's follow state
  /// for [userId] changes on the backend (profile follow button + counts).
  Stream<bool> followStatusStream(String userId);
}

/// Mock implementation (demo mode / widget tests).
class MockFollowRepository implements FollowRepository {
  // Starts empty — the demo user follows nobody until they tap Follow, so
  // following one creator never looks like it followed all of them.
  final Set<int> _following = {};

  @override
  Future<void> follow(int podcastId) async {
    await Future.delayed(const Duration(milliseconds: 50));
    _following.add(podcastId);
  }

  @override
  Future<void> unfollow(int podcastId) async {
    await Future.delayed(const Duration(milliseconds: 50));
    _following.remove(podcastId);
  }

  @override
  Future<bool> isFollowing(int podcastId) async =>
      Future.delayed(
        const Duration(milliseconds: 10),
        () => _following.contains(podcastId),
      );

  @override
  Future<List<Creator>> getFollowing() async {
    await Future.delayed(const Duration(milliseconds: 40));
    return mockCreators.where((c) => _following.contains(c.id)).toList();
  }

  @override
  Future<String> getFollowerCount(int podcastId) async {
    await Future.delayed(const Duration(milliseconds: 20));
    // Matches mockFollowersById from podcast_data.dart
    const followersById = {
      1: '48.2K',
      2: '32.7K',
      3: '61.4K',
      4: '28.9K',
      5: '91.3K',
      6: '12.4K',
    };
    return followersById[podcastId] ?? '10.2K';
  }

  // ── User-uuid keyed follow (profiles) ──────────────────────────────

  final Set<String> _followingUsers = {};
  final _followControllers = <String, StreamController<bool>>{};

  StreamController<bool> _controllerFor(String userId) =>
      _followControllers.putIfAbsent(
        userId,
        () => StreamController<bool>.broadcast(),
      );

  @override
  Future<void> followUser(String userId) async {
    await Future.delayed(const Duration(milliseconds: 50));
    if (_followingUsers.add(userId)) {
      _controllerFor(userId).add(true);
    }
  }

  @override
  Future<void> unfollowUser(String userId) async {
    await Future.delayed(const Duration(milliseconds: 50));
    if (_followingUsers.remove(userId)) {
      _controllerFor(userId).add(false);
    }
  }

  @override
  Future<bool> isFollowingUser(String userId) async =>
      _followingUsers.contains(userId);

  @override
  Stream<bool> followStatusStream(String userId) async* {
    yield _followingUsers.contains(userId);
    yield* _controllerFor(userId).stream;
  }
}

// ── Supabase implementation ────────────────────────────────────────────

/// Supabase-backed implementation backed by the `user_follows` table
/// (`follower_id` → `following_id`, both auth user uuids).
///
/// Creator lookups resolve the app podcast public id to the owning
/// creator uuid via the `podcasts."CreatorId"` column; follower counts use
/// the authoritative `podcasts."FollowersCount"` counter.
class SupabaseFollowRepository implements FollowRepository {
  SupabaseFollowRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  String get _userId {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw StateError('FollowRepository requires a signed-in user.');
    }
    return user.id;
  }

  Future<String?> _creatorUuidByPodcastId(int podcastId) async {
    final row = await _client
        .from('podcasts')
        .select('"CreatorId"')
        .eq('PublicId', podcastId)
        .maybeSingle();
    return row?['CreatorId'] as String?;
  }

  @override
  Future<void> follow(int podcastId) async {
    final creatorId = await _creatorUuidByPodcastId(podcastId);
    if (creatorId == null) return;
    try {
      await _client.from('user_follows').insert({
        'follower_id': _userId,
        'following_id': creatorId,
      });
    } on PostgrestException catch (e) {
      // 23505 = unique violation — already following; treat as success.
      if (e.code != '23505') rethrow;
    }
  }

  @override
  Future<void> unfollow(int podcastId) async {
    final creatorId = await _creatorUuidByPodcastId(podcastId);
    if (creatorId == null) return;
    await _client
        .from('user_follows')
        .delete()
        .eq('follower_id', _userId)
        .eq('following_id', creatorId);
  }

  @override
  Future<bool> isFollowing(int podcastId) async {
    final creatorId = await _creatorUuidByPodcastId(podcastId);
    if (creatorId == null) return false;
    final row = await _client
        .from('user_follows')
        .select('follower_id')
        .eq('follower_id', _userId)
        .eq('following_id', creatorId)
        .maybeSingle();
    return row != null;
  }

  @override
  Future<String> getFollowerCount(int podcastId) async {
    final row = await _client
        .from('podcasts')
        .select('"FollowersCount"')
        .eq('PublicId', podcastId)
        .maybeSingle();
    return _formatCount((row?['FollowersCount'] as num?)?.toInt() ?? 0);
  }

  @override
  Future<List<Creator>> getFollowing() async {
    final rows = await _client
        .from('user_follows')
        .select('following_id')
        .eq('follower_id', _userId)
        .order('created_at', ascending: false)
        .limit(50);
    if (rows.isEmpty) return const [];

    final ids = rows.map((r) => r['following_id'] as String).toList();
    final userRows = await _client
        .from('users')
        .select('id,full_name,username,avatar_url')
        .inFilter('id', ids);
    final users = <String, Map<String, dynamic>>{
      for (final u in userRows) u['id'] as String: u,
    };

    // Follower counts for every followed user in one batched query.
    final counts = <String, int>{};
    final countRows = await _client
        .from('user_follows')
        .select('following_id')
        .inFilter('following_id', ids);
    for (final r in countRows) {
      final followingId = r['following_id'] as String;
      counts[followingId] = (counts[followingId] ?? 0) + 1;
    }

    // Map each creator to a podcast PublicId they own so follow/unfollow
    // (which is podcast-public-id keyed) works from the Library rail.
    final podcastIdByCreator = <String, int>{};
    final podcastRows = await _client
        .from('podcasts')
        .select('"PublicId","CreatorId"')
        .inFilter('CreatorId', ids);
    for (final r in podcastRows) {
      final cid = r['CreatorId'] as String?;
      final pid = (r['PublicId'] as num?)?.toInt();
      if (cid != null && pid != null && !podcastIdByCreator.containsKey(cid)) {
        podcastIdByCreator[cid] = pid;
      }
    }

    return List.generate(rows.length, (i) {
      final userId = rows[i]['following_id'] as String;
      final u = users[userId];
      return Creator(
        id: podcastIdByCreator[userId] ?? i,
        name: u?['full_name'] as String? ?? 'Creator',
        handle: '@${u?['username'] as String? ?? 'creator'}',
        avatar: photoIdFromUrl(u?['avatar_url'] as String? ?? ''),
        followers: _formatCount(counts[userId] ?? 0),
        category: '',
        verified: false,
        podcasts: 0,
      );
    });
  }

  static String _formatCount(int count) {
    if (count >= 1000000) {
      return '${(count / 1000000).toStringAsFixed(1)}M';
    }
    if (count >= 1000) {
      return '${(count / 1000).toStringAsFixed(1)}K';
    }
    return '$count';
  }

  // ── User-uuid keyed follow (profiles) ──────────────────────────────

  @override
  Future<void> followUser(String userId) async {
    try {
      await _client.from('user_follows').insert({
        'follower_id': _userId,
        'following_id': userId,
      });
    } on PostgrestException catch (e) {
      // 23505 = already following; treat as success.
      if (e.code != '23505') rethrow;
    }
  }

  @override
  Future<void> unfollowUser(String userId) async {
    await _client
        .from('user_follows')
        .delete()
        .eq('follower_id', _userId)
        .eq('following_id', userId);
  }

  @override
  Future<bool> isFollowingUser(String userId) async {
    final row = await _client
        .from('user_follows')
        .select('follower_id')
        .eq('follower_id', _userId)
        .eq('following_id', userId)
        .maybeSingle();
    return row != null;
  }

  @override
  Stream<bool> followStatusStream(String userId) {
    final controller = StreamController<bool>.broadcast();
    _setupFollowStatusChannel(userId, controller);
    return controller.stream;
  }

  Future<void> _setupFollowStatusChannel(
    String userId,
    StreamController<bool> controller,
  ) async {
    // Initial state, then live updates via Realtime on the current user's
    // follow rows. Channel disposal is the controller's job (it is a
    // broadcast controller; the page cancels the subscription on dispose).
    final following = await isFollowingUser(userId);
    if (!controller.isClosed) controller.add(following);
    if (controller.isClosed) return;

    final channel = _client
        .channel('profile-follow:$userId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'user_follows',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'follower_id',
            value: _userId,
          ),
          callback: (payload) async {
            final target = (payload.newRecord['following_id'] ??
                payload.oldRecord['following_id']) as String?;
            if (target != userId || controller.isClosed) return;
            controller.add(await isFollowingUser(userId));
          },
        )
        .subscribe();

    // The channel outlives the page subscription — tear it down when the
    // stream is no longer listened to.
    controller.onCancel = () async {
      await _client.removeChannel(channel);
    };
  }
}

// ── Riverpod providers ────────────────────────────────────────────────

final followRepositoryProvider = Provider<FollowRepository>((ref) {
  final client = SupabaseConfig.tryResolveClient();
  if (client != null) {
    return SupabaseFollowRepository(client: client);
  }
  if (!SupabaseConfig.isConfigured) {
    return MockFollowRepository();
  }
  throw StateError(
    'Supabase is configured but the client could not be resolved. '
    'Ensure Supabase.init() completed successfully.',
  );
});
