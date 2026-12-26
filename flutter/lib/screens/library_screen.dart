import 'package:ecocast/features/live/widgets/live_identity.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/router/app_routes.dart';
import '../core/theme/app_colors.dart';
import '../core/theme/app_typography.dart';
import '../data/ecocast.dart';
import '../features/home/home_data.dart';
import '../features/library/playlist_data.dart';
import '../features/library/library_playback.dart';
import '../repositories/playlist_repository.dart';
import '../repositories/podcast_repository.dart';
import '../responsive/responsive.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import 'library_load_widgets.dart';

final _historyProvider = FutureProvider<List<LibraryHistoryEntry>>((ref) {
  return ref.watch(podcastRepositoryProvider).getHistoryEntries();
});

final _libraryPlaylistsProvider = FutureProvider<List<Playlist>>((ref) {
  return ref.watch(playlistRepositoryProvider).getMyPlaylists();
});

final _downloadsProvider = FutureProvider<List<LibraryDownload>>((ref) {
  return ref.watch(podcastRepositoryProvider).getDownloadedEntries();
});

/// Library tab selection — [label] is the visible name and [index] is the
/// position in the header row (used to keep the active pill in sync).
enum _LibraryTab { all, podcasts, episodes, playlists, downloads, history }

class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  _LibraryTab _tab = _LibraryTab.all;

  void _setTab(_LibraryTab tab) => setState(() => _tab = tab);

  Future<void> _refreshLibrary() async {
    // Refresh the persisted sections, including saved shows, whenever the
    // listener pulls down. Each section has its own error/retry handling.
    final loads = <Future<void>>[
      ref.refresh(_historyProvider.future).then((_) {}),
      ref.refresh(_libraryPlaylistsProvider.future).then((_) {}),
      ref.refresh(_downloadsProvider.future).then((_) {}),
      ref.refresh(_savedPodcastsProvider.future).then((_) {}),
    ];
    await Future.wait([
      for (final load in loads) load.catchError((Object _) {}),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final history = ref.watch(_historyProvider);
    final playlists = ref.watch(_libraryPlaylistsProvider);
    final downloads = ref.watch(_downloadsProvider);

    // Which sections each tab shows — tabs are real filters, not decoration.
    final showHistory =
        _tab == _LibraryTab.all ||
        _tab == _LibraryTab.episodes ||
        _tab == _LibraryTab.history;
    final showPodcasts =
        _tab == _LibraryTab.all || _tab == _LibraryTab.podcasts;
    final showPlaylists =
        _tab == _LibraryTab.all || _tab == _LibraryTab.playlists;
    final showDownloads =
        _tab == _LibraryTab.all || _tab == _LibraryTab.downloads;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        child: ResponsiveFrame(
          child: Column(
            children: [
              _LibraryHeader(
                selected: _tab,
                onTab: _setTab,
                onSearch: () => context.push(AppRoutes.search),
              ),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: _refreshLibrary,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.only(bottom: 150),
                    children: [
                      if (showHistory)
                        history.when(
                          loading: () => const LibraryLoadingWidget(
                            label: 'Recent Activity',
                          ),
                          error: (error, stackTrace) => LibraryLoadErrorWidget(
                            label: 'Recent Activity',
                            onRetry: () => ref.invalidate(_historyProvider),
                          ),
                          data: (entries) => _RecentActivity(
                            entries: entries,
                            onPodcastTap: (podcast) => context.push(
                              AppRoutes.podcast.replaceFirst(
                                ':id',
                                '${podcast.id}',
                              ),
                            ),
                            onEpisodeTap: (entry) async {
                              await playEpisode(
                                context,
                                ref,
                                podcastForLibraryEntry(entry),
                                entry.episode,
                              );
                            },
                          ),
                        ),
                      if (showPodcasts) const _SavedPodcastsWidget(),
                      if (showPlaylists)
                        playlists.when(
                          loading: () =>
                              const LibraryLoadingWidget(label: 'Playlists'),
                          error: (error, stackTrace) => LibraryLoadErrorWidget(
                            label: 'Playlists',
                            onRetry: () =>
                                ref.invalidate(_libraryPlaylistsProvider),
                          ),
                          data: (items) => _YourPlaylists(
                            playlists: items,
                            onPlaylistTap: (playlist) => context.push(
                              AppRoutes.playlist.replaceFirst(
                                ':id',
                                '${playlist.id}',
                              ),
                            ),
                          ),
                        ),
                      if (showDownloads)
                        downloads.when(
                          loading: () =>
                              const LibraryLoadingWidget(label: 'Downloads'),
                          error: (error, stackTrace) => LibraryLoadErrorWidget(
                            label: 'Downloads',
                            onRetry: () => ref.invalidate(_downloadsProvider),
                          ),
                          data: (items) => _RecentlyDownloaded(
                            downloads: items,
                            onPlay: (download) async => playEpisode(
                              context,
                              ref,
                              download.podcast,
                              download.episode,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LibraryHeader extends StatelessWidget {
  const _LibraryHeader({
    required this.selected,
    required this.onTab,
    required this.onSearch,
  });

  final _LibraryTab selected;
  final ValueChanged<_LibraryTab> onTab;
  final VoidCallback onSearch;

  static const _tabs = [
    (_LibraryTab.all, 'All'),
    (_LibraryTab.podcasts, 'Podcasts'),
    (_LibraryTab.episodes, 'Episodes'),
    (_LibraryTab.playlists, 'Playlists'),
    (_LibraryTab.downloads, 'Downloads'),
    (_LibraryTab.history, 'History'),
  ];

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Library',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.5,
                  color: AppColors.textPrimary,
                ),
              ),
              Row(
                children: [
                  GlassIconButton(icon: Icons.search, onTap: onSearch),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 24 + MediaQuery.textScalerOf(context).scale(20),
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final (tab, label) in _tabs) ...[
                  _LibTab(
                    label: label,
                    active: tab == selected,

                    onTap: () => onTab(tab),
                  ),
                  const SizedBox(width: 18),
                ],
              ],
            ),
          ),
          Container(
            height: 0.5,
            color: AppColors.border.withValues(alpha: 0.5),
          ),
        ],
      ),
    );
  }
}

class _LibTab extends StatelessWidget {
  const _LibTab({
    required this.label,
    required this.active,

    required this.onTap,
  });

  final String label;
  final bool active;

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 14,
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              color: active
                  ? AppColors.evergreenBright
                  : AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.label, this.action});

  final String label;
  final String? action;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      runSpacing: 6,
      spacing: 8,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.1,
            color: AppColors.textTertiary,
          ),
        ),
        if (action != null)
          Text(
            action!,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: AppColors.evergreenBright,
            ),
          ),
      ],
    );
  }
}

class _RecentActivity extends StatelessWidget {
  const _RecentActivity({
    required this.entries,
    required this.onPodcastTap,
    required this.onEpisodeTap,
  });

  final List<LibraryHistoryEntry> entries;
  final ValueChanged<Podcast> onPodcastTap;
  final ValueChanged<LibraryHistoryEntry> onEpisodeTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(bottom: 16),
            child: _SectionLabel(label: 'Recent Activity'),
          ),
          if (entries.isEmpty)
            Text(
              'No listening history yet.',
              style: TextStyle(fontSize: 12, color: AppColors.textTertiary),
            )
          else
            for (final entry in entries.take(4)) ...[
              if (entry != entries.first) const SizedBox(height: 8),
              _entryRow(context, entry),
            ],
        ],
      ),
    );
  }

  Widget _entryRow(BuildContext context, LibraryHistoryEntry entry) {
    final podcast = entry.podcast;
    final cover = artworkUrl(
      podcast?.cover ?? entry.episode.artworkUrl ?? '',
      width: 200,
    );
    return GestureDetector(
      onTap: podcast == null
          ? () => onEpisodeTap(entry)
          : () => onPodcastTap(podcast),
      child: GlassPanel(
        radius: 16,
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            ArtworkImage(url: cover, width: 64, height: 64, radius: 12),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    libraryEpisodeTitle(entry),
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
                    podcast == null || podcast.id == 0
                        ? entry.episode.duration
                        : '${podcast.title} • ${entry.episode.duration}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: AppColors.textTertiary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.evergreen.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          entry.inProgress ? 'LISTENING' : 'PLAYED',
                          style: const TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.0,
                            color: AppColors.evergreenBright,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        relativeTime(entry.playedAt, 'recently'),
                        style: TextStyle(
                          fontSize: 10,
                          color: AppColors.textDim,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  GestureDetector(
                    onTap: () => onEpisodeTap(entry),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.play_arrow_rounded,
                          size: 14,
                          color: AppColors.evergreenBright,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Resume',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppColors.evergreenBright.withValues(
                              alpha: 0.9,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.more_vert, size: 16, color: AppColors.textDim),
          ],
        ),
      ),
    );
  }
}

class _YourPlaylists extends StatelessWidget {
  const _YourPlaylists({required this.playlists, required this.onPlaylistTap});

  final List<Playlist> playlists;
  final ValueChanged<Playlist> onPlaylistTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: _SectionLabel(
            label: 'Playlists',
            action: playlists.isEmpty ? null : 'CREATE NEW',
          ),
        ),
        if (playlists.isEmpty)
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 20),
            child: Text(
              'No playlists yet.',
              style: TextStyle(fontSize: 12, color: AppColors.textTertiary),
            ),
          )
        else
          SizedBox(
            height: 200,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              itemCount: playlists.length,
              separatorBuilder: (_, _) => const SizedBox(width: 16),
              itemBuilder: (context, index) {
                final p = playlists[index];
                final cover = artworkUrl(p.artworkUrl ?? '', width: 300);
                return GestureDetector(
                  onTap: () => onPlaylistTap(p),
                  child: SizedBox(
                    width: 144,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Stack(
                          children: [
                            if (cover.isEmpty)
                              Container(
                                width: 144,
                                height: 144,
                                decoration: BoxDecoration(
                                  color: p.color.withValues(alpha: 0.25),
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              )
                            else
                              ArtworkImage(
                                url: cover,
                                width: 144,
                                height: 144,
                                radius: 16,
                              ),
                            Positioned.fill(
                              child: Container(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(16),
                                  color: Colors.black.withValues(alpha: 0.2),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          p.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${p.episodeCount} items',
                          style: TextStyle(
                            fontSize: 10,
                            color: AppColors.textTertiary,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        const SizedBox(height: 32),
      ],
    );
  }
}

class _RecentlyDownloaded extends StatelessWidget {
  const _RecentlyDownloaded({required this.downloads, required this.onPlay});

  final List<LibraryDownload> downloads;
  final ValueChanged<LibraryDownload> onPlay;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(bottom: 16),
            child: _SectionLabel(label: 'Downloads'),
          ),
          if (downloads.isEmpty)
            Text(
              'No downloads yet.',
              style: TextStyle(fontSize: 12, color: AppColors.textTertiary),
            )
          else
            for (final d in downloads.take(3))
              GestureDetector(
                onTap: () => onPlay(d),
                child: GlassPanel(
                  radius: 16,
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      ArtworkImage(
                        url: artworkUrl(d.podcast.cover, width: 150),
                        width: 56,
                        height: 56,
                        radius: 12,
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              d.episode.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.green.withValues(
                                      alpha: 0.1,
                                    ),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: const Row(
                                    children: [
                                      Icon(
                                        Icons.check_circle_outline,
                                        size: 10,
                                        color: AppColors.green,
                                      ),
                                      SizedBox(width: 4),
                                      Text(
                                        'Offline',
                                        style: TextStyle(
                                          fontSize: 9,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.green,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  d.podcast.id == 0
                                      ? d.episode.duration
                                      : '${d.podcast.title} • ${d.episode.duration}',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: AppColors.textTertiary,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: AppColors.surfaceSubtle,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          Icons.play_arrow_rounded,
                          size: 18,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

final _savedPodcastsProvider = FutureProvider<List<Podcast>>((ref) async {
  final repo = ref.watch(podcastRepositoryProvider);
  // Bookmark and following endpoints are separate. If either source
  // temporarily fails, keep the successful source visible in Library.
  List<Podcast> bookmarked = const [];
  List<Podcast> following = const [];
  Object? firstError;
  var completed = false;
  try {
    bookmarked = await repo.getBookmarkedPodcasts();
    completed = true;
  } catch (error) {
    firstError = error;
  }
  try {
    following = await repo.getFollowingPodcasts();
    completed = true;
  } catch (error) {
    firstError ??= error;
  }
  if (!completed) throw StateError('Could not load saved shows: $firstError');
  final seen = <int>{};
  return [...bookmarked, ...following].where((p) => seen.add(p.id)).toList();
});

/// Podcasts the listener saved (bookmarked or followed) — replaces the old
/// static "Archived Content" placeholder with real saved-show data.
class _SavedPodcastsWidget extends ConsumerWidget {
  const _SavedPodcastsWidget();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref
        .watch(_savedPodcastsProvider)
        .when(
          loading: () => const LibraryLoadingWidget(label: 'Saved Podcasts'),
          error: (error, stackTrace) => LibraryLoadErrorWidget(
            label: 'Saved Podcasts',
            onRetry: () => ref.invalidate(_savedPodcastsProvider),
          ),
          data: (saved) => Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(bottom: 16),
                  child: _SectionLabel(label: 'Saved Podcasts'),
                ),
                if (saved.isEmpty)
                  Text(
                    'No saved podcasts yet — bookmark or follow shows to find them here.',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.textTertiary,
                    ),
                  )
                else
                  SizedBox(
                    height: 200,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 0),
                      itemCount: saved.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 16),
                      itemBuilder: (context, index) {
                        final p = saved[index];
                        final cover = artworkUrl(p.cover, width: 300);
                        return GestureDetector(
                          onTap: () => context.push(
                            AppRoutes.podcast.replaceFirst(':id', '${p.id}'),
                          ),
                          child: SizedBox(
                            width: 144,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (cover.isEmpty)
                                  Container(
                                    width: 144,
                                    height: 144,
                                    decoration: BoxDecoration(
                                      color: AppColors.evergreen.withValues(
                                        alpha: 0.2,
                                      ),
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                  )
                                else
                                  ArtworkImage(
                                    url: cover,
                                    width: 144,
                                    height: 144,
                                    radius: 16,
                                  ),
                                const SizedBox(height: 12),
                                Text(
                                  p.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                LiveIdentity(
                                  p.creatorId,
                                  Text(
                                    p.creator,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: AppColors.textTertiary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        );
  }
}
