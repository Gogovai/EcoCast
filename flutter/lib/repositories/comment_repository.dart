import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/utils/db_parse.dart';

import '../core/config/supabase_config.dart';
import 'podcast_repository.dart';

/// A single comment on an episode.
class Comment {
  const Comment({
    required this.id,
    required this.episodeId,
    required this.authorName,
    required this.authorAvatar,
    required this.text,
    required this.timeAgo,
    required this.likes,
  });

  final int id;
  final int episodeId;
  final String authorName;
  final String authorAvatar;
  final String text;
  final String timeAgo;
  final int likes;
}

/// Abstract interface for episode comments.
abstract class CommentRepository {
  /// Comments for an episode.
  Future<List<Comment>> getComments(int episodeId);

  /// Post a new comment.
  Future<void> postComment(int episodeId, String text);

  /// Like a comment.
  Future<void> likeComment(int commentId);

  /// Unlike a comment.
  Future<void> unlikeComment(int commentId);

  /// Reports a comment / live-room message for moderation.
  Future<void> reportComment({
    required String contentId,
    required String contentType,
    String? authorId,
    required String reason,
  });
}

/// Mock implementation.
class MockCommentRepository implements CommentRepository {
  @override
  Future<List<Comment>> getComments(int episodeId) async {
    await Future.delayed(const Duration(milliseconds: 40));
    return [
      Comment(
        id: 1,
        episodeId: episodeId,
        authorName: 'Priya Nair',
        authorAvatar: '1438761681033-6461ffad8d80',
        text: 'This episode completely changed my perspective on AI!',
        timeAgo: '2h',
        likes: 24,
      ),
      Comment(
        id: 2,
        episodeId: episodeId,
        authorName: 'Kenji Tanaka',
        authorAvatar: '1472099645785-5658abf4ff4e',
        text: 'Great discussion. Would love to hear more about the ethical implications.',
        timeAgo: '5h',
        likes: 18,
      ),
      Comment(
        id: 3,
        episodeId: episodeId,
        authorName: 'James Wilson',
        authorAvatar: '1507003211169-0a1dd7228f2d',
        text: 'I shared this with my team. So valuable!',
        timeAgo: '1d',
        likes: 12,
      ),
    ];
  }

  @override
  Future<void> postComment(int episodeId, String text) async {
    await Future.delayed(const Duration(milliseconds: 50));
  }

  @override
  Future<void> likeComment(int commentId) async {
    await Future.delayed(const Duration(milliseconds: 20));
  }

  @override
  Future<void> unlikeComment(int commentId) async {
    await Future.delayed(const Duration(milliseconds: 20));
  }

  @override
  Future<void> reportComment({
    required String contentId,
    required String contentType,
    String? authorId,
    required String reason,
  }) async {
    await Future.delayed(const Duration(milliseconds: 30));
  }
}

// ── Supabase implementation ────────────────────────────────────────────

/// Supabase-backed implementation reading from the `comments` table (joined
/// with `users` for author names / avatars) and keeping `likes_count` in
/// sync via the `toggle_comment_like` RPC.
class SupabaseCommentRepository implements CommentRepository {
  SupabaseCommentRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  String get _userId {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw StateError('CommentRepository requires a signed-in user.');
    }
    return user.id;
  }

  /// Resolves an app-facing episode PublicId to its DB uuid.
  Future<String?> _episodeUuid(int episodePublicId) async {
    final row = await _client
        .from('episodes')
        .select('"Id"')
        .eq('PublicId', episodePublicId)
        .maybeSingle();
    return row?['Id'] as String?;
  }

  @override
  Future<List<Comment>> getComments(int episodeId) async {
    final episodeUuid = await _episodeUuid(episodeId);
    if (episodeUuid == null) return const [];

    final rows = await _client
        .from('comments')
        .select('id,user_id,body,likes_count,created_at')
        .eq('episode_id', episodeUuid)
        .order('created_at', ascending: false)
        .limit(50);

    if (rows.isEmpty) return const [];

    // Resolve author names + avatars in one batched query.
    final userIds = rows
        .map((r) => r['user_id'] as String?)
        .whereType<String>()
        .toSet()
        .toList();
    final authors = <String, Map<String, dynamic>>{};
    if (userIds.isNotEmpty) {
      final userRows = await _client
          .from('users')
          .select('id,full_name,avatar_url')
          .inFilter('id', userIds);
      for (final u in userRows) {
        authors[u['id'] as String] = u;
      }
    }

    return rows.map((row) {
      final author = authors[row['user_id'] as String? ?? ''];
      return Comment(
        id: (row['id'] as num).toInt(),
        episodeId: episodeId,
        authorName: author?['full_name'] as String? ?? 'Listener',
        authorAvatar: photoIdFromUrl(author?['avatar_url'] as String? ?? ''),
        text: row['body'] as String? ?? '',
        timeAgo: _timeAgo(dbDateTime(row['created_at'])),
        likes: (row['likes_count'] as num?)?.toInt() ?? 0,
      );
    }).toList();
  }

  @override
  Future<void> postComment(int episodeId, String text) async {
    final episodeUuid = await _episodeUuid(episodeId);
    if (episodeUuid == null) return;
    await _client.from('comments').insert({
      'episode_id': episodeUuid,
      'user_id': _userId,
      'body': text.trim(),
    });
  }

  @override
  Future<void> likeComment(int commentId) async {
    final isLiked = await _isLiked(commentId);
    if (!isLiked) {
      await _client.rpc('toggle_comment_like', params: {'p_comment_id': commentId});
    }
  }

  @override
  Future<void> unlikeComment(int commentId) async {
    final isLiked = await _isLiked(commentId);
    if (isLiked) {
      await _client.rpc('toggle_comment_like', params: {'p_comment_id': commentId});
    }
  }

  Future<bool> _isLiked(int commentId) async {
    final rows = await _client
        .from('comment_likes')
        .select('comment_id')
        .eq('user_id', _userId)
        .eq('comment_id', commentId)
        .limit(1);
    return rows.isNotEmpty;
  }

  @override
  Future<void> reportComment({
    required String contentId,
    required String contentType,
    String? authorId,
    required String reason,
  }) async {
    await _client.from('comment_reports').upsert(
      {
        'reporter_id': _userId,
        'content_type': contentType,
        'content_id': contentId,
        'author_id': authorId,
        'reason': reason.trim(),
        'status': 'open',
      },
      onConflict: 'reporter_id,content_type,content_id',
    );
  }
}

/// Formats a timestamp like the mock data: `2h`, `5h`, `1d`, `3w`.
String _timeAgo(DateTime? date) {
  if (date == null) return '';
  final diff = DateTime.now().difference(date.toLocal());
  if (diff.inMinutes < 1) return 'now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m';
  if (diff.inHours < 24) return '${diff.inHours}h';
  if (diff.inDays < 7) return '${diff.inDays}d';
  if (diff.inDays < 30) return '${diff.inDays ~/ 7}w';
  return '${diff.inDays ~/ 30}mo';
}

// ── Riverpod providers ────────────────────────────────────────────────

final commentRepositoryProvider = Provider<CommentRepository>((ref) {
  final client = SupabaseConfig.tryResolveClient();
  if (client != null) {
    return SupabaseCommentRepository(client: client);
  }
  if (!SupabaseConfig.isConfigured) {
    return MockCommentRepository();
  }
  throw StateError(
    'Supabase is configured but the client could not be resolved. '
    'Ensure Supabase.init() completed successfully.',
  );
});
