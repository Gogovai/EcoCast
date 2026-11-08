import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/config/supabase_config.dart';
import '../core/router/app_routes.dart';
import '../core/share/share_models.dart';
import '../features/share/widgets/universal_share_sheet.dart';
import '../core/theme/app_radius.dart';
import '../core/widgets/skeleton.dart';
import '../data/ecocast.dart';
import '../features/home/home_data.dart';
import '../features/podcast/podcast_data.dart';
import '../features/subscription/subscription_provider.dart';
import '../repositories/payment_repository.dart';
import '../repositories/podcast_upload_repository.dart';
import '../repositories/episode_upload_repository.dart';
import '../repositories/podcast_repository.dart';
import '../responsive/responsive.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../features/home/widgets/mini_player.dart';
import '../features/player/player_provider.dart';

final _podcastProvider = FutureProvider.family<Podcast, int>((ref, id) {
  return ref.watch(podcastRepositoryProvider).getPodcast(id);
});

final _episodesProvider = FutureProvider.family<List<Episode>, int>((ref, id) {
  return ref.watch(podcastRepositoryProvider).getEpisodes(id);
});

final _canManagePodcastProvider = FutureProvider.family<bool, int>((
  ref,
  publicId,
) async {
  final client = SupabaseConfig.tryResolveClient();
  final userId = client?.auth.currentUser?.id;
  if (client == null || userId == null) return false;
  final row = await client
      .from('podcasts')
      .select('CreatorId')
      .eq('PublicId', publicId)
      .maybeSingle();
  return row?['CreatorId'] == userId;
});

Future<void> _confirmDeletePodcast(
  BuildContext context,
  WidgetRef ref,
  int podcastId,
  String title,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Delete podcast?'),
      content: Text(
        '“$title” and its episodes will be permanently deleted. This cannot be undone.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          style: TextButton.styleFrom(foregroundColor: AppColors.coral),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return;
  try {
    await ref.read(podcastUploadRepositoryProvider).deletePodcast('$podcastId');
    ref.invalidate(_podcastProvider(podcastId));
    ref.invalidate(_episodesProvider(podcastId));
    if (!context.mounted) return;
    context.pop();
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('Deleted “$title”.')));
  } catch (error) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Could not delete podcast: $error')));
  }
}

class PodcastDetailsScreen extends ConsumerWidget {
  const PodcastDetailsScreen({super.key, required this.podcastId});

  final int podcastId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final podcastAsync = ref.watch(_podcastProvider(podcastId));
    final episodesAsync = ref.watch(_episodesProvider(podcastId));
    final canManagePodcast =
        ref.watch(_canManagePodcastProvider(podcastId)).value ?? false;
    final podcast = podcastAsync.value;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        child: ResponsiveFrame(
          maxWidth: AppResponsive.maxColumnWidth,
          child: Stack(
            children: [
              Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        GlassIconButton(
                          icon: Icons.chevron_left,
                          iconSize: 24,
                          color: AppColors.textPrimary,
                          onTap: () => context.pop(),
                        ),
                        Row(
                          children: [
                            GlassIconButton(
                              icon: Icons.ios_share_outlined,
                              color: AppColors.textPrimary,
                              onTap: podcast == null
                                  ? null
                                  : () => showUniversalShare(
                                      context,
                                      content: ShareContent.podcast(
                                        id: podcast.id.toString(),
                                        title: podcast.title,
                                        description: podcast.description,
                                        thumbnailUrl: podcast.cover,
                                        creatorName: podcast.creator,
                                        creatorHandle: podcast.creatorUsername,
                                      ),
                                    ),
                            ),
                            SizedBox(width: 12),
                            GlassIconButton(
                              icon: Icons.more_horiz,
                              color: AppColors.textPrimary,
                              onTap: canManagePodcast && podcast != null
                                  ? () => _confirmDeletePodcast(
                                      context,
                                      ref,
                                      podcastId,
                                      podcast.title,
                                    )
                                  : null,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: podcastAsync.isLoading && podcast == null
                        ? ListView(
                            physics: const NeverScrollableScrollPhysics(),
                            padding: const EdgeInsets.all(16),
                            children: const [
                              Center(
                                child: SkeletonBlock(
                                  width: 160,
                                  height: 160,
                                  radius: AppRadius.l,
                                ),
                              ),
                              SizedBox(height: 16),
                              Center(
                                child: SkeletonBlock(width: 200, height: 22),
                              ),
                              SizedBox(height: 8),
                              Center(
                                child: SkeletonBlock(width: 140, height: 14),
                              ),
                              SizedBox(height: 24),
                              SkeletonListRow(),
                              SkeletonListRow(),
                              SkeletonListRow(),
                              SkeletonListRow(),
                            ],
                          )
                        : ListView(
                            padding: const EdgeInsets.only(bottom: 132),
                            children: [
                              if (podcast != null)
                                _PodcastHero(
                                  podcast: podcast,
                                  onCreatorTap: () {
                                    final username = podcast.creatorUsername;
                                    if (username.isNotEmpty) {
                                      context.push(
                                        AppRoutes.publicProfile.replaceFirst(
                                          ':username',
                                          username,
                                        ),
                                      );
                                    }
                                  },
                                ),
                              if (podcast != null) ...[
                                _TagsAndDescription(podcast: podcast),
                                _EpisodeTabs(
                                  podcast: podcast,
                                  episodes: episodesAsync.value ?? const [],
                                  canManage: canManagePodcast,
                                ),
                              ],
                            ],
                          ),
                  ),
                ],
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: MiniPlayer(
                  onOpen: () => context.push(AppRoutes.player),
                  onClose: () => ref.read(playerProvider.notifier).stop(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PodcastHero extends ConsumerWidget {
  const _PodcastHero({required this.podcast, required this.onCreatorTap});

  final Podcast podcast;
  final VoidCallback onCreatorTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(podcastRepositoryProvider);
    final following =
        ref.watch(_isFollowingProvider(podcast.id)).value ?? false;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      child: Column(
        children: [
          Container(
            width: 192,
            height: 192,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(32),
              border: Border.all(color: AppColors.border),
              boxShadow: [
                BoxShadow(
                  color: AppColors.evergreen.withValues(alpha: 0.2),
                  blurRadius: 32,
                  offset: const Offset(0, 16),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(32),
              child: Image.network(
                artworkUrl(podcast.cover, width: 400),
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) =>
                    ColoredBox(color: AppColors.surfaceSubtle),
              ),
            ),
          ),
          const SizedBox(height: 24),
          Text(
            podcast.title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AppFonts.display,
              fontSize: 24,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          GestureDetector(
            onTap: onCreatorTap,
            child: Text(
              podcast.creator,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: AppColors.evergreenBright,
              ),
            ),
          ),
          const SizedBox(height: 24),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _StatBlock(value: podcast.plays, label: 'PLAYS'),
              const SizedBox(width: 24, child: _VertDivider()),
              _StatBlock(value: '${podcast.episodes}', label: 'EPISODES'),
            ],
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: () async {
                    await repo.toggleFollow(podcast.id);
                    if (context.mounted) {
                      ref.invalidate(_isFollowingProvider(podcast.id));
                    }
                  },
                  child: Container(
                    height: 48,
                    decoration: BoxDecoration(
                      color: following ? AppColors.border : Colors.white,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          following ? Icons.check : Icons.add,
                          size: 18,
                          color: following
                              ? AppColors.textPrimary
                              : Colors.black,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          following ? 'Following' : 'Follow',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: following
                                ? AppColors.textPrimary
                                : Colors.black,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: GestureDetector(
                  onTap: () async {
                    await repo.toggleFollow(podcast.id);
                    if (context.mounted) {
                      ref.invalidate(_isFollowingProvider(podcast.id));
                    }
                  },
                  child: Container(
                    height: 48,
                    decoration: BoxDecoration(
                      color: AppColors.evergreen,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.notifications_none,
                          size: 18,
                          color: Colors.white,
                        ),
                        SizedBox(width: 8),
                        Text(
                          'Subscribe',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

final _isFollowingProvider = FutureProvider.family<bool, int>((ref, id) {
  return ref.watch(podcastRepositoryProvider).isFollowing(id);
});

class _StatBlock extends StatelessWidget {
  const _StatBlock({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.5,
            color: AppColors.textTertiary,
          ),
        ),
      ],
    );
  }
}

class _VertDivider extends StatelessWidget {
  const _VertDivider();

  @override
  Widget build(BuildContext context) {
    return Container(width: 1, height: 32, color: AppColors.border);
  }
}

class _TagsAndDescription extends StatelessWidget {
  const _TagsAndDescription({required this.podcast});

  final Podcast podcast;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              PillBadge(
                label: podcast.category.toUpperCase(),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            podcast.description,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 14,
              height: 1.5,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _EpisodeTabs extends ConsumerWidget {
  const _EpisodeTabs({
    required this.podcast,
    required this.episodes,
    required this.canManage,
  });

  final Podcast podcast;
  final List<Episode> episodes;
  final bool canManage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 24, 20, 0),
          child: Row(
            children: [
              _Tab(label: 'Episodes', active: true),
              SizedBox(width: 32),
              _Tab(label: 'About', active: false),
            ],
          ),
        ),
        Container(height: 1, color: AppColors.border),
        const SizedBox(height: 24),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SectionHeader(title: 'Latest Episodes', titleSize: 16),
              const SizedBox(height: 16),
              if (episodes.isEmpty)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Text(
                    'No episodes published yet.',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.textTertiary,
                    ),
                  ),
                )
              else
                for (final episode in episodes)
                  _LatestEpisodeRow(
                    episode: episode,
                    podcast: podcast,
                    premium: episode.isPremium,
                    isSubscriber:
                        ref.watch(premiumSubscriberProvider).value ?? false,
                    canManage: canManage,
                    onDelete: () async {
                      final confirmed = await showDialog<bool>(
                        context: context,
                        builder: (dialogContext) => AlertDialog(
                          title: const Text('Delete episode?'),
                          content: Text(
                            'Delete “${episode.title}” permanently?',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () =>
                                  Navigator.pop(dialogContext, false),
                              child: const Text('Cancel'),
                            ),
                            TextButton(
                              onPressed: () =>
                                  Navigator.pop(dialogContext, true),
                              child: const Text('Delete'),
                            ),
                          ],
                        ),
                      );
                      if (confirmed != true || !context.mounted) return;
                      try {
                        await ref
                            .read(episodeUploadRepositoryProvider)
                            .deleteEpisode('${episode.id}');
                        ref.invalidate(_episodesProvider(podcast.id));
                        ref.invalidate(_podcastProvider(podcast.id));
                        if (context.mounted)
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Episode deleted.')),
                          );
                      } catch (error) {
                        if (context.mounted)
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Could not delete episode: $error'),
                            ),
                          );
                      }
                    },
                    onTap: () {
                      // Paywall guard (defense-in-depth; RLS already hides
                      // premium rows from non-subscribers).
                      if (episode.isPremium) {
                        final subscribed =
                            ref.read(premiumSubscriberProvider).value ?? false;
                        if (!subscribed) {
                          _showPremiumSheet(context);
                          return;
                        }
                      }
                      playEpisode(context, ref, podcast, episode);
                    },
                  ),
            ],
          ),
        ),
        const SizedBox(height: 32),
      ],
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({required this.label, required this.active});

  final String label;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: active ? AppColors.textPrimary : AppColors.textTertiary,
          ),
        ),
        const SizedBox(height: 12),
        Container(
          height: 2,
          width: 40,
          decoration: BoxDecoration(
            color: active ? AppColors.evergreen : Colors.transparent,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      ],
    );
  }
}

class _LatestEpisodeRow extends StatelessWidget {
  const _LatestEpisodeRow({
    required this.episode,
    required this.podcast,
    required this.onTap,
    this.premium = false,
    this.isSubscriber = false,
    this.canManage = false,
    this.onDelete,
  });

  final Episode episode;
  final Podcast podcast;
  final VoidCallback onTap;
  final bool premium;
  final bool isSubscriber;
  final bool canManage;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Row(
        children: [
          ArtworkImage(
            url: artworkUrl(podcast.cover, width: 100),
            width: 56,
            height: 56,
            radius: 12,
            opacity: 0.6,
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Ep ${episode.number}: ${episode.title}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Text(
                      '${episode.date} • ${episode.duration}',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.textTertiary,
                      ),
                    ),
                    if (premium)
                      Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: isSubscriber
                            ? _PremiumChip(
                                label: 'PREMIUM ✓',
                                background: AppColors.gold.withValues(
                                  alpha: 0.18,
                                ),
                                foreground: AppColors.gold,
                              )
                            : const _PremiumChip(label: 'PREMIUM'),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          GlassIconButton(
            icon: premium && !isSubscriber
                ? Icons.lock_rounded
                : Icons.play_arrow_rounded,
            size: 32,
            iconSize: 16,
            color: premium && !isSubscriber
                ? AppColors.textTertiary
                : AppColors.textPrimary,
            onTap: onTap,
          ),
          const SizedBox(width: 12),
          if (canManage)
            PopupMenuButton<String>(
              tooltip: 'Episode options',
              onSelected: (value) {
                if (value == 'delete') onDelete?.call();
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'delete', child: Text('Delete episode')),
              ],
              icon: const Icon(
                Icons.more_vert,
                size: 18,
                color: AppColors.textDim,
              ),
            ),
        ],
      ),
    );
  }
}

class _PremiumChip extends StatelessWidget {
  const _PremiumChip({required this.label, this.background, this.foreground});

  final String label;
  final Color? background;
  final Color? foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: background ?? AppColors.gold.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 9,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.4,
          color: foreground ?? AppColors.gold,
        ),
      ),
    );
  }
}

/// Starts the Stripe Premium checkout from the paywall sheet, surfacing a
/// graceful message when the payment backend is not deployed/configured
/// (mirrors the creator verification page).
///
/// [messenger] is captured by the caller BEFORE the sheet pops — the sheet's
/// own context is unmounted once it is dismissed, so a messenger looked up
/// inside the sheet would be dead by the time an error needs to surface.
Future<void> _startPremiumCheckout(
  WidgetRef ref,
  ScaffoldMessengerState messenger,
) async {
  try {
    await openPremiumCheckout(ref, yearly: false);
  } on PaymentUnavailableException catch (e) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(e.message), behavior: SnackBarBehavior.floating),
      );
  }
}

/// Bottom sheet inviting non-subscribers to upgrade to Premium.
Future<void> _showPremiumSheet(BuildContext context) {
  // Captured from the page (still mounted under the modal) so checkout
  // errors can surface as a snackbar after the sheet is dismissed.
  final messenger = ScaffoldMessenger.of(context);
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: AppColors.background,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetContext) {
      return Consumer(
        builder: (context, ref, _) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
            child: SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.textDim,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'Premium Episode',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'This episode is available to EcoCast Premium subscribers. ',
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.5,
                      color: AppColors.textTertiary,
                    ),
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.gold,
                        foregroundColor: Colors.black,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      onPressed: () {
                        Navigator.of(sheetContext).pop();
                        _startPremiumCheckout(ref, messenger);
                      },
                      child: const Text(
                        'Get Premium',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: TextButton(
                      onPressed: () => Navigator.of(sheetContext).pop(),
                      child: Text(
                        'Not now',
                        style: TextStyle(color: AppColors.textTertiary),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}
