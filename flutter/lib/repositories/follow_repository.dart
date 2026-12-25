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

  // Ã¢â€â‚¬Ã¢â€â‚¬ User-uuid keyed follow (profiles) Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  /// Follow [userId] directly (profile follow button).
  Future<void> followUser(String userId);

  /// Unfollow [userId] directly (profile follow button).
  Future<void> unfollowUser(String userId);

  /// Whether the current user follows [userId].
  Future<bool> isFollowingUser(String userId);

  /// Realtime: emits `true`/`false` whenever the current user's follow state
  /// for [userId] changes on the backend (profile follow button + counts).
  Stream<bool> followStatusStream(String userId);

  /// Emits whenever either side of [userId]'s follow graph changes.
  Stream<void> followChangesStream(String userId);
}

// Ã¢â€â‚¬Ã¢â€â‚¬ Supabase implementation Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

/// Supabase-backed implementation backed by the `user_follows` table
/// (`follower_id` Ã¢â€ â€™ `following_id`, both auth user uuids).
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
    if (creatorId == _userId) {
      throw StateError('Cannot follow yourself');
    }
    try {
      await _client.from('user_follows').insert({
        'follower_id': _userId,
        'following_id': creatorId,
      });
    } on PostgrestException catch (e) {
      // 23505 = unique violation — already following; treat as success.
      if (e.code == '23514') {
        // CHECK constraint violation (self-follow).
        throw StateError('Cannot follow yourself');
      }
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
    final podcast = await _client
        .from('podcasts')
        .select('"CreatorId"')
        .eq('PublicId', podcastId)
        .maybeSingle();
    final creatorId = podcast?['CreatorId'] as String?;
    if (creatorId == null) return _formatCount(0);

    final rows = await _client
        .from('user_follows')
        .select('follower_id')
        .eq('following_id', creatorId);
    return _formatCount(rows.length);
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
    final profileRows = await _client
        .from('profiles')
        .select('id,display_name,username,avatar_url')
        .inFilter('id', ids);
    final users = <String, Map<String, dynamic>>{
      for (final profile in profileRows) profile['id'] as String: profile,
    };
    final creatorProfileRows = await _client
        .from('creator_profiles')
        .select('user_id,is_verified')
        .inFilter('user_id', ids);
    final verifiedByUser = <String, bool>{
      for (final profile in creatorProfileRows)
        profile['user_id'] as String: profile['is_verified'] as bool? ?? false,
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
        userId: userId,
        id: podcastIdByCreator[userId] ?? i,
        name: u?['display_name'] as String? ?? 'Creator',
        handle: '@${u?['username'] as String? ?? 'creator'}',
        avatar: photoIdFromUrl(u?['avatar_url'] as String? ?? ''),
        followers: _formatCount(counts[userId] ?? 0),
        category: '',
        verified: verifiedByUser[userId] ?? false,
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

  // Ã¢â€â‚¬Ã¢â€â‚¬ User-uuid keyed follow (profiles) Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  @override
  Future<void> followUser(String userId) async {
    if (userId == _userId) {
      throw StateError('Cannot follow yourself');
    }
    try {
      await _client.from('user_follows').insert({
        'follower_id': _userId,
        'following_id': userId,
      });
    } on PostgrestException catch (e) {
      // 23505 = already following; treat as success.
      if (e.code == '23514') {
        // CHECK constraint violation (self-follow)
        throw StateError('Cannot follow yourself');
      }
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

  @override
  Stream<void> followChangesStream(String userId) {
    final controller = StreamController<void>.broadcast();
    final channel = _client
        .channel('profile-follow-counts:$userId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'user_follows',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'following_id',
            value: userId,
          ),
          callback: (_) {
            if (!controller.isClosed) controller.add(null);
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'user_follows',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'follower_id',
            value: userId,
          ),
          callback: (_) {
            if (!controller.isClosed) controller.add(null);
          },
        )
        .subscribe();

    controller.onCancel = () async {
      await _client.removeChannel(channel);
    };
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

    // The channel outlives the page subscription Ã¢â‚¬â€ tear it down when the
    // stream is no longer listened to.
    controller.onCancel = () async {
      await _client.removeChannel(channel);
    };
  }
}

// Ã¢â€â‚¬Ã¢â€â‚¬ Riverpod providers Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

// Re-read visible follow lists after any successful local mutation.
final followRevisionProvider = Provider<Object>((ref) => Object());
final followRepositoryProvider = Provider<FollowRepository>((ref) {
  final client = SupabaseConfig.tryResolveClient();
  if (client != null) {
    return SupabaseFollowRepository(client: client);
  }
  if (!SupabaseConfig.isConfigured) {
    throw StateError('Supabase is not configured. Build with production credentials.');
  }
  throw StateError(
    'Supabase is configured but the client could not be resolved. '
    'Ensure Supabase.init() completed successfully.',
  );
});
