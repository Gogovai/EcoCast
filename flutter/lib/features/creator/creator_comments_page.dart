import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/avatar.dart';
import '../../core/widgets/glass_container.dart';
import '../../core/widgets/skeleton.dart';
import '../../repositories/creator_comments_repository.dart';

/// Creator comment moderation — every comment left on the creator's episodes,
/// with ownership-checked deletion (the backend only allows removing comments
/// on your own shows).
class CreatorCommentsPage extends ConsumerStatefulWidget {
  const CreatorCommentsPage({super.key});

  @override
  ConsumerState<CreatorCommentsPage> createState() =>
      _CreatorCommentsPageState();
}

class _CreatorCommentsPageState extends ConsumerState<CreatorCommentsPage> {
  List<CreatorComment>? _comments;
  String? _error;
  int _loadRequest = 0;
  final Set<int> _deletingIds = {};
  // A refresh started before deletion may still contain that row.
  final Set<int> _deletedIds = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load();
    });
  }

  Future<void> _load() async {
    final request = ++_loadRequest;
    setState(() => _error = null);
    try {
      final comments = await ref
          .read(creatorCommentsRepositoryProvider)
          .getComments();
      if (!mounted || request != _loadRequest) return;
      setState(
        () => _comments = comments
            .where((comment) => !_deletedIds.contains(comment.id))
            .toList(),
      );
    } catch (_) {
      if (!mounted || request != _loadRequest) return;
      if (_comments == null) {
        setState(() => _error = 'Could not load comments.');
      } else {
        _showFeedback('Could not refresh comments. Pull down to try again.');
      }
    }
  }

  Future<void> _delete(CreatorComment comment) async {
    if (_deletingIds.contains(comment.id)) return;
    setState(() => _deletingIds.add(comment.id));
    try {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Delete comment?'),
          content: Text(
            'Remove ${comment.authorName}\'s comment on "${comment.episodeTitle}"?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: TextButton.styleFrom(foregroundColor: AppColors.coral),
              child: const Text('Delete'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
      final removed = await ref
          .read(creatorCommentsRepositoryProvider)
          .deleteComment(comment.id);
      if (!mounted) return;
      if (removed) {
        setState(() {
          _deletedIds.add(comment.id);
          _comments = _comments?.where((c) => c.id != comment.id).toList();
        });
        _showFeedback('Comment deleted from "${comment.episodeTitle}"');
      } else {
        _showFeedback('Comment was not deleted. Refresh and try again.');
      }
    } catch (_) {
      if (!mounted) return;
      _showFeedback('Could not delete the comment. Try again.');
    } finally {
      if (mounted) setState(() => _deletingIds.remove(comment.id));
    }
  }

  void _showFeedback(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textPrimary = AppColors.textPrimary;
    final textSecondary = AppColors.textSecondary;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded, color: textPrimary),
          onPressed: () => context.pop(),
        ),
        title: Text(
          'Comment moderation',
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.titleS,
            fontWeight: FontWeight.w700,
            color: textPrimary,
          ),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            onPressed: _load,
            tooltip: 'Refresh comments',
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 800),
          child: switch ((_comments, _error)) {
            (null, null) => ListView(
              physics: const NeverScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: const [
                SkeletonListRow(),
                SkeletonListRow(),
                SkeletonListRow(),
                SkeletonListRow(),
                SkeletonListRow(),
              ],
            ),
            (_, String err) => _buildError(
              err,
              isDark,
              textPrimary,
              textSecondary,
            ),
            (final comments?, _) when comments.isEmpty => _buildEmpty(
              isDark,
              textPrimary,
              textSecondary,
            ),
            (final comments?, _) => _buildList(
              comments,
              isDark,
              textPrimary,
              textSecondary,
            ),
          },
        ),
      ),
    );
  }

  Widget _buildError(
    String error,
    bool isDark,
    Color textPrimary,
    Color textSecondary,
  ) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.cloud_off_rounded, size: 44, color: textSecondary),
          const SizedBox(height: AppSpacing.m),
          Text(
            error,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.body,
              fontWeight: FontWeight.w600,
              color: textPrimary,
            ),
          ),
          const SizedBox(height: AppSpacing.l),
          FilledButton.icon(
            onPressed: _load,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Retry'),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.eco,
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmpty(bool isDark, Color textPrimary, Color textSecondary) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.forum_outlined,
            size: 64,
            color: textPrimary.withValues(alpha: 0.2),
          ),
          const SizedBox(height: AppSpacing.l),
          Text(
            'No comments yet',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.bodyL,
              fontWeight: FontWeight.w600,
              color: textPrimary.withValues(alpha: 0.6),
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Comments on your episodes will appear here.',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.caption,
              color: textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildList(
    List<CreatorComment> comments,
    bool isDark,
    Color textPrimary,
    Color textSecondary,
  ) {
    return RefreshIndicator(
      onRefresh: _load,
      color: AppColors.eco,
      backgroundColor: AppColors.surface,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppSpacing.xl),
        itemCount: comments.length,
        separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.s),
        itemBuilder: (context, i) {
          final c = comments[i];
          return GlassContainer(
            borderRadius: BorderRadius.circular(AppRadius.m),
            padding: const EdgeInsets.all(AppSpacing.m),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Author + time ────────────────────────────
                Row(
                  children: [
                    Avatar(photoId: c.authorAvatar, size: 32),
                    const SizedBox(width: AppSpacing.s),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            c.authorName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: AppTypography.fontFamily,
                              fontSize: AppTypography.body,
                              fontWeight: FontWeight.w700,
                              color: textPrimary,
                            ),
                          ),
                          Text(
                            'on ${c.episodeTitle} · ${c.timeAgo}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: AppTypography.fontFamily,
                              fontSize: AppTypography.micro,
                              color: textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      key: ValueKey('delete-comment-${c.id}'),
                      onPressed: _deletingIds.contains(c.id)
                          ? null
                          : () => _delete(c),
                      tooltip: 'Delete comment',
                      constraints: const BoxConstraints(
                        minWidth: 44,
                        minHeight: 44,
                      ),
                      icon: _deletingIds.contains(c.id)
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(
                              Icons.delete_outline_rounded,
                              size: 20,
                              color: AppColors.coral,
                            ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.s),
                // ── Body ─────────────────────────────────────
                Text(
                  c.body,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.body,
                    color: textSecondary,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: AppSpacing.s),
                // ── Likes + episode chip ─────────────────────
                Row(
                  children: [
                    const Icon(
                      Icons.favorite_rounded,
                      size: 13,
                      color: AppColors.coral,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '${c.likes}',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.meta,
                        fontWeight: FontWeight.w700,
                        color: textSecondary,
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.s,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.indigo.withValues(alpha: 0x15 / 255),
                        borderRadius: BorderRadius.circular(AppRadius.circle),
                      ),
                      child: Text(
                        'EP ${c.episodePublicId}',
                        style: const TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                          color: AppColors.indigo,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
