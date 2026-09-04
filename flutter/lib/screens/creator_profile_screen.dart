import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/router/app_routes.dart';
import '../data/ecocast.dart';
import '../features/home/home_data.dart';
import '../features/profile/profile_data.dart';
import '../repositories/follow_repository.dart';
import '../repositories/podcast_repository.dart';
import '../repositories/profile_repository.dart';
import '../responsive/responsive.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/mini_player.dart';

final _publicProfileProvider =
    FutureProvider.family<ProfileView, String>((ref, username) {
      return ref.watch(profileRepositoryProvider).getPublicProfile(username);
    });

final _creatorPodcastsProvider =
    FutureProvider.family<List<Podcast>, String>((ref, userId) {
      return ref.watch(podcastRepositoryProvider).getPodcastsForCreator(userId);
    });

final _followUserProvider =
    FutureProvider.family<bool, String>((ref, userId) {
      return ref.watch(followRepositoryProvider).isFollowingUser(userId);
    });

class CreatorProfileScreen extends ConsumerWidget {
  const CreatorProfileScreen({super.key, required this.username});

  /// Username of the creator (with or without leading `@`).
  final String username;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(_publicProfileProvider(username));
    final profile = profileAsync.value;
    final podcastsAsync = profile == null
        ? null
        : ref.watch(_creatorPodcastsProvider(profile.userId));
    final following = profile == null
        ? false
        : (ref.watch(_followUserProvider(profile.userId)).value ?? false);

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
                          color: AppColors.zinc300,
                          onTap: () => context.pop(),
                        ),
                        Row(
                          children: [
                            GlassIconButton(
                              icon: Icons.ios_share_outlined,
                              color: AppColors.zinc300,
                            ),
                            SizedBox(width: 12),
                            GlassIconButton(
                              icon: Icons.more_horiz,
                              color: AppColors.zinc300,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: profileAsync.isLoading && profile == null
                        ? const Center(
                            child: CircularProgressIndicator(
                              color: AppColors.purple,
                            ),
                          )
                        : ListView(
                            padding: const EdgeInsets.only(bottom: 132),
                            children: [
                              if (profile != null)
                                _CreatorHero(
                                  profile: profile,
                                  following: following,
                                  onFollow: () async {
                                    final repo = ref.read(
                                      followRepositoryProvider,
                                    );
                                    if (following) {
                                      await repo.unfollowUser(profile.userId);
                                    } else {
                                      await repo.followUser(profile.userId);
                                    }
                                    if (context.mounted) {
                                      ref.invalidate(
                                        _followUserProvider(profile.userId),
                                      );
                                    }
                                  },
                                ),
                              if (profile != null)
                                _CreatorPodcasts(
                                  podcasts:
                                      podcastsAsync?.value ?? const [],
                                  onPodcastTap: (podcast) => context.push(
                                    AppRoutes.podcast.replaceFirst(
                                      ':id',
                                      '${podcast.id}',
                                    ),
                                  ),
                                  onPlay: null,
                                ),
                            ],
                          ),
                  ),
                ],
              ),
              const MiniPlayerOverlay(),
            ],
          ),
        ),
      ),
    );
  }
}

class _CreatorHero extends StatelessWidget {
  const _CreatorHero({
    required this.profile,
    required this.following,
    required this.onFollow,
  });

  final ProfileView profile;
  final bool following;
  final VoidCallback onFollow;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      child: Column(
        children: [
          Container(
            width: 128,
            height: 128,
            padding: const EdgeInsets.all(4),
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [AppColors.purpleDark, Color(0xFF4F46E5)],
              ),
            ),
            child: Stack(
              children: [
                Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.background,
                  ),
                  child: ClipOval(
                    child: profile.avatarUrl.isEmpty
                        ? ColoredBox(color: AppColors.zinc900)
                        : Image.network(
                            avatarUrl(profile.avatarUrl, width: 256),
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) =>
                                ColoredBox(color: AppColors.zinc900),
                          ),
                  ),
                ),
                if (profile.verified)
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: AppColors.purpleDark,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: AppColors.background,
                          width: 4,
                        ),
                      ),
                      child: const Icon(
                        Icons.verified,
                        size: 16,
                        color: Colors.white,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            profile.displayName,
            style: TextStyle(
              fontFamily: AppFonts.display,
              fontSize: 30,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.6,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: 280,
            child: Text(
              profile.bio.isEmpty
                  ? '@${profile.username} on EchoCast'
                  : profile.bio,
              textAlign: TextAlign.center,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 14,
                height: 1.5,
                color: AppColors.zinc400,
              ),
            ),
          ),
          const SizedBox(height: 24),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _CreatorStat(value: profile.followers, label: 'FOLLOWERS'),
              const SizedBox(width: 24, child: _CreatorDivider()),
              _CreatorStat(value: profile.following, label: 'FOLLOWING'),
              const SizedBox(width: 24, child: _CreatorDivider()),
              _CreatorStat(
                value: profile.verified ? 'Verified' : 'Creator',
                label: profile.verified ? 'VERIFIED' : 'ROLE',
                verified: profile.verified,
              ),
            ],
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: onFollow,
                  child: Container(
                    height: 48,
                    decoration: BoxDecoration(
                      color: following
                          ? AppColors.zinc800
                          : Colors.white,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Center(
                      child: Text(
                        following ? 'Following' : 'Follow',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: following
                              ? AppColors.textPrimary
                              : Colors.black,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              GlassIconButton(
                icon: Icons.mail_outline,
                size: 48,
                radius: 16,
                color: AppColors.textPrimary,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CreatorStat extends StatelessWidget {
  const _CreatorStat({
    required this.value,
    required this.label,
    this.verified = false,
  });

  final String value;
  final String label;
  final bool verified;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: verified ? AppColors.purpleLight : AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.5,
            color: AppColors.zinc500,
          ),
        ),
      ],
    );
  }
}

class _CreatorDivider extends StatelessWidget {
  const _CreatorDivider();

  @override
  Widget build(BuildContext context) {
    return Container(width: 1, height: 24, color: AppColors.zinc800);
  }
}

class _CreatorPodcasts extends StatelessWidget {
  const _CreatorPodcasts({
    required this.podcasts,
    required this.onPodcastTap,
    required this.onPlay,
  });

  final List<Podcast> podcasts;
  final ValueChanged<Podcast> onPodcastTap;
  final VoidCallback? onPlay;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(bottom: 16),
            child: SectionHeader(title: 'Podcasts'),
          ),
          if (podcasts.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Text(
                'No podcasts yet — check back soon.',
                style: TextStyle(fontSize: 12, color: AppColors.zinc500),
              ),
            )
          else
            for (final podcast in podcasts) ...[
              GestureDetector(
                onTap: () => onPodcastTap(podcast),
                child: _PodcastCard(
                  imageUrl: artworkUrl(podcast.cover),
                  title: podcast.title,
                  meta:
                      '${podcast.episodes} Episodes • ${podcast.plays} Plays',
                ),
              ),
              const SizedBox(height: 16),
            ],
        ],
      ),
    );
  }
}

class _PodcastCard extends StatelessWidget {
  const _PodcastCard({
    required this.imageUrl,
    required this.title,
    required this.meta,
  });

  final String imageUrl;
  final String title;
  final String meta;

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      radius: 24,
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          ArtworkImage(url: imageUrl, width: 80, height: 80, radius: 16),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  meta,
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.zinc500,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Icon(Icons.chevron_right, size: 24, color: AppColors.zinc600),
        ],
      ),
    );
  }
}
