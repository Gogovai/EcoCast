import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/animations/app_animations.dart';
import '../../core/router/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/live_badge.dart';
import '../../core/widgets/skeleton.dart';
import '../../repositories/studio_repository.dart';
import '../../repositories/podcast_repository.dart';
import '../../repositories/offline_cache_repository.dart';
import '../home/home_provider.dart' as home;
import '../discover/discover_provider.dart' as discover;
import '../../data/ecocast.dart' show playEpisodeAndOpen;
import '../../repositories/episode_upload_repository.dart';
import 'episode_upload_provider.dart';
import 'studio_data.dart';
import 'live_recording_editor_page.dart';
import '../../core/config/supabase_config.dart';
import 'studio_provider.dart';

/// `1247` → `'1.2K'`, `2300000` → `'2.3M'`.
String _formatCompact(int value) {
  if (value >= 1000000) {
    final m = value / 1000000;
    return '${m >= 10 ? m.round().toString() : m.toStringAsFixed(1)}M';
  }
  if (value >= 1000) {
    final k = value / 1000;
    return '${k >= 10 ? k.round().toString() : k.toStringAsFixed(1)}K';
  }
  return value.toString();
}

// ═══════════════════════════════════════════════════════════════════
// Creator Studio — the central workspace for creators.
//
// Production-quality dashboard with:
//   • Overview stats (plays, followers, subscribers, revenue, wallet)
//   • Quick actions (upload, create, go live, manage, earnings, withdraw)
//   • Pinned analytics with trends
//   • Creator level & verification status
//   • Achievement badges
//   • Latest episodes & live sessions
//   • Drafts & scheduled content
//   • Recent notifications & transactions
// ═══════════════════════════════════════════════════════════════════

class CreatorStudioPage extends ConsumerStatefulWidget {
  const CreatorStudioPage({super.key});

  @override
  ConsumerState<CreatorStudioPage> createState() => _CreatorStudioPageState();
}

class _CreatorStudioPageState extends ConsumerState<CreatorStudioPage>
    with WidgetsBindingObserver {
  StreamSubscription<void>? _changesSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(studioProvider.notifier).loadAll();
    });
    // Realtime: refresh the dashboard when the backend changes.
    final repo = ref.read(studioRepositoryProvider);
    repo.subscribeToChanges();
    _changesSub = repo.onStudioChanges.listen((_) {
      ref.read(studioProvider.notifier).loadAll(showLoader: false);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _changesSub?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Fresh data whenever the app returns to the foreground.
    if (state == AppLifecycleState.resumed) {
      ref.read(studioProvider.notifier).loadAll(showLoader: false);
    }
  }

  Future<void> _refresh() => ref.read(studioProvider.notifier).loadAll();

  Future<void> _playStudioEpisode(StudioEpisode episode) async {
    try {
      final repository = ref.read(podcastRepositoryProvider);
      // Creator Studio has an episode's public ID, not its audio URL. Fetch the
      // full playable record rather than treating the decorative row as media.
      final entry = repository is SupabasePodcastRepository
          ? await repository.getPublishedEpisodeForPlayback(episode.id)
          : (await repository.getNewEpisodes(limit: 100))
                .where((item) => item.episode.id == episode.id)
                .firstOrNull;
      if (!mounted) return;
      if (entry == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('This episode has no playable published audio.'),
          ),
        );
        return;
      }
      await playEpisodeAndOpen(context, ref, entry.podcast, entry.episode);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Something went wrong. Please try again.')),
      );
    }
  }

  Future<void> _confirmDeleteEpisode(StudioEpisode episode) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete episode?'),
        content: Text(
          '"${episode.title}" will be permanently removed. This cannot be undone.',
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
    try {
      final deleted = await ref
          .read(studioRepositoryProvider)
          .deleteEpisode(episode.id);
      if (deleted) {
        // A successful database DELETE is authoritative. Previously only the
        // Studio list refreshed, leaving a cached Discover/New Episodes list
        // showing already-removed episodes for the rest of the app session.
        // Clear cached collections, never users' downloaded media or history.
        final cache = ref.read(offlineCacheRepositoryProvider);
        try {
          await Future.wait([
            cache.remove(CacheArea.home, CacheArea.singleKey),
            cache.remove(CacheArea.discover, 'discover'),
            cache.clearArea(CacheArea.episodes),
          ]);
        } catch (error) {
          debugPrint('[studio] stale cache cleanup failed: $error');
        }

        // The creator may navigate away while asynchronous cache eviction
        // is in progress. Do not access a disposed Riverpod WidgetRef.
        if (!mounted) return;
        // Refresh every affected UI section, including the active Discover
        // screen; avoid a full app restart to make a deletion visible.
        ref.invalidate(home.homeCacheProvider);
        ref.invalidate(discover.discoverCacheProvider);
        ref.invalidate(home.newEpisodesProvider);
        ref.invalidate(home.continueListeningProvider);
        ref.invalidate(home.recentlyPlayedProvider);
        ref.invalidate(home.recommendationsProvider);
        ref.invalidate(home.homeHeroProvider);
        ref.invalidate(discover.discoverShelvesProvider);
        ref.invalidate(discover.trendingProvider);
        ref.invalidate(discover.personalFeedProvider);
      }
      await ref.read(studioProvider.notifier).loadAll(showLoader: false);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            deleted ? 'Deleted "${episode.title}"' : 'Episode not found.',
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not delete the episode.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(studioProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = AppColors.background;

    // Initial load — never stuck: failures land in the error view below.
    if (state.isLoading && state.overview == null) {
      return Scaffold(backgroundColor: bg, body: const _StudioSkeleton());
    }
    if (state.error != null && state.overview == null) {
      return Scaffold(
        backgroundColor: bg,
        body: _buildErrorView(state, isDark),
      );
    }

    // Dashboard search filters the content sections client-side.
    final q = state.searchQuery;
    final episodes = q.isEmpty
        ? state.latestEpisodes
        : state.latestEpisodes
              .where((e) => _matches(q, e.title) || _matches(q, e.podcast))
              .toList();
    final liveSessions = q.isEmpty
        ? state.latestLiveSessions
        : state.latestLiveSessions
              .where((s) => _matches(q, s.title) || _matches(q, s.category))
              .toList();
    final drafts = q.isEmpty
        ? state.drafts
        : state.drafts.where((e) => _matches(q, e.title)).toList();
    final scheduled = q.isEmpty
        ? state.scheduled
        : state.scheduled.where((e) => _matches(q, e.title)).toList();
    final notifications = q.isEmpty
        ? state.notifications
        : state.notifications
              .where((n) => _matches(q, n.title) || _matches(q, n.body))
              .toList();
    final transactions = q.isEmpty
        ? state.transactions
        : state.transactions.where((t) => _matches(q, t.description)).toList();

    final nothingFound =
        q.isNotEmpty &&
        episodes.isEmpty &&
        liveSessions.isEmpty &&
        drafts.isEmpty &&
        scheduled.isEmpty &&
        notifications.isEmpty &&
        transactions.isEmpty;

    return Scaffold(
      backgroundColor: bg,
      body: RefreshIndicator(
        onRefresh: _refresh,
        color: AppColors.eco,
        backgroundColor: AppColors.surface,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            // ── Header ──────────────────────────────────────
            SliverToBoxAdapter(child: _buildHeader(state, isDark)),
            // ── Dashboard search ────────────────────────────
            SliverToBoxAdapter(child: _buildSearch(state, isDark, context)),
            // ── Overview stats grid ─────────────────────────
            SliverToBoxAdapter(child: _buildOverviewStats(state, isDark)),
            // ── Quick actions ───────────────────────────────
            SliverToBoxAdapter(child: _buildQuickActions(state, isDark)),
            // ── Creator level + verification ────────────────
            SliverToBoxAdapter(child: _buildCreatorLevel(state, isDark)),
            // ── Pinned analytics ────────────────────────────
            SliverToBoxAdapter(child: _buildPinnedAnalytics(state, isDark)),
            // ── Weekly chart ────────────────────────────────
            SliverToBoxAdapter(child: _buildWeeklyChart(state, isDark)),
            // ── Latest episodes ─────────────────────────────
            SliverToBoxAdapter(
              child: _buildLatestEpisodes(state, isDark, episodes: episodes),
            ),
            // ── Latest live sessions ────────────────────────
            SliverToBoxAdapter(
              child: _buildLatestLiveSessions(
                state,
                isDark,
                sessions: liveSessions,
              ),
            ),
            // ── Achievements ────────────────────────────────
            SliverToBoxAdapter(child: _buildAchievements(state, isDark)),
            // ── Drafts & Scheduled ──────────────────────────
            SliverToBoxAdapter(
              child: _buildDraftsScheduled(
                state,
                isDark,
                drafts: drafts,
                scheduled: scheduled,
              ),
            ),
            // ── Notifications ───────────────────────────────
            SliverToBoxAdapter(
              child: _buildNotifications(
                state,
                isDark,
                notifications: notifications,
              ),
            ),
            // ── Transactions ────────────────────────────────
            SliverToBoxAdapter(
              child: _buildTransactions(
                state,
                isDark,
                transactions: transactions,
              ),
            ),
            if (nothingFound)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  child: Container(
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(AppRadius.l),
                    ),
                    padding: const EdgeInsets.all(AppSpacing.l),
                    child: Column(
                      children: [
                        Icon(
                          Icons.search_off_rounded,
                          size: 40,
                          color: AppColors.textTertiary,
                        ),
                        const SizedBox(height: AppSpacing.m),
                        Text(
                          'No results for "${state.searchQuery}"',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: AppTypography.body,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          'Try a different title, tag or transaction.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: AppTypography.caption,
                            color: AppColors.textTertiary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            // ── Bottom padding ──────────────────────────────
            const SliverToBoxAdapter(child: SizedBox(height: 120)),
          ],
        ),
      ),
    );
  }

  bool _matches(String q, String text) => text.toLowerCase().contains(q);

  Widget _buildErrorView(StudioState state, bool isDark) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.cloud_off_rounded,
              size: 44,
              color: AppColors.textTertiary,
            ),
            const SizedBox(height: AppSpacing.m),
            Text(
              'Unable to load your dashboard',
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.body,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              state.error ?? 'Something went wrong.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.caption,
                color: AppColors.textTertiary,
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
      ),
    );
  }

  Widget _buildSearch(StudioState state, bool isDark, BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.xs,
        AppSpacing.xl,
        AppSpacing.m,
      ),
      child: TextField(
        onChanged: (v) => ref.read(studioProvider.notifier).setSearchQuery(v),
        textInputAction: TextInputAction.search,
        style: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: AppTypography.body,
          color: AppColors.textPrimary,
        ),
        decoration: InputDecoration(
          hintText: 'Search your content, notifications…',
          hintStyle: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.body,
            color: AppColors.textDim,
          ),
          prefixIcon: Icon(
            Icons.search_rounded,
            color: AppColors.textSecondary,
            size: 20,
          ),
          suffixIcon: state.searchQuery.isEmpty
              ? null
              : IconButton(
                  icon: Icon(
                    Icons.cancel_rounded,
                    size: 18,
                    color: AppColors.textTertiary,
                  ),
                  onPressed: () =>
                      ref.read(studioProvider.notifier).setSearchQuery(''),
                ),
          filled: true,
          fillColor: AppColors.containerFill,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.m,
            vertical: AppSpacing.s,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(AppRadius.l),
            borderSide: BorderSide(color: AppColors.border, width: 1),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(AppRadius.l),
            borderSide: const BorderSide(color: AppColors.eco, width: 1),
          ),
        ),
      ),
    );
  }

  // ── Header ────────────────────────────────────────────────────────

  Widget _buildHeader(StudioState state, bool isDark) {
    final overview = state.overview;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.xl,
        AppSpacing.xl,
        AppSpacing.m,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // Title is Flexible so it never overflows the row when the
              // verification badge is wide (narrow phones / test fonts) —
              // it ellipsizes instead of pushing the badge off-screen.
              Flexible(
                child: Text(
                  'Creator Studio',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.headlineS,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -1,
                    color: isDark
                        ? AppColors.darkTextPrimary
                        : AppColors.lightTextPrimary,
                  ),
                ),
              ),
              const Spacer(),
              // ── Verification badge ──────────────────────────
              if (state.verificationStatus?.isVerified == true)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.s,
                    vertical: AppSpacing.xxs,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.eco.withValues(alpha: 0x15 / 255),
                    borderRadius: BorderRadius.circular(AppRadius.circle),
                    border: Border.all(
                      color: AppColors.eco.withValues(alpha: 0.4),
                    ),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.verified_rounded,
                        size: 14,
                        color: AppColors.ecoLight,
                      ),
                      SizedBox(width: 4),
                      Text(
                        'Verified',
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: AppTypography.micro,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ecoLight,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.s),
          // ── Wallet + Revenue row ─────────────────────────────
          Row(
            children: [
              _WalletPill(
                label: 'Wallet',
                value: overview?.walletBalance ?? '\$0',
                icon: Icons.account_balance_wallet_rounded,
                color: AppColors.gold,
              ),
              const SizedBox(width: AppSpacing.s),
              _WalletPill(
                label: 'Revenue',
                value: overview?.revenue ?? '\$0',
                icon: Icons.trending_up_rounded,
                color: AppColors.ecoLight,
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── Overview stats grid ───────────────────────────────────────────

  Widget _buildOverviewStats(StudioState state, bool isDark) {
    final stats = state.overview?.stats ?? [];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
      child: GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 180,
          mainAxisSpacing: AppSpacing.s,
          crossAxisSpacing: AppSpacing.s,
          mainAxisExtent: 52 + MediaQuery.textScalerOf(context).scale(64),
        ),
        itemCount: stats.length,
        itemBuilder: (context, i) => _StatTile(stat: stats[i]),
      ),
    );
  }

  // ── Quick actions ─────────────────────────────────────────────────

  Future<void> _previewDraft(int id) async {
    try {
      final client = SupabaseConfig.tryResolveClient();
      final owner = client?.auth.currentUser?.id;
      if (client == null || owner == null) throw StateError('Sign in');
      final row = await client.from('episodes').select('AudioUrl')
          .eq('PublicId', id).eq('CreatorId', owner).eq('Status', 'draft').single();
      final locator = row['AudioUrl'] as String?;
      if (locator == null || !locator.startsWith('recording-drafts/')) throw StateError('Unavailable');
      if (!mounted) return;
      await showModalBottomSheet<void>(
        context: context, showDragHandle: true,
        builder: (_) => SafeArea(child: RecordingPreview(locator: locator)),
      );
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No private preview is available for this draft.')),
      );
    }
  }

  Future<void> _managePodcasts() async {
    final podcasts = ref.read(episodeUploadRepositoryProvider).getMyPodcasts();
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: FutureBuilder(
          future: podcasts,
          builder: (_, snapshot) {
            if (snapshot.hasError) {
              return ListTile(
                title: const Text('Could not load podcasts'),
                trailing: TextButton(
                  onPressed: () {
                    Navigator.pop(sheet);
                    _managePodcasts();
                  },
                  child: const Text('Retry'),
                ),
              );
            }
            if (!snapshot.hasData) return const LinearProgressIndicator();
            final shows = snapshot.requireData;
            return ListView.builder(
              shrinkWrap: true,
              itemCount: shows.length + 1,
              itemBuilder: (_, index) {
                if (index == 0) {
                  return ListTile(
                    leading: const Icon(Icons.add_circle_outline),
                    title: const Text('Create podcast'),
                    onTap: () {
                      Navigator.pop(sheet);
                      context.push(AppRoutes.podcastUpload);
                    },
                  );
                }
                final show = shows[index - 1];
                return ListTile(
                  leading: const Icon(Icons.podcasts),
                  title: Text(
                    show.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: () {
                    Navigator.pop(sheet);
                    context.push(
                      AppRoutes.podcast.replaceFirst(
                        ':id',
                        show.publicId.toString(),
                      ),
                    );
                  },
                  trailing: IconButton(
                    tooltip: 'Add episode',
                    icon: const Icon(Icons.add_circle_outline),
                    onPressed: () {
                      Navigator.pop(sheet);
                      ref
                          .read(episodeUploadProvider.notifier)
                          .selectPodcast(show.id, availableShows: shows);
                      context.push(AppRoutes.episodeUpload);
                    },
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }

  Widget _buildQuickActions(StudioState state, bool isDark) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.l,
        AppSpacing.xl,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionTitle(title: 'Quick Actions'),
          const SizedBox(height: AppSpacing.m),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 1000
                  ? 4
                  : constraints.maxWidth >= 650
                  ? 3
                  : 2;
              return GridView.count(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: columns,
                mainAxisSpacing: AppSpacing.s,
                crossAxisSpacing: AppSpacing.s,
                mainAxisExtent: 64 + MediaQuery.textScalerOf(context).scale(52),
                children: [
                  _ActionTile(
                    icon: Icons.upload_rounded,
                    label: 'Upload\nPodcast',
                    color: AppColors.eco,
                    onTap: () => context.push(AppRoutes.podcastUpload),
                  ),
                  _ActionTile(
                    icon: Icons.mic_rounded,
                    label: 'Create\nEpisode',
                    color: AppColors.coral,
                    onTap: () => context.push(AppRoutes.episodeUpload),
                  ),
                  _ActionTile(
                    icon: Icons.live_tv_rounded,
                    label: 'Go\nLive',
                    color: AppColors.coralHot,
                    onTap: () => context.push(AppRoutes.live),
                  ),
                  _ActionTile(
                    icon: Icons.library_music_rounded,
                    label: 'Manage\nPodcasts',
                    color: AppColors.indigo,
                    onTap: _managePodcasts,
                  ),
                  _ActionTile(
                    icon: Icons.attach_money_rounded,
                    label: 'View\nEarnings',
                    color: AppColors.gold,
                    onTap: () => context.push(AppRoutes.analytics),
                  ),
                  _ActionTile(
                    icon: Icons.account_balance_wallet_rounded,
                    label: 'Withdraw',
                    color: AppColors.ecoLight,
                    onTap: () => context.push(AppRoutes.withdrawal),
                  ),
                  _ActionTile(
                    icon: Icons.comment_rounded,
                    label: 'Manage\nComments',
                    color: AppColors.sky,
                    onTap: () => context.push(AppRoutes.creatorComments),
                  ),
                  _ActionTile(
                    icon: Icons.people_rounded,
                    label: 'Manage\nFollowers',
                    color: AppColors.violet,
                    onTap: () => context.push(AppRoutes.creatorFollowers),
                  ),
                  _ActionTile(
                    icon: Icons.favorite_rounded,
                    label: 'Patron\nProgram',
                    color: AppColors.coral,
                    onTap: () => context.push(AppRoutes.patronProgram),
                  ),
                  _ActionTile(
                    icon: Icons.campaign_rounded,
                    label: 'Ad\nMarketplace',
                    color: AppColors.indigo,
                    onTap: () => context.push(AppRoutes.adMarketplace),
                  ),
                  _ActionTile(
                    icon: Icons.groups_rounded,
                    label: 'Fan\nClub',
                    color: AppColors.violet,
                    onTap: () => context.push(AppRoutes.fanClub),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  // ── Creator level + verification ──────────────────────────────────

  Widget _buildCreatorLevel(StudioState state, bool isDark) {
    final level = state.creatorLevel;
    if (level == null) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.section,
        AppSpacing.xl,
        0,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.l),
        ),
        padding: const EdgeInsets.all(AppSpacing.mPlus),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(level.icon, size: 20, color: level.color),
                const SizedBox(width: AppSpacing.s),
                Expanded(
                  child: Text(
                    'Level ${level.level} — ${level.title}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.body,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.s),
                Text(
                  '${level.xp} / ${level.xpToNext} XP',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.meta,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.s),
            // ── XP progress bar ────────────────────────────────
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.circle),
              child: LinearProgressIndicator(
                value: level.progress,
                minHeight: 8,
                backgroundColor: AppColors.cardBorder,
                valueColor: AlwaysStoppedAnimation<Color>(level.color),
              ),
            ),
            const SizedBox(height: AppSpacing.s),
            // ── Verification status ────────────────────────────
            Row(
              children: [
                Icon(
                  state.verificationStatus?.isVerified == true
                      ? Icons.verified_rounded
                      : Icons.help_outline_rounded,
                  size: 16,
                  color: state.verificationStatus?.isVerified == true
                      ? AppColors.ecoLight
                      : AppColors.textTertiary,
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    'Verification: ${state.verificationStatus?.level ?? 'Unknown'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.meta,
                      fontWeight: FontWeight.w500,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.s),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.s,
                    vertical: AppSpacing.xxs,
                  ),
                  decoration: BoxDecoration(
                    color: level.color.withValues(alpha: 0x15 / 255),
                    borderRadius: BorderRadius.circular(AppRadius.circle),
                  ),
                  child: Text(
                    '${state.verificationStatus?.badge ?? ''} Badge',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.micro,
                      fontWeight: FontWeight.w700,
                      color: level.color,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ── Pinned analytics ──────────────────────────────────────────────

  Widget _buildPinnedAnalytics(StudioState state, bool isDark) {
    if (state.pinnedAnalytics.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.section,
        AppSpacing.xl,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _SectionTitle(title: 'Pinned Analytics'),
          const SizedBox(height: AppSpacing.m),
          Row(
            children: [
              for (var i = 0; i < state.pinnedAnalytics.length; i++) ...[
                if (i > 0) const SizedBox(width: AppSpacing.s),
                Expanded(
                  child: _AnalyticsTile(analytics: state.pinnedAnalytics[i]),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  // ── Weekly chart ──────────────────────────────────────────────────

  Widget _buildWeeklyChart(StudioState state, bool isDark) {
    if (state.weeklyAnalytics.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.section,
        AppSpacing.xl,
        0,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.l),
        ),
        padding: const EdgeInsets.all(AppSpacing.mPlus),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _SectionTitle(title: 'Weekly Plays'),
            const SizedBox(height: AppSpacing.m),
            SizedBox(
              height: 120,
              child: _MiniChart(data: state.weeklyAnalytics),
            ),
          ],
        ),
      ),
    );
  }

  // ── Latest episodes ───────────────────────────────────────────────

  Widget _buildLatestEpisodes(
    StudioState state,
    bool isDark, {
    required List<StudioEpisode> episodes,
  }) {
    if (episodes.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.section,
        AppSpacing.xl,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _SectionTitle(title: 'Latest Episodes'),
          const SizedBox(height: AppSpacing.m),
          for (var i = 0; i < episodes.length; i++) ...[
            if (i > 0) const SizedBox(height: AppSpacing.s),
            _EpisodeRow(
              episode: episodes[i],
              onPlay: () => _playStudioEpisode(episodes[i]),
              onDelete: () => _confirmDeleteEpisode(episodes[i]),
            ),
          ],
        ],
      ),
    );
  }

  // ── Latest live sessions ──────────────────────────────────────────

  Widget _buildLatestLiveSessions(
    StudioState state,
    bool isDark, {
    required List<StudioLiveSession> sessions,
  }) {
    if (sessions.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.section,
        AppSpacing.xl,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _SectionTitle(title: 'Latest Live Sessions'),
          const SizedBox(height: AppSpacing.m),
          for (var i = 0; i < sessions.length; i++) ...[
            if (i > 0) const SizedBox(height: AppSpacing.s),
            _LiveSessionRow(session: sessions[i]),
          ],
        ],
      ),
    );
  }

  // ── Achievements ──────────────────────────────────────────────────

  Widget _buildAchievements(StudioState state, bool isDark) {
    if (state.achievements.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, AppSpacing.section, 0, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
            child: const _SectionTitle(title: 'Achievements'),
          ),
          const SizedBox(height: AppSpacing.m),
          SizedBox(
            height: 100,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
              itemCount: state.achievements.length,
              separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.s),
              itemBuilder: (context, i) {
                return _AchievementBadge(achievement: state.achievements[i]);
              },
            ),
          ),
        ],
      ),
    );
  }

  // ── Drafts & Scheduled ────────────────────────────────────────────

  Widget _buildDraftsScheduled(
    StudioState state,
    bool isDark, {
    required List<StudioEpisode> drafts,
    required List<StudioEpisode> scheduled,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.section,
        AppSpacing.xl,
        0,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Drafts ──────────────────────────────────────────
          Expanded(
            child: _ContentSection(
              title: 'Drafts',
              icon: Icons.edit_note_rounded,
              count: drafts.length,
              items: drafts
                  .map(
                    (e) => _MiniEpisodeRow(
                      episode: e,
                      onEdit: e.isLiveRecording
                          ? () => context.push(
                              AppRoutes.liveRecordingEditor.replaceFirst(
                                ':id',
                                '${e.id}',
                              ),
                            )
                          : () => _previewDraft(e.id),
                      onDelete: () => _confirmDeleteEpisode(e),
                    ),
                  )
                  .toList(),
            ),
          ),
          const SizedBox(width: AppSpacing.m),
          // ── Scheduled ──────────────────────────────────────
          Expanded(
            child: _ContentSection(
              title: 'Scheduled',
              icon: Icons.schedule_rounded,
              count: scheduled.length,
              items: scheduled
                  .map(
                    (e) => _MiniEpisodeRow(
                      episode: e,
                      onDelete: () => _confirmDeleteEpisode(e),
                    ),
                  )
                  .toList(),
            ),
          ),
        ],
      ),
    );
  }

  // ── Notifications ─────────────────────────────────────────────────

  Widget _buildNotifications(
    StudioState state,
    bool isDark, {
    required List<StudioNotification> notifications,
  }) {
    if (notifications.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.section,
        AppSpacing.xl,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _SectionTitle(title: 'Recent Notifications'),
          const SizedBox(height: AppSpacing.m),
          Container(
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(AppRadius.l),
            ),
            padding: const EdgeInsets.all(AppSpacing.m),
            child: Column(
              children: [
                for (var i = 0; i < notifications.length; i++) ...[
                  if (i > 0)
                    Container(height: 1, color: AppColors.rowSeparator),
                  _NotificationRow(notification: notifications[i]),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Transactions ──────────────────────────────────────────────────

  Widget _buildTransactions(
    StudioState state,
    bool isDark, {
    required List<StudioTransaction> transactions,
  }) {
    if (transactions.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.section,
        AppSpacing.xl,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _SectionTitle(title: 'Recent Transactions'),
          const SizedBox(height: AppSpacing.m),
          Container(
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(AppRadius.l),
            ),
            padding: const EdgeInsets.all(AppSpacing.m),
            child: Column(
              children: [
                for (var i = 0; i < transactions.length; i++) ...[
                  if (i > 0)
                    Container(height: 1, color: AppColors.rowSeparator),
                  _TransactionRow(transaction: transactions[i]),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Sub-widgets
// ═══════════════════════════════════════════════════════════════════

/// Section title.
class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: TextStyle(
        fontFamily: AppTypography.fontFamily,
        fontSize: AppTypography.section,
        fontWeight: FontWeight.w700,
        color: AppColors.textPrimary,
      ),
    );
  }
}

/// Wallet pill.
class _WalletPill extends StatelessWidget {
  const _WalletPill({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.m),
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.m,
          vertical: AppSpacing.s,
        ),
        child: Row(
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(width: AppSpacing.s),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.micro,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textTertiary,
                  ),
                ),
                Text(
                  value,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.body,
                    fontWeight: FontWeight.w800,
                    color: color,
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

/// Stat tile.
class _StatTile extends StatelessWidget {
  const _StatTile({required this.stat});

  final StudioStat stat;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.m),
      ),
      padding: const EdgeInsets.all(AppSpacing.s),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(stat.icon, size: 20, color: stat.color),
          const SizedBox(height: 4),
          Text(
            stat.value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.body,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
          Text(
            stat.label,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: AppColors.textTertiary,
            ),
          ),
          if (stat.change != null) ...[
            const SizedBox(height: 2),
            Text(
              stat.change!,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: stat.changePositive
                    ? AppColors.ecoLight
                    : AppColors.coral,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Action tile.
class _ActionTile extends StatefulWidget {
  const _ActionTile({
    required this.icon,
    required this.label,
    required this.color,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback? onTap;

  @override
  State<_ActionTile> createState() => _ActionTileState();
}

class _ActionTileState extends State<_ActionTile> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap?.call();
      },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? 0.92 : 1.0,
        duration: AppAnimations.press,
        child: Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadius.m),
            border: Border.all(color: AppColors.border),
          ),
          padding: const EdgeInsets.all(AppSpacing.s),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: widget.color.withValues(alpha: 0x15 / 255),
                  shape: BoxShape.circle,
                ),
                child: Icon(widget.icon, size: 18, color: widget.color),
              ),
              const SizedBox(height: 4),
              Text(
                widget.label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary,
                  height: 1.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Analytics tile.
class _AnalyticsTile extends StatelessWidget {
  const _AnalyticsTile({required this.analytics});

  final PinnedAnalytics analytics;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.m),
      ),
      padding: const EdgeInsets.all(AppSpacing.s),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(analytics.icon, size: 16, color: analytics.color),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                decoration: BoxDecoration(
                  color: analytics.trendUp
                      ? AppColors.eco.withValues(alpha: 0x15 / 255)
                      : AppColors.coral.withValues(alpha: 0x15 / 255),
                  borderRadius: BorderRadius.circular(AppRadius.xs),
                ),
                child: Text(
                  analytics.trend,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: analytics.trendUp
                        ? AppColors.ecoLight
                        : AppColors.coral,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            analytics.value,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.titleS,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
          Text(
            analytics.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: AppColors.textTertiary,
            ),
          ),
        ],
      ),
    );
  }
}

/// Mini bar chart.
class _MiniChart extends StatelessWidget {
  const _MiniChart({required this.data});

  final List<AnalyticsPoint> data;

  @override
  Widget build(BuildContext context) {
    final maxVal = data.fold<double>(0, (a, b) => a > b.value ? a : b.value);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (var i = 0; i < data.length; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Text(
                  _formatCompact(data[i].value.round()),
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: 8,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textTertiary,
                  ),
                ),
                const SizedBox(height: 4),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 600),
                  curve: Curves.easeOutCubic,
                  height: maxVal > 0 ? (data[i].value / maxVal) * 80 : 0,
                  decoration: BoxDecoration(
                    color: AppColors.ecoLight,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  data[i].label,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textTertiary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// Episode row.
class _EpisodeRow extends StatelessWidget {
  const _EpisodeRow({required this.episode, this.onPlay, this.onDelete});

  final StudioEpisode episode;
  final VoidCallback? onPlay;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.m),
      ),
      padding: const EdgeInsets.all(AppSpacing.s),
      child: Row(
        children: [
          // ── Play icon ───────────────────────────────────────
          IconButton(
            onPressed: onPlay,
            tooltip: 'Play episode',
            icon: const Icon(Icons.play_arrow_rounded),
            iconSize: 22,
            color: AppColors.coral,
            style: IconButton.styleFrom(
              backgroundColor: AppColors.coral.withValues(alpha: 0x15 / 255),
            ),
          ),
          const SizedBox(width: AppSpacing.m),
          // ── Title + podcast ─────────────────────────────────
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  episode.title,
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
                  '${episode.podcast} · ${episode.duration}',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.micro,
                    fontWeight: FontWeight.w500,
                    color: AppColors.textTertiary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.s),
          // ── Plays ───────────────────────────────────────────
          Text(
            _formatCompact(episode.plays),
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.meta,
              fontWeight: FontWeight.w700,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(width: 4),
          Icon(
            Icons.play_circle_outline_rounded,
            size: 12,
            color: AppColors.textTertiary,
          ),
          // ── Delete ──────────────────────────────────────────
          if (onDelete != null)
            IconButton(
              onPressed: onDelete,
              visualDensity: VisualDensity.compact,
              icon: const Icon(
                Icons.delete_outline_rounded,
                size: 18,
                color: AppColors.coral,
              ),
              tooltip: 'Delete episode',
            ),
        ],
      ),
    );
  }
}

/// Live session row.
class _LiveSessionRow extends StatelessWidget {
  const _LiveSessionRow({required this.session});

  final StudioLiveSession session;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.m),
      ),
      padding: const EdgeInsets.all(AppSpacing.s),
      child: Row(
        children: [
          // ── LIVE badge or recording ─────────────────────────
          if (session.isRecording)
            const LiveBadge()
          else
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.s,
                vertical: AppSpacing.xxs,
              ),
              decoration: BoxDecoration(
                color: AppColors.eco.withValues(alpha: 0x15 / 255),
                borderRadius: BorderRadius.circular(AppRadius.s),
              ),
              child: const Text(
                'ENDED',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.micro,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ecoLight,
                ),
              ),
            ),
          const SizedBox(width: AppSpacing.m),
          // ── Title + category ────────────────────────────────
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  session.title,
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
                  '${session.category} · ${session.duration}',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.micro,
                    fontWeight: FontWeight.w500,
                    color: AppColors.textTertiary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.s),
          // ── Peak listeners ──────────────────────────────────
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.people_outline_rounded,
                size: 12,
                color: AppColors.textTertiary,
              ),
              const SizedBox(width: 3),
              Text(
                _formatCompact(session.peakListeners),
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.meta,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Achievement badge.
class _AchievementBadge extends StatelessWidget {
  const _AchievementBadge({required this.achievement});

  final StudioAchievement achievement;

  @override
  Widget build(BuildContext context) {
    final unlocked = achievement.isUnlocked;
    return SizedBox(
      width: 80,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // ── Icon ────────────────────────────────────────────
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: unlocked
                  ? achievement.color.withValues(alpha: 0x20 / 255)
                  : AppColors.surfaceSoft,
              shape: BoxShape.circle,
              border: Border.all(
                color: unlocked
                    ? achievement.color.withValues(alpha: 0.5)
                    : AppColors.cardBorder,
              ),
            ),
            child: Icon(
              achievement.icon,
              size: 22,
              color: unlocked
                  ? achievement.color
                  : AppColors.textTertiary.withValues(alpha: 0.5),
            ),
          ),
          const SizedBox(height: 4),
          // ── Progress bar (if in-progress) ──────────────────
          if (!unlocked && achievement.maxProgress != null) ...[
            SizedBox(
              width: 60,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.circle),
                child: LinearProgressIndicator(
                  value: achievement.progressPercent,
                  minHeight: 4,
                  backgroundColor: AppColors.rowSeparator,
                  valueColor: AlwaysStoppedAnimation<Color>(achievement.color),
                ),
              ),
            ),
            const SizedBox(height: 2),
          ],
          // ── Title ──────────────────────────────────────────
          Text(
            achievement.title,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: unlocked ? AppColors.textPrimary : AppColors.textTertiary,
            ),
          ),
        ],
      ),
    );
  }
}

/// Content section (Drafts / Scheduled).
class _ContentSection extends StatelessWidget {
  const _ContentSection({
    required this.title,
    required this.icon,
    required this.count,
    required this.items,
  });

  final String title;
  final IconData icon;
  final int count;
  final List<Widget> items;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.l),
      ),
      padding: const EdgeInsets.all(AppSpacing.m),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: AppColors.textSecondary),
              const SizedBox(width: AppSpacing.xs),
              Text(
                title,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.meta,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: AppColors.cardBorder,
                  borderRadius: BorderRadius.circular(AppRadius.circle),
                ),
                child: Text(
                  '$count',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s),
          if (items.isEmpty)
            Text(
              'No items',
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.caption,
                color: AppColors.textTertiary,
              ),
            )
          else
            ...items,
        ],
      ),
    );
  }
}

/// Mini episode row.
class _MiniEpisodeRow extends StatelessWidget {
  const _MiniEpisodeRow({required this.episode, this.onDelete, this.onEdit});

  final StudioEpisode episode;
  final VoidCallback? onDelete;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: Row(
        children: [
          Icon(
            episode.isScheduled ? Icons.schedule_rounded : Icons.edit_rounded,
            size: 14,
            color: AppColors.textTertiary,
          ),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Text(
              episode.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.caption,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          if (episode.scheduledFor != null)
            Text(
              _formatDate(episode.scheduledFor!),
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: 11,
                color: AppColors.textTertiary,
              ),
            ),
          if (onEdit != null) ...[
            const SizedBox(width: AppSpacing.xs),
            Tooltip(
              message: episode.isLiveRecording ? 'Review live recording and choose destination' : 'Play draft',
              child: InkWell(
                key: ValueKey(episode.isLiveRecording ? 'review-live-recording-${episode.id}' : 'preview-draft-${episode.id}'),
                onTap: onEdit,
                borderRadius: BorderRadius.circular(AppRadius.xs),
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Icon(
                    episode.isLiveRecording ? Icons.edit_note_rounded : Icons.play_circle_outline,
                    size: 20,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ),
          ],
          if (onDelete != null)
            InkWell(
              onTap: onDelete,
              borderRadius: BorderRadius.circular(AppRadius.xs),
              child: Padding(
                padding: const EdgeInsets.all(2),
                child: Icon(
                  Icons.close_rounded,
                  size: 14,
                  color: AppColors.coral,
                ),
              ),
            ),
        ],
      ),
    );
  }

  String _formatDate(DateTime dt) {
    final now = DateTime.now();
    final diff = dt.difference(now);
    if (diff.inDays == 0) return 'Today';
    if (diff.inDays == 1) return 'Tomorrow';
    if (diff.inDays < 7) return '${diff.inDays}d';
    return '${dt.month}/${dt.day}';
  }
}

/// Notification row.
class _NotificationRow extends StatelessWidget {
  const _NotificationRow({required this.notification});

  final StudioNotification notification;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: notification.color.withValues(alpha: 0x15 / 255),
              shape: BoxShape.circle,
            ),
            child: Icon(notification.icon, size: 16, color: notification.color),
          ),
          const SizedBox(width: AppSpacing.s),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  notification.title,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.caption,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                Text(
                  notification.body,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.micro,
                    color: AppColors.textTertiary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.s),
          Text(
            notification.timeAgo,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: 11,
              color: AppColors.textTertiary,
            ),
          ),
        ],
      ),
    );
  }
}

/// Transaction row.
class _TransactionRow extends StatelessWidget {
  const _TransactionRow({required this.transaction});

  final StudioTransaction transaction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: transaction.color.withValues(alpha: 0x15 / 255),
              shape: BoxShape.circle,
            ),
            child: Icon(transaction.icon, size: 16, color: transaction.color),
          ),
          const SizedBox(width: AppSpacing.s),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  transaction.description,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.caption,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
                Text(
                  transaction.date,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.micro,
                    color: AppColors.textTertiary,
                  ),
                ),
              ],
            ),
          ),
          Text(
            transaction.amount,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.meta,
              fontWeight: FontWeight.w700,
              color: transaction.isPositive
                  ? AppColors.ecoLight
                  : AppColors.coral,
            ),
          ),
        ],
      ),
    );
  }
}

/// Skeleton loading state for Creator Studio dashboard.
class _StudioSkeleton extends StatelessWidget {
  const _StudioSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: const [
        // Header skeleton
        SkeletonBlock(width: 200, height: 24),
        SizedBox(height: 8),
        SkeletonBlock(width: 140, height: 14),
        SizedBox(height: 20),
        // Search bar skeleton
        SkeletonBlock(height: 44, radius: AppRadius.m),
        SizedBox(height: 20),
        // KPI stat cards skeleton
        Row(
          children: [
            Expanded(child: SkeletonBlock(height: 80, radius: AppRadius.l)),
            SizedBox(width: 12),
            Expanded(child: SkeletonBlock(height: 80, radius: AppRadius.l)),
          ],
        ),
        SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: SkeletonBlock(height: 80, radius: AppRadius.l)),
            SizedBox(width: 12),
            Expanded(child: SkeletonBlock(height: 80, radius: AppRadius.l)),
          ],
        ),
        SizedBox(height: 24),
        // Episode list skeleton
        SkeletonBlock(width: 160, height: 18),
        SizedBox(height: 12),
        SkeletonListRow(),
        SkeletonListRow(),
        SkeletonListRow(),
        SkeletonListRow(),
      ],
    );
  }
}
