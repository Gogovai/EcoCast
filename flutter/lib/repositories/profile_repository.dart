import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config/supabase_config.dart';
import '../core/utils/db_parse.dart';
import '../features/home/home_data.dart';
import '../features/live/live_data.dart';
import '../features/profile/profile_data.dart';

/// Public + own-profile reads and user-safety operations.
///
/// Identity + counts live in `profiles` / `users` / `creator_profiles`
/// (public-read RLS); stats, search and follower/following lists come from
/// the Sprint 7 SECURITY DEFINER RPCs; blocking and reporting go through the
/// `user_blocks` / `user_reports` tables (owner-scoped RLS).
abstract class ProfileRepository {
  /// Load a public profile by its unique username (`'sarahchen'`, with or
  /// without the leading `@`). Throws when the user does not exist.
  Future<ProfileView> getPublicProfile(String username);

  /// Backend-computed stats for [userId] (`get_profile_stats`).
  Future<ProfileStats> getStats(String userId);

  /// Paginated followers of [userId].
  Future<List<ProfileView>> getFollowers(
    String userId, {
    int limit = 25,
    int offset = 0,
  });

  /// Paginated accounts [userId] follows.
  Future<List<ProfileView>> getFollowing(
    String userId, {
    int limit = 25,
    int offset = 0,
  });

  /// Username / display-name search (backend ILIKE over public profiles).
  Future<List<ProfileView>> searchProfiles(String query);

  /// The creator's currently-live room, or null when they aren't live.
  /// Used by public profiles to render the "LIVE NOW → enter room" banner.
  Future<LiveRoom?> getLiveRoomForCreator(String creatorUserId);

  Future<void> blockUser(String userId);
  Future<void> unblockUser(String userId);
  Future<bool> isBlocked(String userId);

  /// Report [userId] for [reason]. Duplicate reports are a no-op.
  Future<void> reportUser(String userId, String reason);

  /// Updates the signed-in user's own profile (display name, username, bio)
  /// in both `profiles` and `users`. Returns the saved values.
  Future<ProfileEditResult> updateProfile({
    required String displayName,
    required String username,
    required String bio,
  });

  /// Whether [username] is not yet claimed by another account.
  Future<bool> isUsernameAvailable(String username);
}

/// Result of a successful profile edit.
class ProfileEditResult {
  const ProfileEditResult({
    required this.displayName,
    required this.username,
    required this.bio,
  });

  final String displayName;
  final String username;
  final String bio;
}

/// Demo-mode / widget-test implementation.
class MockProfileRepository implements ProfileRepository {
  final Set<String> _blocked = {};

  @override
  Future<ProfileView> getPublicProfile(String username) async {
    await Future.delayed(const Duration(milliseconds: 40));
    final handle = username.replaceFirst('@', '').toLowerCase();
    if (handle == 'demo') {
      return const ProfileView(
        userId: 'demo-user',
        displayName: 'Demo Creator',
        username: 'demo',
        bio: 'A listener exploring great podcasts.',
        joined: '2024',
        followers: '12',
        following: '4',
      );
    }
    final creator = mockCreators.firstWhere(
      (c) => c.handle.replaceFirst('@', '').toLowerCase() == handle,
      orElse: () => mockCreators.first,
    );
    return ProfileView(
      userId: 'creator-${creator.id}',
      displayName: creator.name,
      username: creator.handle.replaceFirst('@', ''),
      avatarUrl: creator.avatar,
      bio: mockProfileBio,
      joined: '2021',
      role: 'creator',
      verified: creator.verified,
      followers: creator.followers,
      following: '1,240',
    );
  }

  @override
  Future<ProfileStats> getStats(String userId) async {
    await Future.delayed(const Duration(milliseconds: 30));
    if (userId.startsWith('creator-')) {
      return const ProfileStats(
        followers: 48200,
        following: 1240,
        podcasts: 3,
        episodesPublished: 84,
        plays: 2400000,
        hoursListened: 180,
        episodesPlayed: 420,
        playlists: 6,
        likes: 12800,
        liveSessions: 12,
      );
    }
    return const ProfileStats(
      followers: 12,
      following: 4,
      hoursListened: 96,
      episodesPlayed: 42,
      playlists: 2,
    );
  }

  @override
  Future<List<ProfileView>> getFollowers(
    String userId, {
    int limit = 25,
    int offset = 0,
  }) async {
    await Future.delayed(const Duration(milliseconds: 30));
    final rows = mockCreators
        .skip(offset)
        .take(limit)
        .map(
          (c) => ProfileView(
            userId: 'creator-${c.id}',
            displayName: c.name,
            username: c.handle.replaceFirst('@', ''),
            avatarUrl: c.avatar,
            role: 'creator',
            verified: c.verified,
            followers: c.followers,
          ),
        )
        .toList();
    return rows;
  }

  @override
  Future<List<ProfileView>> getFollowing(
    String userId, {
    int limit = 25,
    int offset = 0,
  }) =>
      getFollowers(userId, limit: limit, offset: offset);

  @override
  Future<List<ProfileView>> searchProfiles(String query) async {
    await Future.delayed(const Duration(milliseconds: 30));
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return const [];
    final results = <ProfileView>[];
    for (final c in mockCreators) {
      final name = c.name.toLowerCase();
      final handle = c.handle.replaceFirst('@', '').toLowerCase();
      if (name.contains(q) || handle.contains(q)) {
        results.add(
          ProfileView(
            userId: 'creator-${c.id}',
            displayName: c.name,
            username: handle,
            avatarUrl: c.avatar,
            role: 'creator',
            verified: c.verified,
            followers: c.followers,
          ),
        );
      }
    }
    return results;
  }

  @override
  Future<LiveRoom?> getLiveRoomForCreator(String creatorUserId) async {
    // Demo: the seed creator rooms (mockLiveRooms) are all "live".
    await Future.delayed(const Duration(milliseconds: 20));
    final match = mockLiveRooms.firstWhere(
      (r) => r.host.name.isNotEmpty,
      orElse: () => mockLiveRooms.first,
    );
    return match;
  }

  @override
  Future<void> blockUser(String userId) async {
    await Future.delayed(const Duration(milliseconds: 30));
    _blocked.add(userId);
  }

  @override
  Future<void> unblockUser(String userId) async {
    await Future.delayed(const Duration(milliseconds: 30));
    _blocked.remove(userId);
  }

  @override
  Future<bool> isBlocked(String userId) async =>
      _blocked.contains(userId);

  @override
  Future<void> reportUser(String userId, String reason) async {
    await Future.delayed(const Duration(milliseconds: 30));
  }

  @override
  Future<ProfileEditResult> updateProfile({
    required String displayName,
    required String username,
    required String bio,
  }) async {
    await Future.delayed(const Duration(milliseconds: 40));
    return ProfileEditResult(
      displayName: displayName,
      username: username.replaceFirst('@', ''),
      bio: bio,
    );
  }

  @override
  Future<bool> isUsernameAvailable(String username) async {
    await Future.delayed(const Duration(milliseconds: 30));
    return true;
  }
}

// ── Supabase implementation ──────────────────────────────────────────────

/// Supabase-backed implementation backed by the Sprint 7 RPCs + tables.
class SupabaseProfileRepository implements ProfileRepository {
  SupabaseProfileRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  String get _userId {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw StateError('ProfileRepository requires a signed-in user.');
    }
    return user.id;
  }

  /// Maps a row produced by the profile-list RPCs (and search) onto
  /// [ProfileView].
  ProfileView _viewFromRow(Map<String, dynamic> row) {
    final followers = (row['followers'] as num?)?.toInt() ?? 0;
    return ProfileView(
      userId: row['user_id'] as String? ?? '',
      displayName: row['display_name'] as String? ?? 'Creator',
      username: row['username'] as String? ?? '',
      avatarUrl: photoUrlOrId(row['avatar_url'] as String? ?? ''),
      coverUrl: photoUrlOrId(row['cover_url'] as String? ?? ''),
      bio: row['bio'] as String? ?? '',
      role: row['role'] as String? ?? 'listener',
      verified: row['verified'] as bool? ?? false,
      followers: _formatCount(followers),
      following: '0',
    );
  }

  /// Whether [url] looks like a real remote URL (passes through) or a bare
  /// Unsplash id (left as-is; the Avatar widget expands it).
  static String photoUrlOrId(String url) {
    if (url.isEmpty) return '';
    if (url.startsWith('http://') || url.startsWith('https://')) return url;
    return url;
  }

  static String _formatCount(int count) {
    if (count >= 1000000) return '${(count / 1000000).toStringAsFixed(1)}M';
    if (count >= 1000) return '${(count / 1000).toStringAsFixed(1)}K';
    return '$count';
  }

  @override
  Future<ProfileView> getPublicProfile(String username) async {
    final handle = username.replaceFirst('@', '');
    final user = await _client
        .from('profiles')
        .select(
          'id,display_name,username,bio,avatar_url,cover_url,website,country,created_at',
        )
        .eq('username', handle)
        .maybeSingle();
    if (user == null) {
      throw StateError('profile_not_found');
    }
    final roleRow = await _client
        .from('users')
        .select('role')
        .eq('id', user['id'] as String)
        .maybeSingle();
    final creatorRow = await _client
        .from('creator_profiles')
        .select('is_verified')
        .eq('user_id', user['id'] as String)
        .maybeSingle();

    final stats = await getStats(user['id'] as String);

    return ProfileView(
      userId: user['id'] as String,
      displayName: user['display_name'] as String? ?? 'Creator',
      username: user['username'] as String? ?? handle,
      avatarUrl: photoUrlOrId(user['avatar_url'] as String? ?? ''),
      coverUrl: photoUrlOrId(user['cover_url'] as String? ?? ''),
      bio: user['bio'] as String? ?? '',
      website: user['website'] as String? ?? '',
      country: user['country'] as String? ?? '',
      joined: _formatJoined(dbDateTime(user['created_at'])),
      role: roleRow?['role'] as String? ?? 'listener',
      verified: creatorRow?['is_verified'] as bool? ?? false,
      followers: stats.followersLabel,
      following: stats.followingLabel,
    );
  }

  static String _formatJoined(DateTime? date) {
    if (date == null) return '';
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${months[date.month - 1]} ${date.year}';
  }

  @override
  Future<ProfileStats> getStats(String userId) async {
    final row = await _client.rpc(
      'get_profile_stats',
      params: {'p_user_id': userId},
    );
    final map = (row as Map?) ?? const {};
    return ProfileStats(
      followers: (map['followers'] as num?)?.toInt() ?? 0,
      following: (map['following'] as num?)?.toInt() ?? 0,
      podcasts: (map['podcasts'] as num?)?.toInt() ?? 0,
      episodesPublished: (map['episodes_published'] as num?)?.toInt() ?? 0,
      plays: (map['plays'] as num?)?.toInt() ?? 0,
      hoursListened: (map['hours_listened'] as num?)?.toInt() ?? 0,
      episodesPlayed: (map['episodes_played'] as num?)?.toInt() ?? 0,
      playlists: (map['playlists'] as num?)?.toInt() ?? 0,
      likes: (map['likes'] as num?)?.toInt() ?? 0,
      liveSessions: (map['live_sessions'] as num?)?.toInt() ?? 0,
    );
  }

  List<ProfileView> _rowsToViews(List<dynamic> rows) => rows
      .map((r) => _viewFromRow((r as Map).cast<String, dynamic>()))
      .toList();

  @override
  Future<List<ProfileView>> getFollowers(
    String userId, {
    int limit = 25,
    int offset = 0,
  }) async {
    final rows = await _client.rpc(
      'get_followers',
      params: {
        'p_user_id': userId,
        'p_limit': limit,
        'p_offset': offset,
      },
    );
    return _rowsToViews(rows as List);
  }

  @override
  Future<List<ProfileView>> getFollowing(
    String userId, {
    int limit = 25,
    int offset = 0,
  }) async {
    final rows = await _client.rpc(
      'get_following',
      params: {
        'p_user_id': userId,
        'p_limit': limit,
        'p_offset': offset,
      },
    );
    return _rowsToViews(rows as List);
  }

  @override
  Future<List<ProfileView>> searchProfiles(String query) async {
    final rows = await _client.rpc(
      'search_profiles',
      params: {'p_query': query},
    );
    return _rowsToViews(rows as List);
  }

  @override
  Future<LiveRoom?> getLiveRoomForCreator(String creatorUserId) async {
    final row = await _client
        .from('live_audio_rooms')
        .select('"Id","PublicId","Title","Category","ListenerCount","Status"')
        .eq('HostCreatorId', creatorUserId)
        .eq('Status', 'live')
        .order('"StartedAt"', ascending: false)
        .limit(1)
        .maybeSingle();
    if (row == null) return null;
    return LiveRoom(
      id: (row['PublicId'] as num).toInt(),
      title: row['Title'] as String? ?? 'Live Room',
      host: const Creator(
        id: 0,
        name: 'Host',
        handle: '@host',
        avatar: '',
        followers: '',
        category: '',
        verified: false,
        podcasts: 0,
      ),
      category: row['Category'] as String? ?? '',
      listeners: ((row['ListenerCount'] as num?)?.toInt() ?? 0).toString(),
      pinnedMessage: '',
    );
  }

  @override
  Future<void> blockUser(String userId) async {
    await _client.from('user_blocks').insert({
      'blocker_id': _userId,
      'blocked_id': userId,
    });
    // Blocking implies unfollowing — both directions.
    await _client
        .from('user_follows')
        .delete()
        .eq('follower_id', _userId)
        .eq('following_id', userId);
    await _client
        .from('user_follows')
        .delete()
        .eq('follower_id', userId)
        .eq('following_id', _userId);
  }

  @override
  Future<void> unblockUser(String userId) async {
    await _client
        .from('user_blocks')
        .delete()
        .eq('blocker_id', _userId)
        .eq('blocked_id', userId);
  }

  @override
  Future<bool> isBlocked(String userId) async {
    final row = await _client
        .from('user_blocks')
        .select('blocker_id')
        .eq('blocker_id', _userId)
        .eq('blocked_id', userId)
        .maybeSingle();
    return row != null;
  }

  @override
  Future<void> reportUser(String userId, String reason) async {
    try {
      await _client.from('user_reports').insert({
        'reporter_id': _userId,
        'reported_id': userId,
        'reason': reason,
      });
    } on PostgrestException catch (e) {
      // 23505 = already reported; treat as success.
      if (e.code != '23505') rethrow;
    }
  }

  @override
  Future<ProfileEditResult> updateProfile({
    required String displayName,
    required String username,
    required String bio,
  }) async {
    final handle = username.replaceFirst('@', '').trim();
    final patch = <String, dynamic>{
      'display_name': displayName.trim(),
      'username': handle,
      'bio': bio.trim(),
    };
    // Keep `users` (auth metadata mirror) in sync with `profiles`.
    await _client.from('users').update({
      'full_name': displayName.trim(),
      'username': handle,
    }).eq('id', _userId);
    await _client.from('profiles').update(patch).eq('id', _userId);
    return ProfileEditResult(
      displayName: displayName.trim(),
      username: handle,
      bio: bio.trim(),
    );
  }

  @override
  Future<bool> isUsernameAvailable(String username) async {
    final row = await _client
        .from('profiles')
        .select('id')
        .eq('username', username.replaceFirst('@', '').trim())
        .neq('id', _userId)
        .maybeSingle();
    return row == null;
  }
}

// ── Riverpod provider ────────────────────────────────────────────────────

final profileRepositoryProvider = Provider<ProfileRepository>((ref) {
  final client = SupabaseConfig.tryResolveClient();
  if (client != null) {
    return SupabaseProfileRepository(client: client);
  }
  if (!SupabaseConfig.isConfigured) {
    return MockProfileRepository();
  }
  throw StateError(
    'Supabase is configured but the client could not be resolved. '
    'Ensure Supabase.init() completed successfully.',
  );
});
