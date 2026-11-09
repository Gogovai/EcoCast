import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/avatar.dart';
import '../../core/widgets/skeleton.dart';
import '../../repositories/authentication_repository.dart';
import '../../repositories/community_repository.dart';

/// Community feed (Podbean 2025 §37) — lives inside the Live tab. Rendered
/// body-only by the router inside a [DetailScaffold].
class CommunityPage extends ConsumerStatefulWidget {
  const CommunityPage({super.key, this.initialPostId});

  /// When supplied by a shared /post/:id link, load that specific post.
  final String? initialPostId;

  @override
  ConsumerState<CommunityPage> createState() => _CommunityPageState();
}

class _CommunityPageState extends ConsumerState<CommunityPage> {
  bool _loading = true;
  String? _error;
  List<CommunityPost> _posts = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  CommunityRepository get _repo => ref.read(communityRepositoryProvider);

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final postId = widget.initialPostId;
      final List<CommunityPost> posts;
      if (postId == null) {
        posts = await _repo.feed();
      } else {
        final post = await _repo.findById(postId);
        posts = post == null ? <CommunityPost>[] : <CommunityPost>[post];
      }
      if (!mounted) return;
      setState(() => _posts = posts);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _toggleLike(CommunityPost post) async {
    // Optimistic flip so the tap feels instant.
    final index = _posts.indexWhere((p) => p.id == post.id);
    if (index == -1) return;
    final optimistic = _posts[index].copyWith(
      likedByMe: !post.likedByMe,
      likeCount: post.likeCount + (post.likedByMe ? -1 : 1),
    );
    setState(() => _posts[index] = optimistic);
    try {
      final liked = await _repo.toggleLike(post);
      if (!mounted) return;
      final i = _posts.indexWhere((p) => p.id == post.id);
      if (i != -1) {
        setState(() {
          _posts[i] = _posts[i].copyWith(likedByMe: liked);
        });
      }
    } catch (_) {
      // Roll back on failure.
      if (!mounted) return;
      final i = _posts.indexWhere((p) => p.id == post.id);
      if (i != -1) setState(() => _posts[i] = post);
    }
  }

  Future<void> _openComposer() async {
    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _PostComposerSheet(),
    );
    if (created == true) await _load();
  }

  Future<void> _togglePin(CommunityPost post) async {
    try {
      await _repo.setPinned(post.id, !post.isPinned);
    } catch (_) {}
    await _load();
  }

  Future<void> _openReplies(CommunityPost post) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _RepliesSheet(post: post),
    );
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: const [
          SkeletonBlock(width: 160, height: 18),
          SizedBox(height: 16),
          SkeletonListRow(),
          SkeletonListRow(),
          SkeletonListRow(),
          SkeletonListRow(),
          SkeletonListRow(),
        ],
      );
    }
    if (_error != null) {
      return _ErrorState(message: _error!, onRetry: _load);
    }
    return RefreshIndicator(
      onRefresh: _load,
      color: AppColors.amber,
      backgroundColor: AppColors.surface,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.l,
          AppSpacing.l,
          AppSpacing.l,
          AppSpacing.xxxl,
        ),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'COMMUNITY',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.caption,
                    fontWeight: FontWeight.w700,
                    letterSpacing: AppTypography.trackingWider,
                    color: AppColors.textTertiary,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: _openComposer,
                icon: const Icon(Icons.add_rounded,
                    size: 18, color: AppColors.amber),
                label: const Text(
                  'New post',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.caption,
                    fontWeight: FontWeight.w700,
                    color: AppColors.amber,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s),
          if (_posts.isEmpty)
            widget.initialPostId == null
                ? const _EmptyFeed()
                : const Padding(
                    padding: EdgeInsets.symmetric(vertical: 36),
                    child: Center(child: Text('This post is unavailable or has been removed.')),
                  )
          else
            for (final post in _posts) ...[
              _PostCard(
                post: post,
                onLike: () => _toggleLike(post),
                onReply: () => _openReplies(post),
                onPin: () => _togglePin(post),
              ),
              const SizedBox(height: AppSpacing.m),
            ],
        ],
      ),
    );
  }
}

class _PostCard extends ConsumerWidget {
  const _PostCard({
    required this.post,
    required this.onLike,
    required this.onReply,
    required this.onPin,
  });

  final CommunityPost post;
  final VoidCallback onLike;
  final VoidCallback onReply;
  final VoidCallback onPin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isMine = ref.read(currentUserProvider)?.id == post.authorId;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.m),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.l),
        border: Border.all(
          color: post.isPinned ? AppColors.amberLine : AppColors.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (post.isPinned) ...[
            Row(
              children: const [
                Icon(Icons.push_pin_rounded,
                    size: 13, color: AppColors.amber),
                SizedBox(width: 4),
                Text(
                  'PINNED',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.micro,
                    fontWeight: FontWeight.w800,
                    letterSpacing: AppTypography.trackingWide,
                    color: AppColors.amber,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.s),
          ],
          Row(
            children: [
              Avatar(photoId: post.authorAvatar, size: 36),
              const SizedBox(width: AppSpacing.s),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      post.authorName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.body,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    Text(
                      _timeAgo(post.createdAt),
                      style: const TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.meta,
                        color: AppColors.textTertiary,
                      ),
                    ),
                  ],
                ),
              ),
              if (isMine)
                IconButton(
                  tooltip: post.isPinned ? 'Unpin' : 'Pin',
                  icon: Icon(
                    post.isPinned
                        ? Icons.push_pin
                        : Icons.push_pin_outlined,
                    size: 18,
                    color: AppColors.textTertiary,
                  ),
                  onPressed: onPin,
                ),
            ],
          ),
          if (post.body != null && post.body!.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.m),
            Text(
              post.body!,
              style: const TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.bodyL,
                height: 1.45,
                color: AppColors.textPrimary,
              ),
            ),
          ],
          if (post.pollOptions.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.m),
            for (final option in post.pollOptions)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: AppSpacing.xs),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.m,
                  vertical: AppSpacing.s,
                ),
                decoration: BoxDecoration(
                  color: AppColors.inputFill,
                  borderRadius: BorderRadius.circular(AppRadius.m),
                ),
                child: Text(
                  option,
                  style: const TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.caption,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
          ],
          const SizedBox(height: AppSpacing.s),
          Row(
            children: [
              _ActionButton(
                icon: post.likedByMe
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
                label: '${post.likeCount}',
                active: post.likedByMe,
                onTap: onLike,
              ),
              const SizedBox(width: AppSpacing.l),
              _ActionButton(
                icon: Icons.mode_comment_outlined,
                label: '${post.replyCount}',
                active: false,
                onTap: onReply,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = active ? AppColors.amber : AppColors.textSecondary;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Row(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.caption,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyFeed extends StatelessWidget {
  const _EmptyFeed();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        vertical: AppSpacing.xxxl,
        horizontal: AppSpacing.l,
      ),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.l),
      ),
      child: Column(
        children: [
          const Icon(Icons.forum_outlined,
              size: 40, color: AppColors.textTertiary),
          const SizedBox(height: AppSpacing.m),
          Text(
            'No posts yet',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.titleM,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Be the first to share an update with the community.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.caption,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline_rounded, color: AppColors.coral),
            const SizedBox(height: AppSpacing.m),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.body,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.l),
            TextButton(onPressed: onRetry, child: const Text('Try again')),
          ],
        ),
      ),
    );
  }
}

class _PostComposerSheet extends ConsumerStatefulWidget {
  const _PostComposerSheet();

  @override
  ConsumerState<_PostComposerSheet> createState() => _PostComposerSheetState();
}

class _PostComposerSheetState extends ConsumerState<_PostComposerSheet> {
  final TextEditingController _body = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _body.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_body.text.trim().isEmpty) {
      setState(() => _error = 'Write something first.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(communityRepositoryProvider)
          .create(postType: 'text', body: _body.text.trim());
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        decoration: const BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppRadius.group),
          ),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.l),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'New post',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.headlineS,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: AppSpacing.m),
                TextField(
                  controller: _body,
                  maxLength: 500,
                  maxLines: 5,
                  minLines: 3,
                  style: const TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.bodyL,
                    color: AppColors.textPrimary,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Share something with your listeners…',
                    hintStyle: const TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.bodyL,
                      color: AppColors.textTertiary,
                    ),
                    filled: true,
                    fillColor: AppColors.inputFill,
                    counterStyle: const TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      color: AppColors.textTertiary,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadius.m),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                if (_error != null) ...[
                  Text(
                    _error!,
                    style: const TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.caption,
                      color: AppColors.coral,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.s),
                ],
                const SizedBox(height: AppSpacing.s),
                FilledButton(
                  onPressed: _busy ? null : _submit,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.amber,
                    foregroundColor: AppColors.onAccent,
                    minimumSize: const Size.fromHeight(
                      AppSpacing.secondaryButtonHeight,
                    ),
                  ),
                  child: _busy
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColors.onAccent,
                          ),
                        )
                      : const Text('Post'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RepliesSheet extends ConsumerStatefulWidget {
  const _RepliesSheet({required this.post});

  final CommunityPost post;

  @override
  ConsumerState<_RepliesSheet> createState() => _RepliesSheetState();
}

class _RepliesSheetState extends ConsumerState<_RepliesSheet> {
  final TextEditingController _reply = TextEditingController();
  bool _loading = true;
  List<CommunityReply> _replies = [];
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _reply.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final replies =
          await ref.read(communityRepositoryProvider).replies(widget.post.id);
      if (mounted) setState(() => _replies = replies);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _send() async {
    final text = _reply.text.trim();
    if (text.isEmpty) return;
    setState(() => _sending = true);
    try {
      await ref
          .read(communityRepositoryProvider)
          .addReply(widget.post.id, text);
      _reply.clear();
      await _load();
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.8,
        ),
        decoration: const BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppRadius.group),
          ),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: AppSpacing.s),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.l),
                child: Text(
                  'Replies',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.titleL,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.s),
              Flexible(
                child: _loading
                    ? const Padding(
                        padding: EdgeInsets.all(AppSpacing.xl),
                        child: Center(
                          child: CircularProgressIndicator(
                            color: AppColors.amber,
                          ),
                        ),
                      )
                    : _replies.isEmpty
                        ? const Padding(
                            padding: EdgeInsets.all(AppSpacing.xl),
                            child: Text(
                              'No replies yet — start the conversation.',
                              style: TextStyle(
                                fontFamily: AppTypography.fontFamily,
                                fontSize: AppTypography.caption,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          )
                        : ListView.builder(
                            shrinkWrap: true,
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.l,
                            ),
                            itemCount: _replies.length,
                            itemBuilder: (context, i) {
                              final r = _replies[i];
                              return Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: AppSpacing.s,
                                ),
                                child: Row(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Avatar(
                                      photoId: r.authorAvatar,
                                      size: 30,
                                    ),
                                    const SizedBox(width: AppSpacing.s),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            r.authorName,
                                            style: const TextStyle(
                                              fontFamily:
                                                  AppTypography.fontFamily,
                                              fontSize: AppTypography.caption,
                                              fontWeight: FontWeight.w700,
                                              color: AppColors.textPrimary,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            r.body,
                                            style: const TextStyle(
                                              fontFamily:
                                                  AppTypography.fontFamily,
                                              fontSize: AppTypography.body,
                                              color: AppColors.textSecondary,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
              ),
              Container(
                padding: const EdgeInsets.all(AppSpacing.m),
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(color: AppColors.border),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _reply,
                        style: const TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: AppTypography.body,
                          color: AppColors.textPrimary,
                        ),
                        decoration: InputDecoration(
                          isDense: true,
                          hintText: 'Add a reply…',
                          hintStyle: const TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: AppTypography.body,
                            color: AppColors.textTertiary,
                          ),
                          filled: true,
                          fillColor: AppColors.inputFill,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppRadius.circle),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.s),
                    IconButton(
                      onPressed: _sending ? null : _send,
                      icon: const Icon(Icons.send_rounded,
                          color: AppColors.amber),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _timeAgo(DateTime time) {
  final diff = DateTime.now().difference(time);
  if (diff.inMinutes < 1) return 'Just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  if (diff.inDays < 7) return '${diff.inDays}d ago';
  return '${(diff.inDays / 7).floor()}w ago';
}
