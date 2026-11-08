import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/animations/app_animations.dart';
import '../../core/constants/app_constants.dart';
import '../../core/icons/icon_sizes.dart';
import '../../core/router/app_routes.dart';
import '../../core/share/share_models.dart';
import '../share/widgets/universal_share_sheet.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_gradients.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_shadows.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_network_image.dart';
import '../../core/widgets/avatar.dart';
import '../../core/widgets/category_badge.dart';
import '../../core/widgets/follow_button.dart';
import '../../core/widgets/glass_icon_button.dart';
import '../../core/widgets/live_badge.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/widgets/surface_card.dart';
import '../../repositories/podcast_repository.dart';
import '../../repositories/follow_repository.dart';
import '../home/home_data.dart';
import '../player/player_provider.dart';
import 'podcast_data.dart';

/// Pixel-faithful port of the React `PodcastDetailScreen` (`src/App.tsx`).
///
/// Full-width cover hero with glass back / bookmark / share buttons → creator
/// row (avatar, verified badge, follow) → stats (episodes, plays, duration,
/// followers) → Play Latest Episode + like → expandable description →
/// episode list with download / bookmark / like actions. Fully
/// Supabase-backed: podcasts/episodes from the repository, follows / likes /
/// bookmarks / downloads persisted through the engagement tables. The cover
/// is a shared [Hero] with the home screen's `PodcastCard`, so tapping a card
/// flies the artwork onto this screen.
class PodcastPage extends ConsumerStatefulWidget {
  const PodcastPage({super.key, required this.podcastId});

  final String podcastId;

  @override
  ConsumerState<PodcastPage> createState() => _PodcastPageState();
}

class _PodcastPageState extends ConsumerState<PodcastPage> {
  Podcast? _podcast;
  List<Episode> _episodes = [];
  bool _loading = true;

  bool _liked = false;
  bool _bookmarked = false;
  bool _following = false;
  String _followers = '';

  @override
  void initState() {
    super.initState();
    _loadPodcast();
  }

  Future<void> _loadPodcast() async {
    final repo = ref.read(podcastRepositoryProvider);
    final id = int.tryParse(widget.podcastId) ?? 0;
    try {
      final podcast = await repo.getPodcast(id);
      final episodes = await repo.getEpisodes(id);
      if (!mounted) return;
      setState(() {
        _podcast = podcast;
        _episodes = episodes;
        _loading = false;
      });
    } catch (e) {
      debugPrint('PodcastPage: error loading podcast: $e');
      if (!mounted) return;
      setState(() => _loading = false);
    }
    // Engagement state + follower count (best-effort — the page still works
    // when the session or tables are unavailable).
    try {
      final followRepo = ref.read(followRepositoryProvider);
      final results = await Future.wait([
        repo.isFollowing(id),
        repo.isLiked(id),
        repo.isBookmarked(id),
        followRepo.getFollowerCount(id),
      ]);
      if (!mounted) return;
      setState(() {
        _following = results[0] as bool;
        _liked = results[1] as bool;
        _bookmarked = results[2] as bool;
        _followers = results[3] as String;
      });
    } catch (e) {
      debugPrint('PodcastPage: error loading engagement: $e');
    }
  }

  // ── Pull-to-refresh: reloads podcast + engagement from the API ─────
  Future<void> _onRefresh() => _loadPodcast();

  Future<void> _toggleFollow() async {
    final repo = ref.read(podcastRepositoryProvider);
    final id = int.tryParse(widget.podcastId) ?? 0;
    setState(() => _following = !_following);
    try {
      await repo.toggleFollow(id);
    } catch (e) {
      debugPrint('PodcastPage: follow toggle failed: $e');
      if (mounted) setState(() => _following = !_following);
    }
  }

  Future<void> _toggleLike() async {
    final repo = ref.read(podcastRepositoryProvider);
    final id = int.tryParse(widget.podcastId) ?? 0;
    setState(() => _liked = !_liked);
    try {
      await repo.toggleLike(id);
    } catch (e) {
      debugPrint('PodcastPage: like toggle failed: $e');
      if (mounted) setState(() => _liked = !_liked);
    }
  }

  Future<void> _toggleBookmark() async {
    final repo = ref.read(podcastRepositoryProvider);
    final id = int.tryParse(widget.podcastId) ?? 0;
    setState(() => _bookmarked = !_bookmarked);
    try {
      await repo.toggleBookmark(id);
    } catch (e) {
      debugPrint('PodcastPage: bookmark toggle failed: $e');
      if (mounted) setState(() => _bookmarked = !_bookmarked);
    }
  }

  /// Seed the shared player state with this podcast (+ the tapped episode)
  /// before opening the full player, so the hero flight and mini player sync.
  void _openPlayer([Episode? episode]) {
    final p = _podcast;
    if (p == null) return;
    final ep = episode ?? (_episodes.isNotEmpty ? _episodes.first : null);
    if (ep == null) return;
    ref
        .read(playerProvider.notifier)
        .start(p, ep);
    context.push(AppRoutes.player);
  }

  /// Opens the podcast creator's public profile (never the signed-in user's
  /// own profile — that only opens from the Profile tab).
  void _openCreator(String username) {
    final clean = username.replaceFirst('@', '').trim();
    if (clean.isEmpty) return;
    context.push(
      AppRoutes.publicProfile.replaceFirst(':username', clean),
    );
  }

  void _onShare() {
    final podcast = _podcast;
    if (podcast == null) return;
    showUniversalShare(
      context,
      content: ShareContent.podcast(
        id: podcast.id.toString(),
        title: podcast.title,
        description: podcast.description,
        thumbnailUrl: podcast.cover,
        creatorName: podcast.creator,
        creatorHandle: podcast.creatorUsername,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final text = AppColors.textPrimary;
    final muted = AppColors.textSecondary;

    if (_loading || _podcast == null) {
      return Scaffold(
        backgroundColor:
            AppColors.background,
        body: ListView(
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: const [
            // Cover + title skeleton
            Row(
              children: [
                SkeletonBlock(width: 120, height: 120, radius: AppRadius.m),
                SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SkeletonBlock(width: 180, height: 20),
                      SizedBox(height: 8),
                      SkeletonBlock(width: 120, height: 14),
                      SizedBox(height: 8),
                      SkeletonBlock(width: 100, height: 12),
                    ],
                  ),
                ),
              ],
            ),
            SizedBox(height: 24),
            // Episode rows skeleton
            SkeletonListRow(),
            SkeletonListRow(),
            SkeletonListRow(),
            SkeletonListRow(),
            SkeletonListRow(),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor:
          AppColors.background,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: AppConstants.phoneShellMaxWidth,
          ),
          child: RefreshIndicator(
            color: AppColors.eco,
            backgroundColor:
                AppColors.surface,
            onRefresh: _onRefresh,
            // Episodes are built lazily (SliverList) so a large catalog never
            // builds every row — or fires its per-card engagement requests —
            // at once (that wedged the UI on 80+ episode podcasts).
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverToBoxAdapter(child: _buildHero(isDark)),
                SliverToBoxAdapter(
                  child: _buildInfoTop(isDark, text, muted),
                ),
                if (_episodes.isNotEmpty)
                  SliverToBoxAdapter(
                    child: _buildEpisodesHeader(isDark, text, muted),
                  ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.xl,
                    0,
                    AppSpacing.xl,
                    AppSpacing.xxxl,
                  ),
                  sliver: SliverList.builder(
                    itemCount: _episodes.length,
                    itemBuilder: (context, index) {
                      final episode = _episodes[index];
                      return _EpisodeCard(
                        episode: episode,
                        onPlay: () => _openPlayer(episode),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Full-width cover hero ──────────────────────────────────────────
  Widget _buildHero(bool isDark) {
    final p = _podcast!;
    final topInset = MediaQuery.paddingOf(context).top;

    return SizedBox(
      height: 320,
      width: double.infinity,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Artwork + shared hero flight with the home `PodcastCard`.
          Hero(
            tag: 'podcast-cover-${p.id}',
            child: AppNetworkImage(
              url:
                  'https://images.unsplash.com/photo-${p.cover}?w=860&h=640&fit=crop&auto=format',
            ),
          ),
          // Second hero (same pixels) flies the artwork into the player disc.
          Hero(
            tag: 'player-art-${p.id}',
            child: AppNetworkImage(
              url:
                  'https://images.unsplash.com/photo-${p.cover}?w=860&h=640&fit=crop&auto=format',
            ),
          ),
          // React: `linear-gradient(to bottom, rgba(0,0,0,0.25) 0%, transparent 40%, rgba(0,0,0,0.85) 100%)`.
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: AppGradients.detailScrim,
            ),
          ),
          // Glass back + bookmark + share buttons.
          Positioned(
            top: topInset + AppSpacing.m,
            left: AppSpacing.xl,
            right: AppSpacing.xl,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                GlassIconButton(
                  icon: Icons.arrow_back_rounded,
                  size: 40,
                  onTap: () => context.pop(),
                  semanticsLabel: 'Back',
                ),
                Row(
                  children: [
                    GlassIconButton(
                      icon: _bookmarked
                          ? Icons.bookmark_rounded
                          : Icons.bookmark_border_rounded,
                      size: 38,
                      onTap: _toggleBookmark,
                      semanticsLabel: _bookmarked ? 'Bookmarked' : 'Bookmark',
                    ),
                    const SizedBox(width: AppSpacing.s),
                    GlassIconButton(
                      icon: Icons.ios_share_rounded,
                      size: 38,
                      onTap: _onShare,
                      semanticsLabel: 'Share',
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (p.isLive)
            Positioned(
              top: topInset + AppSpacing.m,
              left: 0,
              right: 0,
              child: const Center(child: LiveBadge()),
            ),
        ],
      ),
    );
  }

  // ── Info: creator, stats, actions, description ─────────────────────
  Widget _buildInfoTop(bool isDark, Color text, Color muted) {
    final p = _podcast!;
    final verified = false;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.xl,
        AppSpacing.xl,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CategoryBadge(label: p.category),
          const SizedBox(height: AppSpacing.sPlus),
          Text(
            p.title,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.titleL,
              fontWeight: FontWeight.w800,
              letterSpacing: AppTypography.trackingTightSmall,
              color: text,
            ),
          ),
          const SizedBox(height: AppSpacing.xsPlus),

          // ── Creator row + Follow ─────────────────────────────
          Row(
            children: [
              Expanded(
                child: Semantics(
                  label: 'View ${p.creator} profile',
                  button: true,
                  child: GestureDetector(
                    onTap: () => _openCreator(p.creatorUsername),
                    behavior: HitTestBehavior.opaque,
                    child: Row(
                      children: [
                        Avatar(photoId: p.creatorAvatar, size: 32),
                        const SizedBox(width: AppSpacing.sPlus),
                        Flexible(
                          child: Text(
                            p.creator,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: AppTypography.fontFamily,
                              fontSize: AppTypography.cardTitle,
                              fontWeight: FontWeight.w600,
                              color: AppColors.eco,
                            ),
                          ),
                        ),
                        if (verified) ...[
                          const SizedBox(width: 4),
                          Semantics(
                            label: 'Verified creator',
                            child: const Icon(
                              Icons.verified_rounded,
                              color: AppColors.eco,
                              size: AppIconSizes.verified,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.s),
              FollowButton(
                following: _following,
                onPressed: _toggleFollow,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.l),

          // ── Stats ────────────────────────────────────────────
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _Stat(
                label: 'Episodes',
                value: '${p.episodes}',
                text: text,
                muted: muted,
              ),
              _Stat(
                label: 'Plays',
                value: p.plays,
                text: text,
                muted: muted,
              ),
              _Stat(
                label: 'Duration',
                value: p.duration,
                text: text,
                muted: muted,
              ),
              _Stat(
                label: 'Followers',
                value: _followers,
                text: text,
                muted: muted,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xl),

          // ── Play latest + like ───────────────────────────────
          Row(
            children: [
              Expanded(child: _PrimaryPlayButton(onTap: _openPlayer)),
              const SizedBox(width: AppSpacing.sPlus),
              Semantics(
                label: _liked ? 'Unlike' : 'Like',
                button: true,
                child: _LikeButton(
                  liked: _liked,
                  onTap: _toggleLike,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xl),

          // ── Description (expand / collapse) ──────────────────
          _ExpandableDescription(text: p.description, isDark: isDark),
          const SizedBox(height: AppSpacing.xxl),

        ],
      ),
    );
  }

  // ── Episodes header (own sliver; the rows are lazily built below) ──
  Widget _buildEpisodesHeader(bool isDark, Color text, Color muted) {
    final p = _podcast!;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.xxl,
        AppSpacing.xl,
        AppSpacing.mPlus,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Text(
            'Episodes',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.section,
              fontWeight: FontWeight.w700,
              color: text,
            ),
          ),
          const SizedBox(width: AppSpacing.s),
          Text(
            '${p.episodes}',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.caption,
              fontWeight: FontWeight.w500,
              color: muted,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Follow button (shared) ─────────────────────────────────────────

// ── Stat block ──────────────────────────────────────────────────────

class _Stat extends StatelessWidget {
  const _Stat({
    required this.label,
    required this.value,
    required this.text,
    required this.muted,
  });

  final String label;
  final String value;
  final Color text;
  final Color muted;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.button,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.3,
            color: text,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.caption,
            fontWeight: FontWeight.w500,
            color: muted,
          ),
        ),
      ],
    );
  }
}

// ── Primary "Play Latest Episode" button ────────────────────────────

class _PrimaryPlayButton extends StatelessWidget {
  const _PrimaryPlayButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Ink(
        height: 52,
        decoration: BoxDecoration(
          gradient: AppGradients.primary,
          borderRadius: BorderRadius.circular(AppRadius.button),
          boxShadow: AppShadows.buttonPrimary(AppColors.eco),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.button),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.play_arrow_rounded,
                color: Colors.white,
                size: 18,
              ),
              const SizedBox(width: 6),
              Text(
                'Play Latest Episode',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.bodyL,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Like button next to play ────────────────────────────────────────

class _LikeButton extends StatelessWidget {
  const _LikeButton({required this.liked, required this.onTap});

  final bool liked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: AppAnimations.toggle,
        width: 52,
        height: 52,
        decoration: BoxDecoration(
          color: liked
              ? AppColors.coral.withValues(alpha: 0x18 / 255)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(AppRadius.button),
          border: Border.all(
            color: liked
                ? AppColors.coral.withValues(alpha: 0x25 / 255)
                : (isDark
                    ? Colors.white.withValues(alpha: 0.10)
                    : Colors.black.withValues(alpha: 0.10)),
          ),
        ),
        child: Icon(
          liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
          color: AppColors.coral,
          size: AppIconSizes.action,
        ),
      ),
    );
  }
}

// ── Expandable description ──────────────────────────────────────────

class _ExpandableDescription extends StatefulWidget {
  const _ExpandableDescription({required this.text, required this.isDark});

  final String text;
  final bool isDark;

  @override
  State<_ExpandableDescription> createState() => _ExpandableDescriptionState();
}

class _ExpandableDescriptionState extends State<_ExpandableDescription> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final muted =
        AppColors.textSecondary;
    const collapsedLines = 3;

    return LayoutBuilder(
      builder: (context, constraints) {
        // Only show the toggle when the text actually overflows 3 lines.
        final painter = TextPainter(
          text: TextSpan(
            text: widget.text,
            style: const TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.body,
              height: 1.7,
            ),
          ),
          maxLines: collapsedLines,
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: constraints.maxWidth);
        final canExpand = painter.didExceedMaxLines;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AnimatedSize(
              duration: AppAnimations.toggle,
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: Text(
                widget.text,
                maxLines: _expanded ? null : collapsedLines,
                overflow:
                    _expanded ? TextOverflow.visible : TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.body,
                  height: 1.7,
                  color: muted,
                ),
              ),
            ),
            if (canExpand) ...[
              const SizedBox(height: AppSpacing.xs),
              Semantics(
                label: _expanded ? 'Show less' : 'Show more',
                button: true,
                child: GestureDetector(
                  onTap: () => setState(() => _expanded = !_expanded),
                  behavior: HitTestBehavior.opaque,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _expanded ? 'Less' : 'More',
                        style: const TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: AppTypography.meta,
                          fontWeight: FontWeight.w700,
                          color: AppColors.eco,
                        ),
                      ),
                      Icon(
                        _expanded
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                        size: AppIconSizes.chevron,
                        color: AppColors.eco,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

// ── Episode card ────────────────────────────────────────────────────

class _EpisodeCard extends ConsumerStatefulWidget {
  const _EpisodeCard({required this.episode, required this.onPlay});

  final Episode episode;
  final VoidCallback onPlay;

  @override
  ConsumerState<_EpisodeCard> createState() => _EpisodeCardState();
}

class _EpisodeCardState extends ConsumerState<_EpisodeCard> {
  bool _downloaded = false;
  bool _bookmarked = false;
  bool _liked = false;

  @override
  void initState() {
    super.initState();
    _loadEngagement();
  }

  /// Loads the real download / bookmark / like state for this episode.
  Future<void> _loadEngagement() async {
    final id = widget.episode.id;
    if (id == null) return;
    final repo = ref.read(podcastRepositoryProvider);
    try {
      final results = await Future.wait([
        repo.isDownloaded(id),
        repo.isEpisodeBookmarked(id),
        repo.isEpisodeLiked(id),
      ]);
      if (!mounted) return;
      setState(() {
        _downloaded = results[0];
        _bookmarked = results[1];
        _liked = results[2];
      });
    } catch (e) {
      debugPrint('EpisodeCard: error loading engagement: $e');
    }
  }

  Future<void> _toggleDownload() async {
    final id = widget.episode.id;
    if (id == null) return;
    final repo = ref.read(podcastRepositoryProvider);
    setState(() => _downloaded = !_downloaded);
    try {
      await repo.toggleDownload(id);
    } catch (e) {
      debugPrint('EpisodeCard: download toggle failed: $e');
      if (mounted) setState(() => _downloaded = !_downloaded);
    }
  }

  Future<void> _toggleBookmark() async {
    final id = widget.episode.id;
    if (id == null) return;
    final repo = ref.read(podcastRepositoryProvider);
    setState(() => _bookmarked = !_bookmarked);
    try {
      await repo.toggleEpisodeBookmark(id);
    } catch (e) {
      debugPrint('EpisodeCard: bookmark toggle failed: $e');
      if (mounted) setState(() => _bookmarked = !_bookmarked);
    }
  }

  Future<void> _toggleLike() async {
    final id = widget.episode.id;
    if (id == null) return;
    final repo = ref.read(podcastRepositoryProvider);
    setState(() => _liked = !_liked);
    try {
      await repo.toggleEpisodeLike(id);
    } catch (e) {
      debugPrint('EpisodeCard: like toggle failed: $e');
      if (mounted) setState(() => _liked = !_liked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final text = AppColors.textPrimary;
    final muted =
        AppColors.textSecondary;

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sPlus),
      child: SurfaceCard(
        padding: const EdgeInsets.all(AppSpacing.mPlus),
        child: Column(
        children: [
          Row(
            children: [
              // React: 44×44 `${ECO}18` number tile.
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.eco.withValues(alpha: 0x18 / 255),
                  borderRadius: BorderRadius.circular(AppRadius.thumb),
                ),
                child: Text(
                  '#${widget.episode.number}',
                  style: const TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.meta,
                    fontWeight: FontWeight.w800,
                    color: AppColors.eco,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.mPlus),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.episode.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.cardTitle,
                        fontWeight: FontWeight.w700,
                        color: text,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${widget.episode.date} · ${widget.episode.duration}'
                      ' · ${widget.episode.plays} plays',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.caption,
                        color: muted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.s),
              // React: 34×34 `${ECO}18` play circle.
              Semantics(
                label: 'Play ${widget.episode.title}',
                button: true,
                child: GestureDetector(
                  onTap: widget.onPlay,
                  child: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.eco.withValues(alpha: 0x18 / 255),
                    ),
                    child: const Icon(
                      Icons.play_arrow_rounded,
                      color: AppColors.eco,
                      size: AppIconSizes.playInline,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.m),
          Divider(
            height: 1,
            thickness: 1,
            color: isDark
                ? Colors.white.withValues(alpha: 0.06)
                : Colors.black.withValues(alpha: 0.05),
          ),
          const SizedBox(height: AppSpacing.s),
          Row(
            children: [
              // Duration (requirement: episode duration).
              Expanded(
                child: Row(
                  children: [
                    Icon(
                      Icons.schedule_rounded,
                      size: AppIconSizes.chevron,
                      color: muted,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      widget.episode.duration,
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.caption,
                        fontWeight: FontWeight.w600,
                        color: muted,
                      ),
                    ),
                  ],
                ),
              ),
              Semantics(
                label: _downloaded ? 'Downloaded' : 'Download',
                button: true,
                child: _IconAction(
                  icon: Icons.download_rounded,
                  activeIcon: Icons.download_done_rounded,
                  active: _downloaded,
                  color: AppColors.eco,
                  onTap: _toggleDownload,
                ),
              ),
              const SizedBox(width: AppSpacing.xsPlus),
              Semantics(
                label: _bookmarked ? 'Bookmarked' : 'Bookmark',
                button: true,
                child: _IconAction(
                  icon: Icons.bookmark_border_rounded,
                  activeIcon: Icons.bookmark_rounded,
                  active: _bookmarked,
                  color: AppColors.eco,
                  onTap: _toggleBookmark,
                ),
              ),
              const SizedBox(width: AppSpacing.xsPlus),
              Semantics(
                label: _liked ? 'Liked' : 'Like',
                button: true,
                child: _IconAction(
                  icon: Icons.favorite_border_rounded,
                  activeIcon: Icons.favorite_rounded,
                  active: _liked,
                  color: AppColors.coral,
                  onTap: _toggleLike,
                ),
              ),
            ],
          ),
        ],
      ),
      ),
    );
  }
}

// ── Small action icon (download / bookmark / like) ──────────────────

class _IconAction extends StatelessWidget {
  const _IconAction({
    required this.icon,
    required this.activeIcon,
    required this.active,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final IconData activeIcon;
  final bool active;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: 44,
        height: 44,
        child: AnimatedContainer(
          duration: AppAnimations.press,
          width: 32,
          height: 32,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active
                ? color.withValues(alpha: 0x18 / 255)
                : (isDark
                    ? Colors.white.withValues(alpha: 0.05)
                    : Colors.black.withValues(alpha: 0.04)),
            borderRadius: BorderRadius.circular(AppRadius.sm),
          ),
          child: Icon(
            active ? activeIcon : icon,
            size: AppIconSizes.compact,
            color: active
                ? color
                : (isDark
                    ? AppColors.darkTextSecondary
                    : AppColors.lightTextSecondary),
          ),
        ),
      ),
    );
  }
}
