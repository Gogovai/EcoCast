import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config/supabase_config.dart';
import '../core/utils/db_parse.dart';

/// â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
/// Community feed (Podbean 2025 Â§37) â€” creator posts, likes and replies,
/// surfaced inside the Live tab.
/// â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•

class CommunityPost {
  const CommunityPost({
    required this.id,
    required this.authorId,
    required this.authorName,
    required this.authorAvatar,
    required this.postType,
    this.body,
    this.imageUrl,
    this.episodeId,
    this.roomId,
    this.pollOptions = const [],
    this.isPinned = false,
    this.likeCount = 0,
    this.replyCount = 0,
    this.likedByMe = false,
    required this.createdAt,
  });

  final String id;
  final String authorId;
  final String authorName;
  final String authorAvatar;

  /// text | image | episode | live | poll
  final String postType;
  final String? body;
  final String? imageUrl;
  final int? episodeId;
  final int? roomId;
  final List<String> pollOptions;
  final bool isPinned;
  final int likeCount;
  final int replyCount;
  final bool likedByMe;
  final DateTime createdAt;

  CommunityPost copyWith({bool? likedByMe, int? likeCount, int? replyCount}) {
    return CommunityPost(
      id: id,
      authorId: authorId,
      authorName: authorName,
      authorAvatar: authorAvatar,
      postType: postType,
      body: body,
      imageUrl: imageUrl,
      episodeId: episodeId,
      roomId: roomId,
      pollOptions: pollOptions,
      isPinned: isPinned,
      likeCount: likeCount ?? this.likeCount,
      replyCount: replyCount ?? this.replyCount,
      likedByMe: likedByMe ?? this.likedByMe,
      createdAt: createdAt,
    );
  }
}

class CommunityReply {
  const CommunityReply({
    required this.id,
    required this.postId,
    required this.authorId,
    required this.authorName,
    required this.authorAvatar,
    required this.body,
    required this.createdAt,
  });

  final String id;
  final String postId;
  final String authorId;
  final String authorName;
  final String authorAvatar;
  final String body;
  final DateTime createdAt;
}

abstract class CommunityRepository {
  Future<List<CommunityPost>> feed({int limit = 30, int offset = 0});

  /// Resolve a shared post by ID rather than relying on the newest feed page.
  Future<CommunityPost?> findById(String id);

  Future<void> create({
    required String postType,
    String? body,
    String? imageUrl,
    int? episodeId,
    int? roomId,
    List<String> pollOptions = const [],
  });

  /// Adds or removes the caller's like; returns the new like state.
  Future<bool> toggleLike(CommunityPost post);

  Future<List<CommunityReply>> replies(String postId);

  Future<void> addReply(String postId, String body);

  Future<void> deletePost(String postId);

  Future<void> setPinned(String postId, bool pinned);
}

// â”€â”€ Supabase implementation â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€

class SupabaseCommunityRepository implements CommunityRepository {
  SupabaseCommunityRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  String get _userId {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw StateError('CommunityRepository requires a signed-in user.');
    }
    return user.id;
  }

  /// Best-effort display-name / avatar lookup for a set of author ids.
  Future<Map<String, ({String name, String avatar})>> _profilesFor(
    Set<String> ids,
  ) async {
    if (ids.isEmpty) return const {};
    try {
      final rows = await _client
          .from('profiles')
          .select('id,display_name,username,avatar_url')
          .inFilter('id', ids.toList());
      return {
        for (final row in rows)
          row['id'] as String: (
            name: (row['display_name'] as String?) ??
                (row['username'] as String?) ??
                'Listener',
            avatar: row['avatar_url'] as String? ?? '',
          ),
      };
    } catch (e) {
      debugPrint('[community] profile lookup failed: $e');
      return const {};
    }
  }


  @override
  Future<CommunityPost?> findById(String id) async {
    if (id.isEmpty || id.length > 128) return null;
    final row = await _client
        .from('community_posts')
        .select()
        .eq('id', id)
        .maybeSingle();
    if (row == null) return null;
    final authorId = row['author_id'] as String;
    final profiles = await _profilesFor({authorId});
    var liked = false;
    if (_client.auth.currentUser != null) {
      final mine = await _client
          .from('community_post_likes')
          .select('post_id')
          .eq('post_id', id)
          .eq('user_id', _userId)
          .maybeSingle();
      liked = mine != null;
    }
    return CommunityPost(
      id: row['id'] as String,
      authorId: authorId,
      authorName: profiles[authorId]?.name ?? 'Listener',
      authorAvatar: profiles[authorId]?.avatar ?? '',
      postType: row['post_type'] as String? ?? 'text',
      body: row['body'] as String?,
      imageUrl: row['image_url'] as String?,
      episodeId: (row['episode_id'] as num?)?.toInt(),
      roomId: (row['room_id'] as num?)?.toInt(),
      pollOptions:
          (row['poll_options'] as List<dynamic>?)?.cast<String>() ?? const [],
      isPinned: row['is_pinned'] as bool? ?? false,
      likeCount: (row['like_count'] as num?)?.toInt() ?? 0,
      replyCount: (row['reply_count'] as num?)?.toInt() ?? 0,
      likedByMe: liked,
      createdAt: dbDateTime(row['created_at']) ?? DateTime.now(),
    );
  }

  @override
  Future<List<CommunityPost>> feed({int limit = 30, int offset = 0}) async {
    final rows = await _client
        .from('community_posts')
        .select()
        .order('is_pinned', ascending: false)
        .order('created_at', ascending: false)
        .range(offset, offset + limit - 1);

    final ids = rows.map((r) => r['author_id'] as String).toSet();
    final profiles = await _profilesFor(ids);

    final likes = <String>{};
    final postIds = rows.map((r) => r['id'] as String).toList();
    if (postIds.isNotEmpty) {
      try {
        final mine = await _client
            .from('community_post_likes')
            .select('post_id')
            .eq('user_id', _userId)
            .inFilter('post_id', postIds);
        likes.addAll(mine.map((r) => r['post_id'] as String));
      } catch (_) {
        // Likes are best-effort â€” never block the feed.
      }
    }

    return [
      for (final row in rows)
        CommunityPost(
          id: row['id'] as String,
          authorId: row['author_id'] as String,
          authorName: profiles[row['author_id']]?.name ?? 'Listener',
          authorAvatar: profiles[row['author_id']]?.avatar ?? '',
          postType: row['post_type'] as String? ?? 'text',
          body: row['body'] as String?,
          imageUrl: row['image_url'] as String?,
          episodeId: (row['episode_id'] as num?)?.toInt(),
          roomId: (row['room_id'] as num?)?.toInt(),
          pollOptions:
              (row['poll_options'] as List<dynamic>?)?.cast<String>() ?? const [],
          isPinned: row['is_pinned'] as bool? ?? false,
          likeCount: (row['like_count'] as num?)?.toInt() ?? 0,
          replyCount: (row['reply_count'] as num?)?.toInt() ?? 0,
          likedByMe: likes.contains(row['id'] as String),
          createdAt: dbDateTime(row['created_at']) ?? DateTime.now(),
        ),
    ];
  }

  @override
  Future<void> create({
    required String postType,
    String? body,
    String? imageUrl,
    int? episodeId,
    int? roomId,
    List<String> pollOptions = const [],
  }) async {
    await _client.from('community_posts').insert({
      'author_id': _userId,
      'post_type': postType,
      if (body != null && body.trim().isNotEmpty) 'body': body.trim(),
      'image_url': ?imageUrl,
      'episode_id': ?episodeId,
      'room_id': ?roomId,
      if (pollOptions.isNotEmpty) 'poll_options': pollOptions,
    });
  }

  @override
  Future<bool> toggleLike(CommunityPost post) async {
    final currentlyLiked = post.likedByMe;
    if (currentlyLiked) {
      await _client
          .from('community_post_likes')
          .delete()
          .eq('post_id', post.id)
          .eq('user_id', _userId);
      return false;
    }
    await _client.from('community_post_likes').insert({
      'post_id': post.id,
      'user_id': _userId,
    });
    return true;
  }

  @override
  Future<List<CommunityReply>> replies(String postId) async {
    final rows = await _client
        .from('community_post_replies')
        .select()
        .eq('post_id', postId)
        .order('created_at');
    final profiles = await _profilesFor(
      rows.map((r) => r['author_id'] as String).toSet(),
    );
    return [
      for (final row in rows)
        CommunityReply(
          id: row['id'] as String,
          postId: postId,
          authorId: row['author_id'] as String,
          authorName: profiles[row['author_id']]?.name ?? 'Listener',
          authorAvatar: profiles[row['author_id']]?.avatar ?? '',
          body: row['body'] as String? ?? '',
          createdAt: dbDateTime(row['created_at']) ?? DateTime.now(),
        ),
    ];
  }

  @override
  Future<void> addReply(String postId, String body) async {
    await _client.from('community_post_replies').insert({
      'post_id': postId,
      'author_id': _userId,
      'body': body.trim(),
    });
  }

  @override
  Future<void> deletePost(String postId) async {
    await _client.from('community_posts').delete().eq('id', postId);
  }

  @override
  Future<void> setPinned(String postId, bool pinned) async {
    await _client
        .from('community_posts')
        .update({'is_pinned': pinned}).eq('id', postId);
  }
}

final communityRepositoryProvider = Provider<CommunityRepository>((ref) {
  final client = SupabaseConfig.tryResolveClient();
  if (client != null) return SupabaseCommunityRepository(client: client);
  if (!SupabaseConfig.isConfigured) {
    throw StateError('Supabase is not configured. Build with production credentials.');
  }
  throw StateError('Supabase is configured but unavailable for the community.');
});
