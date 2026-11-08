import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../data/ecocast.dart';
import '../features/home/home_data.dart';
import '../features/library/playlist_data.dart';
import '../features/podcast/podcast_data.dart';
import '../repositories/playlist_repository.dart';
import '../responsive/responsive.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../core/router/app_routes.dart';
import '../core/share/share_models.dart';
import '../features/share/widgets/universal_share_sheet.dart';
import '../features/home/widgets/mini_player.dart';
import '../features/player/player_provider.dart';

final _playlistProvider = FutureProvider.family<Playlist?, int>((ref, id) {
  return ref.watch(playlistRepositoryProvider).getPlaylist(id);
});

final _playlistItemsProvider = FutureProvider.family<List<PlaylistItem>, int>((
  ref,
  id,
) {
  return ref.watch(playlistRepositoryProvider).getPlaylistItems(id);
});

class PlaylistDetailScreen extends ConsumerWidget {
  const PlaylistDetailScreen({super.key, this.playlistId = 1});

  /// App-facing playlist id (DB `PublicId`).
  final int playlistId;

  /// Builds playable [Podcast] / [Episode] values from a playlist item so the
  /// shared player can start playback directly.
  static (Podcast, Episode) playable(PlaylistItem item) {
    final podcast = Podcast(
      id: item.podcastId,
      title: item.podcastTitle,
      creator: '',
      creatorAvatar: '',
      cover: item.coverPhotoId,
      duration: item.duration,
      category: '',
      plays: '',
      isLive: false,
      episodes: 0,
      description: '',
    );
    final episode = Episode(
      id: item.episodeId,
      number: item.number,
      title: item.title,
      duration: item.duration,
      date: '',
      plays: '',
      audioUrl: item.audioUrl,
      description: null,
    );
    return (podcast, episode);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playlistAsync = ref.watch(_playlistProvider(playlistId));
    final playlist = playlistAsync.value;
    final items =
        ref.watch(_playlistItemsProvider(playlistId)).value ?? const [];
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
                          color: AppColors.textSecondary,
                          onTap: () => context.pop(),
                        ),
                        Row(
                          children: [
                            GlassIconButton(
                              icon: Icons.ios_share_outlined,
                              color: AppColors.textSecondary,
                              onTap: playlist == null
                                  ? null
                                  : () {
                                      if (!playlist.isPublic) {
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                              const SnackBar(
                                                content: Text(
                                                  'Make this playlist public before sharing.',
                                                ),
                                              ),
                                            );
                                        return;
                                      }
                                      showUniversalShare(
                                        context,
                                        content: ShareContent.playlist(
                                          id: playlist.id.toString(),
                                          title: playlist.name,
                                          description: playlist.description,
                                          thumbnailUrl: playlist.artworkUrl,
                                        ),
                                      );
                                    },
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.only(bottom: 150),
                      children: [
                        _PlaylistHero(
                          playlist: playlist,
                          items: items,
                          onPlayAll: items.isEmpty
                              ? null
                              : () async {
                                  final (podcast, episode) = playable(
                                    items.first,
                                  );
                                  await playEpisode(
                                    context,
                                    ref,
                                    podcast,
                                    episode,
                                  );
                                },
                        ),
                        _PlaylistDescription(playlist: playlist),
                        const _PlaylistTabs(),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          child: Column(
                            children: [
                              for (final item in items)
                                _EpisodeTile(
                                  title: item.title,
                                  meta:
                                      '${item.podcastTitle} • ${item.duration}',
                                  artworkUrl: artworkUrl(item.coverPhotoId),
                                  onTap: () async {
                                    final (podcast, episode) = playable(item);
                                    await playEpisode(
                                      context,
                                      ref,
                                      podcast,
                                      episode,
                                    );
                                  },
                                ),
                              if (items.isEmpty)
                                Padding(
                                  padding: EdgeInsets.symmetric(vertical: 24),
                                  child: Text(
                                    'This playlist has no episodes yet.',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: AppColors.textTertiary,
                                    ),
                                  ),
                                ),
                              const SizedBox(height: 16),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 16,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: AppColors.border,
                                    width: 2,
                                  ),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.add_circle_outline,
                                      size: 18,
                                      color: AppColors.textTertiary,
                                    ),
                                    SizedBox(width: 8),
                                    Text(
                                      'Add More Episodes',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.textTertiary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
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

class _PlaylistHero extends StatelessWidget {
  const _PlaylistHero({
    required this.playlist,
    required this.items,
    required this.onPlayAll,
  });

  final Playlist? playlist;
  final List<PlaylistItem> items;
  final VoidCallback? onPlayAll;

  @override
  Widget build(BuildContext context) {
    final name = playlist?.name ?? 'Playlist';
    final cover = playlist?.artworkUrl ?? '';
    final coverUrl = cover.isEmpty ? '' : artworkUrl(cover, width: 400);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      child: Column(
        children: [
          Container(
            width: 200,
            height: 200,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(32),
              border: Border.all(color: AppColors.border),
              color:
                  playlist?.color.withValues(alpha: 0.2) ??
                  AppColors.surfaceSubtle,
              boxShadow: [
                BoxShadow(
                  color: AppColors.evergreen.withValues(alpha: 0.1),
                  blurRadius: 32,
                  offset: const Offset(0, 16),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(32),
              child: coverUrl.isEmpty
                  ? Center(
                      child: Icon(
                        Icons.queue_music_rounded,
                        size: 56,
                        color: (playlist?.color ?? AppColors.evergreen)
                            .withValues(alpha: 0.7),
                      ),
                    )
                  : Image.network(
                      coverUrl,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) =>
                          ColoredBox(color: AppColors.surfaceSubtle),
                    ),
            ),
          ),
          const SizedBox(height: 24),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              name,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AppFonts.display,
                fontSize: 24,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            '${items.length} EPISODES',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.5,
              color: AppColors.textTertiary,
            ),
          ),
          const SizedBox(height: 24),
          Column(
            children: [
              GestureDetector(
                onTap: onPlayAll,
                child: Opacity(
                  opacity: onPlayAll == null ? 0.4 : 1,
                  child: Container(
                    width: double.infinity,
                    height: 48,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.play_arrow_rounded,
                          size: 20,
                          color: Colors.black,
                        ),
                        SizedBox(width: 8),
                        Text(
                          'Play All',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: Colors.black,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                height: 48,
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: AppColors.evergreen.withValues(alpha: 0.2),
                  ),
                ),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.favorite_border,
                      size: 20,
                      color: AppColors.evergreenBright,
                    ),
                    SizedBox(width: 8),
                    Text(
                      'Add to Library',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppColors.evergreenBright,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PlaylistDescription extends StatelessWidget {
  const _PlaylistDescription({required this.playlist});

  final Playlist? playlist;

  @override
  Widget build(BuildContext context) {
    final description =
        playlist?.description ?? 'A collection of episodes curated on EcoCast.';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            description,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 14,
              height: 1.5,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Read more',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.evergreenBright,
            ),
          ),
        ],
      ),
    );
  }
}

class _PlaylistTabs extends StatelessWidget {
  const _PlaylistTabs();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
      child: Column(
        children: [
          const Row(
            children: [
              _PlaylistTab(label: 'Episodes', active: true),
              SizedBox(width: 32),
              _PlaylistTab(label: 'Details', active: false),
              SizedBox(width: 32),
              _PlaylistTab(label: 'Related', active: false),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            height: 0.5,
            color: AppColors.border.withValues(alpha: 0.5),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

class _PlaylistTab extends StatelessWidget {
  const _PlaylistTab({required this.label, required this.active});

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

class _EpisodeTile extends StatelessWidget {
  const _EpisodeTile({
    required this.title,
    required this.meta,
    required this.artworkUrl,
    required this.onTap,
  });

  final String title;
  final String meta;
  final String artworkUrl;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: GestureDetector(
        onTap: onTap,
        child: Row(
          children: [
            ArtworkImage(url: artworkUrl, width: 56, height: 56, radius: 12),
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
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    meta,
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
            const SizedBox(width: 12),
            GlassIconButton(
              icon: Icons.more_vert,
              size: 32,
              iconSize: 18,
              color: AppColors.textSecondary,
            ),
          ],
        ),
      ),
    );
  }
}
