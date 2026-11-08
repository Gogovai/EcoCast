import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/router/app_routes.dart';
import '../core/share/share_models.dart';
import '../features/share/widgets/universal_share_sheet.dart';
import '../core/widgets/ecocast_icon.dart';
import '../core/widgets/follow_button.dart';
import '../core/widgets/skeleton.dart';
import '../data/ecocast.dart';
import '../features/home/home_data.dart' show Podcast;
import '../features/profile/profile_data.dart';
import '../repositories/podcast_repository.dart';
import '../repositories/profile_repository.dart';
import '../responsive/responsive.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../features/home/widgets/mini_player.dart';
import '../features/player/player_provider.dart';

final _publicProfileProvider = FutureProvider.family<ProfileView, String>((
  ref,
  username,
) {
  return ref.watch(profileRepositoryProvider).getPublicProfile(username);
});

final _creatorPodcastsProvider = FutureProvider.family<List<Podcast>, String>((
  ref,
  userId,
) {
  return ref.watch(podcastRepositoryProvider).getPodcastsForCreator(userId);
});

void _shareCreatorProfile(BuildContext context, ProfileView profile) {
  showUniversalShare(
    context,
    content: ShareContent.creatorProfile(
      id: profile.username.replaceFirst('@', ''),
      title: profile.displayName,
      description: profile.bio,
      thumbnailUrl: profile.avatarUrl,
      creatorName: profile.displayName,
      creatorHandle: profile.username,
      creatorAvatarUrl: profile.avatarUrl,
    ),
  );
}

class CreatorProfileScreen extends ConsumerWidget {
  const CreatorProfileScreen({super.key, required this.username});

  final String username;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(_publicProfileProvider(username));
    final podcastsAsync = profileAsync.value == null
        ? null
        : ref.watch(_creatorPodcastsProvider(profileAsync.value!.userId));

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
                  _ProfileToolbar(
                      onBack: () => context.pop(),
                      onShare: profileAsync.value == null
                          ? null
                          : () => _shareCreatorProfile(context, profileAsync.value!),
                    ),
                  Expanded(
                    child: profileAsync.when(
                      loading: () => const _ProfileLoading(),
                      error: (_, _) => _ProfileError(
                        onRetry: () =>
                            ref.invalidate(_publicProfileProvider(username)),
                      ),
                      data: (profile) => ListView(
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 150),
                        children: [
                          _CreatorHero(
                            profile: profile,
                            onShare: () => _shareCreatorProfile(context, profile),
                          ),
                          _CreatorPodcasts(
                            podcasts: podcastsAsync?.value ?? const [],
                            loading: podcastsAsync?.isLoading ?? false,
                            onPodcastTap: (podcast) => context.push(
                              AppRoutes.podcast.replaceFirst(
                                ':id',
                                '${podcast.id}',
                              ),
                            ),
                          ),
                        ],
                      ),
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

class _ProfileToolbar extends StatelessWidget {
  const _ProfileToolbar({required this.onBack, this.onShare});

  final VoidCallback onBack;
  final VoidCallback? onShare;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
      child: Row(
        children: [
          _ToolbarButton(
            icon: EcoCastIconType.back,
            label: 'Back',
            onTap: onBack,
          ),
          const Spacer(),
          _ToolbarButton(
            icon: EcoCastIconType.share,
            label: 'Share profile',
            onTap: onShare ?? () {},
          ),
          const SizedBox(width: 8),
          _ToolbarButton(
            icon: EcoCastIconType.more,
            label: 'More options',
            onTap: () {},
          ),
        ],
      ),
    );
  }
}

class _ToolbarButton extends StatelessWidget {
  const _ToolbarButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final EcoCastIconType icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: Material(
        color: AppColors.surfaceSubtle,
        borderRadius: BorderRadius.circular(13),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(13),
          child: SizedBox(
            width: 42,
            height: 42,
            child: Center(
              child: EcoCastIcon(
                icon,
                size: 20,
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CreatorHero extends StatelessWidget {
  const _CreatorHero({required this.profile, required this.onShare});

  final ProfileView profile;
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      radius: 28,
      padding: const EdgeInsets.fromLTRB(20, 28, 20, 20),
      child: Column(
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: 116,
                height: 116,
                padding: const EdgeInsets.all(3),
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.evergreen,
                ),
                child: ClipOval(
                  child: profile.avatarUrl.isEmpty
                      ? ColoredBox(color: AppColors.surfaceSubtle)
                      : Image.network(
                          avatarUrl(profile.avatarUrl, width: 256),
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) =>
                              ColoredBox(color: AppColors.surfaceSubtle),
                        ),
                ),
              ),
              if (profile.verified)
                Positioned(
                  right: -2,
                  bottom: 2,
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: AppColors.evergreen,
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColors.surface, width: 3),
                    ),
                    child: Center(
                      child: EcoCastIcon(
                        EcoCastIconType.check,
                        size: 16,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            profile.displayName,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: AppFonts.display,
              fontSize: 28,
              height: 1.1,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.6,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '@${profile.username}',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.textTertiary,
            ),
          ),
          if (profile.bio.isNotEmpty) ...[
            const SizedBox(height: 14),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Text(
                profile.bio,
                textAlign: TextAlign.center,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.5,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
          ],
          const SizedBox(height: 22),
          _CreatorStats(profile: profile),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(child: FollowButton(userId: profile.userId)),
              const SizedBox(width: 10),
              _HeroActionButton(
                icon: EcoCastIconType.share,
                label: 'Share',
                onTap: onShare,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CreatorStats extends StatelessWidget {
  const _CreatorStats({required this.profile});

  final ProfileView profile;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
        color: AppColors.surfaceSubtle,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Row(
        children: [
          Expanded(
            child: _Stat(value: profile.followers, label: 'Followers'),
          ),
          Container(width: 1, height: 28, color: AppColors.divider),
          Expanded(
            child: _Stat(value: profile.following, label: 'Following'),
          ),
          Container(width: 1, height: 28, color: AppColors.divider),
          Expanded(
            child: _Stat(
              value: profile.verified ? 'Verified' : 'Creator',
              label: 'Status',
              accent: profile.verified,
            ),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label, this.accent = false});

  final String value;
  final String label;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: accent ? AppColors.amberDeep : AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          label,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            color: AppColors.textTertiary,
          ),
        ),
      ],
    );
  }
}

class _HeroActionButton extends StatelessWidget {
  const _HeroActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final EcoCastIconType icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surfaceSubtle,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: SizedBox(
          width: 92,
          height: 44,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              EcoCastIcon(icon, size: 18, color: AppColors.textSecondary),
              const SizedBox(width: 7),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CreatorPodcasts extends StatelessWidget {
  const _CreatorPodcasts({
    required this.podcasts,
    required this.loading,
    required this.onPodcastTap,
  });

  final List<Podcast> podcasts;
  final bool loading;
  final ValueChanged<Podcast> onPodcastTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(
            title: 'Podcasts',
            actionLabel: podcasts.isEmpty ? null : '${podcasts.length} shows',
          ),
          const SizedBox(height: 14),
          if (loading && podcasts.isEmpty)
            const _PodcastLoading()
          else if (podcasts.isEmpty)
            GlassPanel(
              radius: 18,
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: AppColors.surfaceSubtle,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Center(
                      child: EcoCastIcon(
                        EcoCastIconType.library,
                        size: 20,
                        color: AppColors.textTertiary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      'No podcasts published yet.',
                      style: TextStyle(
                        fontSize: 13,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            for (final podcast in podcasts) ...[
              _PodcastCard(
                podcast: podcast,
                onTap: () => onPodcastTap(podcast),
              ),
              const SizedBox(height: 10),
            ],
        ],
      ),
    );
  }
}

class _PodcastCard extends StatelessWidget {
  const _PodcastCard({required this.podcast, required this.onTap});

  final Podcast podcast;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.cardBorder),
          ),
          child: Row(
            children: [
              ArtworkImage(
                url: artworkUrl(podcast.cover),
                width: 76,
                height: 76,
                radius: 14,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      podcast.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        height: 1.2,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 7),
                    Text(
                      '${podcast.episodes} episodes • ${podcast.plays} plays',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.textTertiary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              EcoCastIcon(
                EcoCastIconType.forward,
                size: 19,
                color: AppColors.textDim,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProfileLoading extends StatelessWidget {
  const _ProfileLoading();

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: const [
        Center(child: SkeletonCircle(size: 96)),
        SizedBox(height: 16),
        Center(child: SkeletonBlock(width: 180, height: 22)),
        SizedBox(height: 8),
        Center(child: SkeletonBlock(width: 120, height: 14)),
        SizedBox(height: 24),
        SkeletonListRow(),
        SkeletonListRow(),
        SkeletonListRow(),
        SkeletonListRow(),
      ],
    );
  }
}

class _ProfileError extends StatelessWidget {
  const _ProfileError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: GlassPanel(
          radius: 20,
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              EcoCastIcon(
                EcoCastIconType.error,
                size: 28,
                color: AppColors.textTertiary,
              ),
              const SizedBox(height: 12),
              Text(
                'Profile unavailable',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'We could not load this creator profile.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 16),
              TextButton.icon(
                onPressed: onRetry,
                icon: const EcoCastIcon(
                  EcoCastIconType.refresh,
                  size: 16,
                  color: AppColors.evergreenBright,
                ),
                label: const Text('Try again'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PodcastLoading extends StatelessWidget {
  const _PodcastLoading();

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      radius: 20,
      padding: const EdgeInsets.all(20),
      child: Row(
        children: [
          const SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: AppColors.evergreen,
            ),
          ),
          const SizedBox(width: 12),
          Text(
            'Loading podcasts…',
            style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }
}
