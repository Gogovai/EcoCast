import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/avatar.dart';
import '../../core/widgets/glass_container.dart';
import '../../core/widgets/skeleton.dart';
import '../../features/profile/profile_data.dart';
import '../../repositories/authentication_repository.dart';
import '../../repositories/follow_repository.dart';
import '../../repositories/profile_repository.dart';

/// Creator follower management — the accounts following the signed-in
/// creator, with follow-back toggles and pagination (backend-driven).
class CreatorFollowersPage extends ConsumerStatefulWidget {
  const CreatorFollowersPage({super.key});

  @override
  ConsumerState<CreatorFollowersPage> createState() => _CreatorFollowersPageState();
}

class _CreatorFollowersPageState extends ConsumerState<CreatorFollowersPage> {
  static const _pageSize = 25;

  final List<ProfileView> _followers = [];
  final Set<String> _following = {};
  bool _loading = false;
  bool _hasMore = true;
  String? _error;
  int _offset = 0;
  // Guards against a stale in-flight page appending after a refresh cleared
  // the list (each refresh/load bumps the generation).
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadMore());
  }

  Future<void> _loadMore() async {
    if (_loading || !_hasMore) return;
    final userId = ref.read(currentUserProvider)?.id;
    if (userId == null) return;
    final generation = _generation;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await ref
          .read(profileRepositoryProvider)
          .getFollowers(userId, limit: _pageSize, offset: _offset);
      if (!mounted || generation != _generation) return;
      setState(() {
        _followers.addAll(page);
        _offset += page.length;
        _hasMore = page.length >= _pageSize;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _loading = false;
        _error = 'Could not load followers.';
      });
    }
  }

  Future<void> _refresh() async {
    setState(() {
      _followers.clear();
      _offset = 0;
      _hasMore = true;
      _loading = false;
      _error = null;
      _generation++;
    });
    await _loadMore();
  }

  Future<void> _toggleFollow(ProfileView view) async {
    final repo = ref.read(followRepositoryProvider);
    final isFollowing = _following.contains(view.userId);
    try {
      if (isFollowing) {
        await repo.unfollowUser(view.userId);
      } else {
        await repo.followUser(view.userId);
      }
      if (!mounted) return;
      setState(() {
        if (isFollowing) {
          _following.remove(view.userId);
        } else {
          _following.add(view.userId);
        }
      });
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not update follow state.')),
      );
    }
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
          'Followers',
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.titleS,
            fontWeight: FontWeight.w700,
            color: textPrimary,
          ),
        ),
        centerTitle: true,
      ),
      body: _buildBody(isDark, textPrimary, textSecondary),
    );
  }

  Widget _buildBody(bool isDark, Color textPrimary, Color textSecondary) {
    if (_error != null && _followers.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cloud_off_rounded, size: 44, color: textSecondary),
            const SizedBox(height: AppSpacing.m),
            Text(
              _error!,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.body,
                fontWeight: FontWeight.w600,
                color: textPrimary,
              ),
            ),
            const SizedBox(height: AppSpacing.l),
            FilledButton.icon(
              onPressed: _refresh,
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

    if (_followers.isEmpty && _loading) {
      return ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: const [
          SkeletonListRow(),
          SkeletonListRow(),
          SkeletonListRow(),
          SkeletonListRow(),
          SkeletonListRow(),
          SkeletonListRow(),
        ],
      );
    }

    if (_followers.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.people_outline_rounded,
              size: 64,
              color: textPrimary.withValues(alpha: 0.2),
            ),
            const SizedBox(height: AppSpacing.l),
            Text(
              'No followers yet',
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.bodyL,
                fontWeight: FontWeight.w600,
                color: textPrimary.withValues(alpha: 0.6),
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _refresh,
      color: AppColors.eco,
      backgroundColor: AppColors.surface,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppSpacing.xl),
        itemCount: _followers.length + 1,
        separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.s),
        itemBuilder: (context, i) {
          if (i == _followers.length) {
            return _loading
                ? const Padding(
                    padding: EdgeInsets.all(AppSpacing.m),
                    child: Center(
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.eco,
                        ),
                      ),
                    ),
                  )
                : const SizedBox(height: AppSpacing.m);
          }
          final view = _followers[i];
          return _FollowerRow(
            view: view,
            isFollowing: _following.contains(view.userId),
            textPrimary: textPrimary,
            textSecondary: textSecondary,
            onFollow: () => _toggleFollow(view),
            onOpen: () => context.push(
              AppRoutes.publicProfile.replaceFirst(':username', view.username),
            ),
          );
        },
      ),
    );
  }
}

/// A single follower row with a follow-back toggle.
class _FollowerRow extends StatelessWidget {
  const _FollowerRow({
    required this.view,
    required this.isFollowing,
    required this.textPrimary,
    required this.textSecondary,
    required this.onFollow,
    required this.onOpen,
  });

  final ProfileView view;
  final bool isFollowing;
  final Color textPrimary;
  final Color textSecondary;
  final VoidCallback onFollow;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    return GlassContainer(
      borderRadius: BorderRadius.circular(AppRadius.m),
      padding: const EdgeInsets.all(AppSpacing.m),
      child: Row(
        children: [
          // ── Avatar ─────────────────────────────────────────
          GestureDetector(
            onTap: onOpen,
            child: Avatar(photoId: view.avatarUrl, size: 44),
          ),
          const SizedBox(width: AppSpacing.m),
          // ── Name + handle ──────────────────────────────────
          Expanded(
            child: GestureDetector(
              onTap: onOpen,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          view.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: AppTypography.body,
                            fontWeight: FontWeight.w700,
                            color: textPrimary,
                          ),
                        ),
                      ),
                      if (view.verified) ...[
                        const SizedBox(width: 4),
                        const Icon(
                          Icons.verified_rounded,
                          size: 14,
                          color: AppColors.ecoLight,
                        ),
                      ],
                    ],
                  ),
                  Text(
                    '${view.handle} · ${view.followers} followers',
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
          ),
          const SizedBox(width: AppSpacing.s),
          // ── Follow-back toggle ─────────────────────────────
          _FollowPill(
            isFollowing: isFollowing,
            onTap: onFollow,
          ),
        ],
      ),
    );
  }
}

class _FollowPill extends StatelessWidget {
  const _FollowPill({required this.isFollowing, required this.onTap});

  final bool isFollowing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.m,
          vertical: AppSpacing.xs,
        ),
        decoration: BoxDecoration(
          color: isFollowing
              ? Colors.white.withValues(alpha: 0.06)
              : AppColors.eco,
          borderRadius: BorderRadius.circular(AppRadius.circle),
          border: Border.all(
            color: isFollowing
                ? Colors.white.withValues(alpha: 0.15)
                : Colors.transparent,
          ),
        ),
        child: Text(
          isFollowing ? 'Following' : 'Follow',
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.meta,
            fontWeight: FontWeight.w700,
            color: isFollowing
                ? (Theme.of(context).brightness == Brightness.dark
                    ? AppColors.darkTextSecondary
                    : AppColors.lightTextSecondary)
                : Colors.white,
          ),
        ),
      ),
    );
  }
}
