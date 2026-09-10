import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config/supabase_config.dart';
import '../core/utils/db_parse.dart';

/// A comment left on one of the creator's episodes (moderation view).
class CreatorComment {
  const CreatorComment({
    required this.id,
    required this.episodePublicId,
    required this.episodeTitle,
    required this.body,
    required this.likes,
    required this.createdAt,
    required this.authorName,
    required this.authorAvatar,
  });

  final int id;
  final int episodePublicId;
  final String episodeTitle;
  final String body;
  final int likes;
  final DateTime createdAt;
  final String authorName;
  final String authorAvatar;

  String get timeAgo {
    final diff = DateTime.now().difference(createdAt.toLocal());
    if (diff.inMinutes < 1) return 'now';
    if (diff.inHours < 1) return '${diff.inMinutes}m ago';
    if (diff.inDays < 1) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return '${diff.inDays ~/ 7}w ago';
  }
}

/// Abstract interface for creator-side comment moderation.
abstract class CreatorCommentsRepository {
  /// All comments on the signed-in creator's episodes (newest first).
  Future<List<CreatorComment>> getComments();

  /// Delete a comment — only allowed for comments on the creator's own
  /// episodes (enforced by the backend). Returns true when removed.
  Future<bool> deleteComment(int commentId);
}

/// Mock implementation (demo mode / widget tests).
class MockCreatorCommentsRepository implements CreatorCommentsRepository {
  final List<CreatorComment> _comments = [
    CreatorComment(
      id: 1,
      episodePublicId: 1,
      episodeTitle: 'GPT-5 and What Comes Next',
      body: 'This episode completely changed my perspective on AI!',
      likes: 24,
      createdAt: DateTime.now().subtract(const Duration(hours: 2)),
      authorName: 'Priya Nair',
      authorAvatar: '1438761681033-6461ffad8d80',
    ),
    CreatorComment(
      id: 2,
      episodePublicId: 1,
      episodeTitle: 'GPT-5 and What Comes Next',
      body: 'Great discussion. Would love to hear more about the ethics.',
      likes: 18,
      createdAt: DateTime.now().subtract(const Duration(hours: 5)),
      authorName: 'Kenji Tanaka',
      authorAvatar: '1472099645785-5658abf4ff4e',
    ),
    CreatorComment(
      id: 3,
      episodePublicId: 2,
      episodeTitle: 'The Future of Work',
      body: 'I shared this with my whole team. So valuable!',
      likes: 12,
      createdAt: DateTime.now().subtract(const Duration(days: 1)),
      authorName: 'James Wilson',
      authorAvatar: '1507003211169-0a1dd7228f2d',
    ),
  ];

  @override
  Future<List<CreatorComment>> getComments() async {
    await Future.delayed(const Duration(milliseconds: 50));
    return List.of(_comments);
  }

  @override
  Future<bool> deleteComment(int commentId) async {
    await Future.delayed(const Duration(milliseconds: 60));
    final before = _comments.length;
    _comments.removeWhere((c) => c.id == commentId);
    return _comments.length < before;
  }
}

/// Supabase-backed implementation using the `get_creator_comments` and
/// `delete_episode_comment` RPCs (ownership enforced server-side).
class SupabaseCreatorCommentsRepository implements CreatorCommentsRepository {
  SupabaseCreatorCommentsRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  @override
  Future<List<CreatorComment>> getComments() async {
    final result = await _client.rpc('get_creator_comments', params: {
      'p_limit': 100,
    });
    if (result is! List) return const [];
    return result.whereType<Map>().map((row) {
      return CreatorComment(
        id: (row['id'] as num).toInt(),
        episodePublicId: (row['episode_public_id'] as num).toInt(),
        episodeTitle: row['episode_title'] as String? ?? '',
        body: row['body'] as String? ?? '',
        likes: (row['likes'] as num?)?.toInt() ?? 0,
        createdAt: dbDateTime(row['created_at']) ?? DateTime.now(),
        authorName: row['author_name'] as String? ?? 'Listener',
        authorAvatar: row['author_avatar'] as String? ?? '',
      );
    }).toList();
  }

  @override
  Future<bool> deleteComment(int commentId) async {
    final result = await _client.rpc('delete_episode_comment', params: {
      'p_comment_id': commentId,
    });
    return result == true;
  }
}

// ── Riverpod provider ────────────────────────────────────────────────

final creatorCommentsRepositoryProvider =
    Provider<CreatorCommentsRepository>((ref) {
  final client = SupabaseConfig.tryResolveClient();
  if (client != null) {
    return SupabaseCreatorCommentsRepository(client: client);
  }
  if (!SupabaseConfig.isConfigured) {
    return MockCreatorCommentsRepository();
  }
  throw StateError(
    'Supabase is configured but the client could not be resolved. '
    'Ensure Supabase.init() completed successfully.',
  );
});
