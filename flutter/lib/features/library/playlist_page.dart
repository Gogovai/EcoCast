import 'package:flutter/material.dart';
import '../../core/share/share.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_constants.dart';
import '../../core/icons/icon_sizes.dart';
import '../../core/router/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_gradients.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_shadows.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/cover.dart';
import '../../core/widgets/sheet_chrome.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/widgets/surface_card.dart';
import '../../repositories/playlist_repository.dart';
import '../../repositories/podcast_repository.dart';
import '../home/home_data.dart';
import '../player/player_provider.dart';
import '../podcast/podcast_data.dart';
import 'playlist_data.dart';

/// Playlist detail — a real, editable playlist backed by the playlist
/// repository (`playlists` / `playlist_items` tables).
///
/// Header art block → name / description / visibility + follow → play-all /
/// shuffle → reorderable episode list → add-episodes flow. All mutations
/// persist through the repository; the Library rail stays in sync on return.
class PlaylistPage extends ConsumerStatefulWidget {
  const PlaylistPage({super.key, required this.playlistId});

  final int playlistId;

  @override
  ConsumerState<PlaylistPage> createState() => _PlaylistPageState();
}

class _PlaylistPageState extends ConsumerState<PlaylistPage> {
  Playlist? _playlist;
  List<PlaylistItem> _items = [];
  bool _loading = true;
  bool _following = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final repo = ref.read(playlistRepositoryProvider);
    try {
      final playlist = await repo.getPlaylist(widget.playlistId);
      final items = await repo.getPlaylistItems(widget.playlistId);
      final following = await repo.isFollowing(widget.playlistId);
      if (!mounted) return;
      setState(() {
        _playlist = playlist;
        _items = items;
        _following = following;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load this playlist.';
        _loading = false;
      });
    }
  }

  // ── Actions ─────────────────────────────────────────────────────────

  Future<void> _play(PlaylistItem item) async {
    final podcastRepo = ref.read(podcastRepositoryProvider);
    final router = GoRouter.of(context);
    try {
      final podcast = await podcastRepo.getPodcast(item.podcastId);
      final episodes = await podcastRepo.getEpisodes(item.podcastId);
      final episode = episodes.firstWhere(
        (e) => e.id == item.episodeId,
        orElse: () => Episode(
          id: item.episodeId,
          number: item.number,
          title: item.title,
          duration: item.duration,
          date: '',
          plays: '',
          audioUrl: item.audioUrl,
          description: null,
        ),
      );
      if (!mounted) return;
      ref.read(playerProvider.notifier).start(podcast, episode);
      router.push(AppRoutes.player);
    } catch (_) {
      // Fall back to the item metadata when the catalog lookup fails.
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
        episodes: 1,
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
      if (!mounted) return;
      ref.read(playerProvider.notifier).start(podcast, episode);
      router.push(AppRoutes.player);
    }
  }

  Future<void> _playAll() async {
    if (_items.isEmpty) return;
    await _play(_items.first);
  }

  Future<void> _toggleFollow() async {
    final repo = ref.read(playlistRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    final following = await repo.toggleFollow(widget.playlistId);
    if (!mounted) return;
    setState(() => _following = following);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            following ? 'Following playlist' : 'Unfollowed playlist',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  void _editPlaylist() {
    final playlist = _playlist;
    if (playlist == null) return;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.4),
      isScrollControlled: true,
      builder: (_) => PlaylistFormSheet(
        playlist: playlist,
        onSave: (name, description, isPublic, isCollaborative) async {
          await ref.read(playlistRepositoryProvider).updatePlaylist(
                playlist.id,
                name: name,
                description: description,
                isPublic: isPublic,
                isCollaborative: isCollaborative,
              );
          await _load();
          if (mounted) Navigator.of(context).pop();
        },
      ),
    );
  }

  void _deletePlaylist() {
    final playlist = _playlist;
    if (playlist == null) return;
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Theme.of(context).brightness == Brightness.dark
            ? AppColors.darkSurface
            : Colors.white,
        title: Text(
          'Delete "${playlist.name}"?',
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontWeight: FontWeight.w800,
            color: Theme.of(context).brightness == Brightness.dark
                ? AppColors.darkTextPrimary
                : AppColors.lightTextPrimary,
          ),
        ),
        content: const Text(
          'The playlist and its episodes will be removed. This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () async {
              await ref
                  .read(playlistRepositoryProvider)
                  .deletePlaylist(playlist.id);
              if (dialogContext.mounted) Navigator.of(dialogContext).pop();
              if (mounted) context.pop();
            },
            child: const Text('Delete', style: TextStyle(color: AppColors.coral)),
          ),
        ],
      ),
    );
  }

  Future<void> _share() async {
    final playlist = _playlist;
    if (playlist == null) return;
    if (!playlist.isPublic) {
      _toast(context, 'Make this playlist public before sharing.');
      return;
    }
    final result = await ref.read(shareServiceProvider).copyLink(
      ShareContent.playlist(id: playlist.id.toString(), title: playlist.name),
    );
    if (mounted) _toast(context, result.success ? 'Playlist link copied' : 'Could not copy link');
  }

  /// Deep-copies the playlist (items + visibility) and opens the copy.
  Future<void> _duplicatePlaylist() async {
    final playlist = _playlist;
    if (playlist == null) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final copy = await ref
          .read(playlistRepositoryProvider)
          .duplicatePlaylist(playlist.id);
      if (!mounted) return;
      _toast(context, 'Playlist duplicated');
      context.push(AppRoutes.playlist.replaceFirst(':id', '${copy.id}'));
    } catch (_) {
      if (!mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Could not duplicate this playlist'),
            behavior: SnackBarBehavior.floating,
          ),
        );
    }
  }

  void _showMore() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.4),
      builder: (sheetContext) => SheetChrome(
        title: 'Playlist options',
        children: [
          _SheetRow(
            icon: Icons.edit_rounded,
            color: AppColors.eco,
            label: 'Edit playlist',
            onTap: () {
              Navigator.of(sheetContext).pop();
              _editPlaylist();
            },
          ),
          _SheetRow(
            icon: Icons.copy_rounded,
            color: AppColors.indigo,
            label: 'Duplicate playlist',
            onTap: () {
              Navigator.of(sheetContext).pop();
              _duplicatePlaylist();
            },
          ),
          _SheetRow(
            icon: _following ? Icons.person_remove_rounded : Icons.person_add_alt_1_rounded,
            color: AppColors.indigo,
            label: _following ? 'Unfollow' : 'Follow',
            onTap: () {
              Navigator.of(sheetContext).pop();
              _toggleFollow();
            },
          ),
          _SheetRow(
            icon: Icons.ios_share_rounded,
            color: AppColors.eco,
            label: 'Share',
            onTap: () {
              Navigator.of(sheetContext).pop();
              _share();
            },
          ),
          _SheetRow(
            icon: Icons.delete_rounded,
            color: AppColors.coral,
            label: 'Delete playlist',
            onTap: () {
              Navigator.of(sheetContext).pop();
              _deletePlaylist();
            },
          ),
        ],
      ),
    );
  }

  // ── Build ───────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: const [
          Center(child: SkeletonBlock(width: 180, height: 180, radius: AppRadius.l)),
          SizedBox(height: 16),
          Center(child: SkeletonBlock(width: 200, height: 22)),
          SizedBox(height: 8),
          Center(child: SkeletonBlock(width: 140, height: 14)),
          SizedBox(height: 24),
          SkeletonListRow(),
          SkeletonListRow(),
          SkeletonListRow(),
          SkeletonListRow(),
          SkeletonListRow(),
        ],
      );
    }
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final text = AppColors.textPrimary;
    final muted =
        AppColors.textSecondary;

    if (_error != null || _playlist == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.queue_music_rounded, size: 56, color: muted),
            const SizedBox(height: AppSpacing.m),
            Text(
              _error ?? 'Playlist not found',
              style: TextStyle(fontFamily: AppTypography.fontFamily, color: muted),
            ),
          ],
        ),
      );
    }

    final playlist = _playlist!;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppConstants.phoneShellMaxWidth),
        child: Column(
          children: [
            _buildHeader(isDark, text, muted, playlist),
            const SizedBox(height: AppSpacing.l),
            _buildActions(isDark, text, muted),
            const SizedBox(height: AppSpacing.m),
            Expanded(
              child: _items.isEmpty
                  ? _buildEmpty(muted, isDark)
                  : _buildItems(isDark, text, muted),
            ),
          ],
        ),
      ),
    );
  }

  // ── Header ──────────────────────────────────────────────────────────

  Widget _buildHeader(
    bool isDark,
    Color text,
    Color muted,
    Playlist playlist,
  ) {
    final color = playlist.color;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.l,
        AppSpacing.xl,
        0,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 112,
            height: 112,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  color.withValues(alpha: 0.9),
                  color.withValues(alpha: 0.55),
                ],
              ),
              borderRadius: BorderRadius.circular(AppRadius.l),
              boxShadow: AppShadows.glow(color, alpha: 0.35, blur: 22),
            ),
            child: const Center(
              child: Icon(Icons.queue_music_rounded, size: 44, color: Colors.white),
            ),
          ),
          const SizedBox(width: AppSpacing.l),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  playlist.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.titleL,
                    fontWeight: FontWeight.w800,
                    letterSpacing: AppTypography.trackingTightSmall,
                    color: text,
                  ),
                ),
                if (playlist.description != null &&
                    playlist.description!.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.xsPlus),
                  Text(
                    playlist.description!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.caption,
                      color: muted,
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.s),
                Row(
                  children: [
                    Text(
                      '${_items.length} ${_items.length == 1 ? 'episode' : 'episodes'}',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.micro,
                        fontWeight: FontWeight.w600,
                        color: muted,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.s),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.s,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(AppRadius.s),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            playlist.isPublic
                                ? Icons.public_rounded
                                : Icons.lock_rounded,
                            size: 11,
                            color: color,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            playlist.isPublic ? 'Public' : 'Private',
                            style: TextStyle(
                              fontFamily: AppTypography.fontFamily,
                              fontSize: AppTypography.micro,
                              fontWeight: FontWeight.w800,
                              color: color,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          GestureDetector(
            onTap: _showMore,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xs),
              child: Icon(
                Icons.more_horiz_rounded,
                color: muted,
                size: AppIconSizes.action,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Action row ──────────────────────────────────────────────────────

  Widget _buildActions(bool isDark, Color text, Color muted) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
      child: Row(
        children: [
          Expanded(
            child: _ActionButton(
              icon: Icons.play_arrow_rounded,
              label: 'Play',
              background: AppGradients.primary,
              foreground: Colors.white,
              onTap: _items.isEmpty ? null : _playAll,
            ),
          ),
          const SizedBox(width: AppSpacing.s),
          Expanded(
            child: _ActionButton(
              icon: Icons.add_rounded,
              label: 'Add episodes',
              background: LinearGradient(colors: [
                isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : Colors.black.withValues(alpha: 0.05),
                isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : Colors.black.withValues(alpha: 0.05),
              ]),
              foreground: text,
              onTap: _addEpisodes,
            ),
          ),
        ],
      ),
    );
  }

  // ── Episode list (reorderable) ─────────────────────────────────────

  Widget _buildItems(bool isDark, Color text, Color muted) {
    return ReorderableListView.builder(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.xs,
        AppSpacing.xl,
        AppSpacing.xxxl,
      ),
      itemCount: _items.length,
      onReorderItem: (oldIndex, newIndex) => _onReorder(oldIndex, newIndex),
      proxyDecorator: (child, index, animation) => Material(
        color: Colors.transparent,
        elevation: 6,
        borderRadius: BorderRadius.circular(AppRadius.l),
        child: child,
      ),
      itemBuilder: (context, index) {
        final item = _items[index];
        return _PlaylistItemRow(
          key: ValueKey(item.episodeId),
          item: item,
          index: index,
          isDark: isDark,
          text: text,
          muted: muted,
          onPlay: () => _play(item),
          onRemove: () => _removeEpisode(item),
        );
      },
    );
  }

  Future<void> _onReorder(int oldIndex, int newIndex) async {
    final list = [..._items];
    final item = list.removeAt(oldIndex);
    list.insert(newIndex, item);
    setState(() {
      _items = [
        for (var i = 0; i < list.length; i++)
          PlaylistItem(
            episodeId: list[i].episodeId,
            podcastId: list[i].podcastId,
            title: list[i].title,
            duration: list[i].duration,
            number: list[i].number,
            podcastTitle: list[i].podcastTitle,
            coverPhotoId: list[i].coverPhotoId,
            audioUrl: list[i].audioUrl,
            position: i,
          ),
      ];
    });
    try {
      await ref
          .read(playlistRepositoryProvider)
          .reorder(widget.playlistId, list.map((i) => i.episodeId).toList());
    } catch (_) {
      // Keep the local order; the next full reload reconciles with the DB.
    }
  }

  Future<void> _removeEpisode(PlaylistItem item) async {
    final messenger = ScaffoldMessenger.of(context);
    await ref
        .read(playlistRepositoryProvider)
        .removeEpisode(widget.playlistId, item.episodeId);
    if (!mounted) return;
    setState(() => _items.removeWhere((i) => i.episodeId == item.episodeId));
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('Removed from playlist'),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  // ── Add episodes flow ──────────────────────────────────────────────

  Future<void> _addEpisodes() async {
    final podcastRepo = ref.read(podcastRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final podcasts = await podcastRepo.getPodcasts();
      final candidates = <({Podcast podcast, Episode episode})>[];
      // Bound the catalog scan so the picker opens fast.
      for (final podcast in podcasts.take(6)) {
        final episodes = await podcastRepo.getEpisodes(podcast.id);
        for (final episode in episodes.take(12)) {
          candidates.add((podcast: podcast, episode: episode));
        }
      }
      if (!mounted) return;
      _showEpisodePicker(candidates);
    } catch (_) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('No episodes available right now'),
            behavior: SnackBarBehavior.floating,
          ),
        );
    }
  }

  void _showEpisodePicker(List<({Podcast podcast, Episode episode})> candidates) {
    final selected = <int>{};
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.4),
      isScrollControlled: true,
      builder: (sheetContext) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final text =
            AppColors.textPrimary;
        final muted = isDark
            ? AppColors.darkTextSecondary
            : AppColors.lightTextSecondary;

        return StatefulBuilder(
          builder: (context, setSheetState) => FractionallySizedBox(
            heightFactor: 0.85,
            child: SheetChrome(
              title: 'Add episodes',
              children: [
                for (final entry in candidates)
                  GestureDetector(
                    onTap: () {
                      setSheetState(() {
                        if (selected.contains(entry.episode.id)) {
                          selected.remove(entry.episode.id);
                        } else {
                          selected.add(entry.episode.id!);
                        }
                      });
                    },
                    child: Container(
                      margin: const EdgeInsets.only(bottom: AppSpacing.s),
                      padding: const EdgeInsets.all(AppSpacing.m),
                      decoration: BoxDecoration(
                        color: selected.contains(entry.episode.id)
                            ? AppColors.eco.withValues(alpha: 0.1)
                            : (isDark
                                ? Colors.white.withValues(alpha: 0.05)
                                : Colors.black.withValues(alpha: 0.04)),
                        borderRadius: BorderRadius.circular(AppRadius.l),
                        border: selected.contains(entry.episode.id)
                            ? Border.all(
                                color: AppColors.eco.withValues(alpha: 0.5),
                              )
                            : null,
                      ),
                      child: Row(
                        children: [
                          Cover(
                            photoId: entry.podcast.cover,
                            size: 44,
                            radius: AppRadius.m,
                          ),
                          const SizedBox(width: AppSpacing.m),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  entry.episode.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: AppTypography.fontFamily,
                                    fontSize: AppTypography.cardTitle,
                                    fontWeight: FontWeight.w600,
                                    color: text,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${entry.podcast.title} · ${entry.episode.duration}',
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
                          Icon(
                            selected.contains(entry.episode.id)
                                ? Icons.check_circle_rounded
                                : Icons.add_circle_outline_rounded,
                            color: selected.contains(entry.episode.id)
                                ? AppColors.eco
                                : muted,
                            size: AppIconSizes.action,
                          ),
                        ],
                      ),
                    ),
                  ),
              const SizedBox(height: AppSpacing.m),
              SizedBox(
                width: double.infinity,
                height: AppSpacing.primaryButtonHeight,
                child: Material(
                  color: Colors.transparent,
                  child: Ink(
                    decoration: BoxDecoration(
                      gradient: AppGradients.primary,
                      borderRadius: BorderRadius.circular(AppRadius.button),
                    ),
                    child: InkWell(
                      onTap: selected.isEmpty
                          ? null
                          : () async {
                              final repo = ref.read(playlistRepositoryProvider);
                              for (final id in selected) {
                                await repo.addEpisode(widget.playlistId, id);
                              }
                              if (sheetContext.mounted) {
                                Navigator.of(sheetContext).pop();
                              }
                              await _load();
                            },
                      borderRadius: BorderRadius.circular(AppRadius.button),
                      child: Opacity(
                        opacity: selected.isEmpty ? 0.45 : 1,
                        child: Center(
                          child: Text(
                            selected.isEmpty
                                ? 'Select episodes'
                                : 'Add ${selected.length} episode'
                                    '${selected.length == 1 ? '' : 's'}',
                            style: const TextStyle(
                              fontFamily: AppTypography.fontFamily,
                              fontSize: AppTypography.button,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

  // ── Empty state ────────────────────────────────────────────────────

  Widget _buildEmpty(Color muted, bool isDark) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.xxl,
        AppSpacing.xl,
        AppSpacing.xxxl,
      ),
      children: [
        Icon(
          Icons.playlist_add_rounded,
          size: 64,
          color: isDark
              ? Colors.white.withValues(alpha: 0.25)
              : Colors.black.withValues(alpha: 0.2),
        ),
        const SizedBox(height: AppSpacing.l),
        Text(
          'No episodes yet',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.bodyL,
            fontWeight: FontWeight.w800,
            color: muted,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Tap "Add episodes" to fill this playlist\nwith episodes from the catalog.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.body,
            height: 1.5,
            color: muted,
          ),
        ),
      ],
    );
  }

  static void _toast(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }
}

// ── Playlist row ────────────────────────────────────────────────────────

class _PlaylistItemRow extends StatelessWidget {
  const _PlaylistItemRow({
    super.key,
    required this.item,
    required this.index,
    required this.isDark,
    required this.text,
    required this.muted,
    required this.onPlay,
    required this.onRemove,
  });

  final PlaylistItem item;
  final int index;
  final bool isDark;
  final Color text;
  final Color muted;
  final VoidCallback onPlay;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.s),
      child: SurfaceCard(
        onTap: onPlay,
        radius: AppRadius.l,
        padding: const EdgeInsets.all(AppSpacing.m),
        child: Row(
          children: [
            Cover(
              photoId: item.coverPhotoId,
              size: 48,
              radius: AppRadius.m,
            ),
            const SizedBox(width: AppSpacing.mPlus),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.cardTitle,
                      fontWeight: FontWeight.w700,
                      color: text,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${item.podcastTitle} · ${item.duration}',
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
            // Reorder handle (drag) + play + remove actions.
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                GestureDetector(
                  onTap: onPlay,
                  child: Container(
                    width: 32,
                    height: 32,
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
                const SizedBox(width: AppSpacing.s),
                GestureDetector(
                  onTap: onRemove,
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(
                      Icons.remove_circle_outline_rounded,
                      color: muted,
                      size: AppIconSizes.compact,
                    ),
                  ),
                ),
                ReorderableDelayedDragStartListener(
                  index: index,
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(
                      Icons.drag_handle_rounded,
                      color: muted,
                      size: AppIconSizes.compact,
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
}

// ── Action button ───────────────────────────────────────────────────────

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.icon,
    required this.label,
    required this.background,
    required this.foreground,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Gradient background;
  final Color foreground;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: onTap == null ? 0.45 : 1,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 44,
          decoration: BoxDecoration(
            gradient: background,
            borderRadius: BorderRadius.circular(AppRadius.button),
            boxShadow: onTap == null ? null : AppShadows.buttonSmall(AppColors.eco),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: AppIconSizes.compact, color: foreground),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.button,
                    fontWeight: FontWeight.w700,
                    color: foreground,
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

// ── Sheet row (more menu) ───────────────────────────────────────────────

class _SheetRow extends StatelessWidget {
  const _SheetRow({
    required this.icon,
    required this.color,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final text = AppColors.textPrimary;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: AppSpacing.s),
        padding: const EdgeInsets.all(AppSpacing.mPlus),
        decoration: BoxDecoration(
          color: isDark
              ? Colors.white.withValues(alpha: 0.07)
              : Colors.black.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(AppRadius.l),
        ),
        child: Row(
          children: [
            Icon(icon, color: color, size: AppIconSizes.action),
            const SizedBox(width: AppSpacing.m),
            Text(
              label,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.body,
                fontWeight: FontWeight.w600,
                color: text,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Create / edit playlist form sheet ───────────────────────────────────

/// Shared create / edit playlist form (used by the Library rail and the
/// playlist detail page).
class PlaylistFormSheet extends StatefulWidget {
  const PlaylistFormSheet({
    super.key,
    required this.playlist,
    required this.onSave,
  });

  /// Null when creating a new playlist.
  final Playlist? playlist;
  final Future<void> Function(
    String name,
    String? description,
    bool isPublic,
    bool isCollaborative,
  ) onSave;

  @override
  State<PlaylistFormSheet> createState() => _PlaylistFormSheetState();
}

class _PlaylistFormSheetState extends State<PlaylistFormSheet> {
  late final TextEditingController _name;
  late final TextEditingController _description;
  late bool _isPublic;
  late bool _isCollaborative;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.playlist?.name ?? '');
    _description =
        TextEditingController(text: widget.playlist?.description ?? '');
    _isPublic = widget.playlist?.isPublic ?? true;
    _isCollaborative = widget.playlist?.isCollaborative ?? false;
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final text = AppColors.textPrimary;
    final muted =
        AppColors.textSecondary;

    return SheetChrome(
      title: widget.playlist == null ? 'New Playlist' : 'Edit Playlist',
      children: [
        TextField(
          controller: _name,
          autofocus: true,
          maxLength: 60,
          decoration: InputDecoration(
            labelText: 'Name',
            hintText: 'e.g. Morning Focus',
            labelStyle: TextStyle(color: muted),
            counterText: '',
            filled: true,
            fillColor: isDark
                ? Colors.white.withValues(alpha: 0.06)
                : Colors.black.withValues(alpha: 0.04),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.m),
              borderSide: BorderSide.none,
            ),
          ),
          style: TextStyle(color: text),
        ),
        const SizedBox(height: AppSpacing.m),
        TextField(
          controller: _description,
          maxLength: 200,
          decoration: InputDecoration(
            labelText: 'Description (optional)',
            labelStyle: TextStyle(color: muted),
            counterText: '',
            filled: true,
            fillColor: isDark
                ? Colors.white.withValues(alpha: 0.06)
                : Colors.black.withValues(alpha: 0.04),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.m),
              borderSide: BorderSide.none,
            ),
          ),
          style: TextStyle(color: text),
        ),
        const SizedBox(height: AppSpacing.m),
        _ToggleRow(
          icon: Icons.public_rounded,
          title: 'Public playlist',
          subtitle: 'Anyone can see and follow it',
          value: _isPublic,
          onChanged: (v) => setState(() => _isPublic = v),
        ),
        _ToggleRow(
          icon: Icons.group_rounded,
          title: 'Collaborative',
          subtitle: 'Followers can add episodes',
          value: _isCollaborative,
          onChanged: (v) => setState(() => _isCollaborative = v),
        ),
        const SizedBox(height: AppSpacing.l),
        SizedBox(
          width: double.infinity,
          height: AppSpacing.primaryButtonHeight,
          child: Material(
            color: Colors.transparent,
            child: Ink(
              decoration: BoxDecoration(
                gradient: AppGradients.primary,
                borderRadius: BorderRadius.circular(AppRadius.button),
                boxShadow: AppShadows.buttonSmall(AppColors.eco),
              ),
              child: InkWell(
                onTap: _saving
                    ? null
                    : () async {
                        if (_name.text.trim().isEmpty) return;
                        setState(() => _saving = true);
                        await widget.onSave(
                          _name.text.trim(),
                          _description.text.trim(),
                          _isPublic,
                          _isCollaborative,
                        );
                        if (mounted) setState(() => _saving = false);
                      },
                borderRadius: BorderRadius.circular(AppRadius.button),
                child: Center(
                  child: _saving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: SkeletonBusy(),
                        )
                      : Text(
                          widget.playlist == null ? 'Create Playlist' : 'Save',
                          style: const TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: AppTypography.button,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ToggleRow extends StatelessWidget {
  const _ToggleRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final text = AppColors.textPrimary;
    final muted =
        AppColors.textSecondary;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.s),
      child: Row(
        children: [
          Icon(icon, size: 20, color: AppColors.eco),
          const SizedBox(width: AppSpacing.m),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.body,
                    fontWeight: FontWeight.w600,
                    color: text,
                  ),
                ),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.caption,
                    color: muted,
                  ),
                ),
              ],
            ),
          ),
          Switch(
            value: value,
            onChanged: onChanged,
            activeTrackColor: AppColors.eco,
            activeThumbColor: Colors.white,
          ),
        ],
      ),
    );
  }
}
