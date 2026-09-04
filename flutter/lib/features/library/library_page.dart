import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/config/supabase_config.dart';
import '../../core/constants/app_constants.dart';
import '../../core/icons/icon_sizes.dart';
import '../../core/router/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_shadows.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/avatar.dart';
import '../../core/widgets/category_chip.dart';
import '../../core/widgets/cover.dart';
import '../../core/widgets/horizontal_scroll.dart';
import '../../core/widgets/section_entrance.dart';
import '../../core/widgets/section_header.dart';
import '../../core/widgets/sheet_chrome.dart';
import '../../core/widgets/shell_scope.dart';
import '../../core/widgets/surface_card.dart';
import '../../repositories/follow_repository.dart';
import '../../repositories/offline_cache_repository.dart';
import '../../repositories/playlist_repository.dart';
import '../../repositories/podcast_repository.dart';
import '../home/home_data.dart';
import '../player/player_provider.dart';
import '../podcast/podcast_data.dart';
import 'downloads_provider.dart';
import 'library_data.dart';
import 'playlist_data.dart';
import 'playlist_page.dart';

/// Library tab — the user's personal media hub (Sprint 6).
///
/// Every section reads real repository data:
///   • Continue Listening  → `getContinueEntries()` (listening_history)
///   • Recently Played     → history entries (top of `getHistoryEntries()`)
///   • Saved Podcasts      → bookmarks (`getBookmarkedPodcasts()`)
///   • Downloads           → `episode_downloads` (downloadsProvider)
///   • History             → `getHistoryEntries()` (+ delete one / clear all)
///   • Following           → `getFollowing()` (+ unfollow)
///   • Playlists           → `getMyPlaylists()` (full CRUD on detail page)
///
/// Each section has its own loading / empty / error / retry state, the page
/// supports pull-to-refresh, an Apple-style search field filters *inside*
/// the library (history / downloads / playlists / saved / following — never
/// a global search), and when Supabase is configured realtime changes to
/// `listening_history` / `episode_downloads` refresh the page live. History
/// is cached through the offline cache so a stale copy is still viewable
/// offline with a banner.
class LibraryPage extends ConsumerStatefulWidget {
  const LibraryPage({super.key});

  @override
  ConsumerState<LibraryPage> createState() => _LibraryPageState();
}

/// Per-section load state so one failing source never blanks the whole tab.
class _Section<T> {
  T? data;
  bool loading = true;
  String? error;
}

class _LibraryPageState extends ConsumerState<LibraryPage> {
  /// This tab's branch index inside the shell (Home=0, Discover=1, Live=2,
  /// Library=3, Profile=4).
  static const int _tabIndex = 3;

  static const List<String> _filters = [
    'All',
    'Podcasts',
    'Episodes',
    'Playlists',
    'Following',
    'Downloads',
  ];

  String _filter = 'All';
  LibrarySort _sort = LibrarySort.recent;
  bool _active = false;

  final _Section<List<ContinueEntry>> _continue = _Section();
  final _Section<List<LibraryHistoryEntry>> _history = _Section();
  final _Section<List<Podcast>> _saved = _Section();
  final _Section<List<Creator>> _following = _Section();
  final _Section<List<Playlist>> _playlists = _Section();

  final TextEditingController _search = TextEditingController();
  String _query = '';

  /// Cached-offline history rows (shown with a banner when offline).
  List<Map<dynamic, dynamic>> _offlineHistory = const [];
  bool _historyOffline = false;

  RealtimeChannel? _channel;

  @override
  void initState() {
    super.initState();
    _loadAll();
    _setupRealtime();
  }

  @override
  void dispose() {
    _channel?.unsubscribe();
    _search.dispose();
    super.dispose();
  }

  // ── Data loading ────────────────────────────────────────────────────

  Future<void> _loadAll() async {
    final podcastRepo = ref.read(podcastRepositoryProvider);
    final followRepo = ref.read(followRepositoryProvider);
    final playlistRepo = ref.read(playlistRepositoryProvider);

    await Future.wait([
      _loadSection(_continue, podcastRepo.getContinueEntries),
      _loadSection(_history, podcastRepo.getHistoryEntries),
      _loadSection(_saved, podcastRepo.getBookmarkedPodcasts),
      _loadSection(_following, followRepo.getFollowing),
      _loadSection(_playlists, playlistRepo.getMyPlaylists),
    ]);

    if (!mounted) return;
    setState(() {});
    _cacheHistory();
    // Downloads refresh in the background — the section watcher rebuilds.
    ref.read(downloadsProvider.notifier).refresh();
  }

  Future<void> _loadSection<T>(_Section<T> section, Future<T> Function() fetch) async {
    section.loading = true;
    section.error = null;
    try {
      section.data = await fetch();
    } catch (_) {
      section.error = 'Could not load this section.';
      // History has an offline-cache fallback — surface the saved copy.
      if (identical(section, _history)) _readOfflineHistory();
    }
    section.loading = false;
  }

  Future<void> _cacheHistory() async {
    final entries = _history.data;
    if (entries == null) return;
    try {
      final cache = ref.read(offlineCacheRepositoryProvider);
      await cache.write<List<dynamic>>(CacheArea.history, CacheArea.singleKey, [
        for (final e in entries)
          {
            'episodeId': e.episode.id,
            'title': e.episode.title,
            'duration': e.episode.duration,
            'positionSeconds': e.position.inSeconds,
            'durationSeconds': e.duration.inSeconds,
            'playedAt': e.playedAt?.millisecondsSinceEpoch,
            'podcastTitle': e.podcast?.title ?? '',
            'cover': e.podcast?.cover ?? '',
          },
      ]);
    } catch (_) {
      // Cache writes are best-effort.
    }
  }

  Future<void> _readOfflineHistory() async {
    try {
      final cache = ref.read(offlineCacheRepositoryProvider);
      final raw = await cache.readData<List<dynamic>>(
        CacheArea.history,
        CacheArea.singleKey,
      );
      if (!mounted) return;
      if (raw != null && raw.isNotEmpty) {
        setState(() {
          _offlineHistory = raw.cast<Map<dynamic, dynamic>>();
          _historyOffline = true;
        });
      }
    } catch (_) {
      // No cached copy — the error state stays visible.
    }
  }

  /// Optional live refresh: realtime changes to the user's history /
  /// downloads refresh the corresponding sections (Supabase mode only).
  void _setupRealtime() {
    final client = SupabaseConfig.tryResolveClient();
    final uid = client?.auth.currentUser?.id;
    if (client == null || uid == null) return;
    _channel = client
        .channel('library:$uid')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'listening_history',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: uid,
          ),
          callback: (_) => _reloadHistorySection(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'episode_downloads',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: uid,
          ),
          callback: (_) => ref.read(downloadsProvider.notifier).refresh(),
        )
        .subscribe();
  }

  Future<void> _reloadHistorySection() async {
    await _loadSection(
      _history,
      ref.read(podcastRepositoryProvider).getHistoryEntries,
    );
    if (!mounted) return;
    setState(() {});
    _cacheHistory();
  }

  // ── Playlist flows ─────────────────────────────────────────────────

  void _openPlaylist(int id) => context.push(
        AppRoutes.playlist.replaceFirst(':id', '$id'),
      );

  void _createPlaylist() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.4),
      isScrollControlled: true,
      builder: (_) => PlaylistFormSheet(
        playlist: null,
        onSave: (name, description, isPublic, isCollaborative) async {
          await ref.read(playlistRepositoryProvider).createPlaylist(
                name: name,
                description: description,
                isPublic: isPublic,
                isCollaborative: isCollaborative,
              );
          await _reloadPlaylists();
          if (mounted) Navigator.of(context).pop();
        },
      ),
    );
  }

  Future<void> _reloadPlaylists() async {
    await _loadSection(
      _playlists,
      ref.read(playlistRepositoryProvider).getMyPlaylists,
    );
    if (!mounted) return;
    setState(() {});
  }

  void _showAllPlaylists() {
    final text = AppColors.textPrimary;
    final muted =
        AppColors.textSecondary;
    final playlists = _playlists.data ?? const <Playlist>[];

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.4),
      builder: (sheetContext) => SheetChrome(
        title: 'Playlists',
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () {
                Navigator.of(sheetContext).pop();
                _createPlaylist();
              },
              child: const Text(
                'New',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontWeight: FontWeight.w800,
                  color: AppColors.eco,
                ),
              ),
            ),
          ),
          if (playlists.isEmpty)
            Padding(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Text(
                'No playlists yet — tap New to create one.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.body,
                  color: muted,
                ),
              ),
            )
          else
            for (final playlist in playlists)
              GestureDetector(
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _openPlaylist(playlist.id);
                },
                child: Container(
                  margin: const EdgeInsets.only(bottom: AppSpacing.s),
                  padding: const EdgeInsets.all(AppSpacing.m),
                  decoration: BoxDecoration(
                    color: playlist.color.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(AppRadius.l),
                    border: Border.all(
                      color: playlist.color.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.queue_music_rounded,
                        size: AppIconSizes.action,
                        color: playlist.color,
                      ),
                      const SizedBox(width: AppSpacing.m),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              playlist.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: AppTypography.fontFamily,
                                fontSize: AppTypography.cardTitle,
                                fontWeight: FontWeight.w700,
                                color: text,
                              ),
                            ),
                            Text(
                              '${playlist.episodeCount} '
                              '${playlist.episodeCount == 1 ? 'episode' : 'episodes'}'
                              '${playlist.isCollaborative ? ' · Collaborative' : ''}',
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
                        Icons.chevron_right_rounded,
                        color: muted,
                        size: AppIconSizes.action,
                      ),
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scope = context.dependOnInheritedWidgetOfExactType<ShellScope>();
    final active = scope != null && scope.currentIndex == _tabIndex;
    if (active != _active) _active = active;
  }

  // ── Navigation & playback ──────────────────────────────────────────

  void _openPodcast(int id) =>
      context.push(AppRoutes.podcast.replaceFirst(':id', '$id'));

  void _play(Podcast podcast, Episode episode) {
    ref.read(playerProvider.notifier).start(podcast, episode);
    context.push(AppRoutes.player);
  }

  /// Resumes playback at an exact saved position (continue listening /
  /// history / recently played).
  void _resume(Podcast podcast, Episode episode, Duration position) {
    ref.read(playerProvider.notifier).resumeFrom(podcast, episode, position);
    context.push(AppRoutes.player);
  }

  /// Opens the tapped creator's public profile (never the signed-in user's
  /// own profile — that only opens from the Profile tab).
  void _openCreator(Creator creator) {
    final username = creator.handle.replaceFirst('@', '').trim();
    if (username.isEmpty) return;
    context.push(
      AppRoutes.publicProfile.replaceFirst(':username', username),
    );
  }

  // ── History actions ────────────────────────────────────────────────

  /// Adds a history episode to downloads (creates the `episode_downloads`
  /// row so it appears in the Downloads section).
  Future<void> _downloadEntry(LibraryHistoryEntry entry) async {
    final podcast = entry.podcast;
    if (podcast == null) return;
    final messenger = ScaffoldMessenger.of(context);
    final ok = await ref
        .read(downloadsProvider.notifier)
        .download(LibraryDownload(podcast: podcast, episode: entry.episode));
    if (!mounted) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(ok ? 'Download added' : 'Could not download this episode'),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> _deleteHistoryEntry(LibraryHistoryEntry entry) async {
    final messenger = ScaffoldMessenger.of(context);
    final episodeId = entry.episode.id;
    if (episodeId == null) return;
    try {
      await ref.read(podcastRepositoryProvider).removeHistoryEntry(episodeId);
      if (!mounted) return;
      setState(() {
        _history.data?.removeWhere((e) => e.episode.id == episodeId);
      });
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Removed from history'),
            behavior: SnackBarBehavior.floating,
          ),
        );
    } catch (_) {
      if (!mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Could not remove this entry'),
            behavior: SnackBarBehavior.floating,
          ),
        );
    }
  }

  void _confirmClearHistory() {
    final messenger = ScaffoldMessenger.of(context);
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Theme.of(context).brightness == Brightness.dark
            ? AppColors.darkSurface
            : Colors.white,
        title: const Text('Clear listening history?'),
        content: const Text(
          'Every entry will be removed. This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.of(dialogContext).pop();
              await ref.read(podcastRepositoryProvider).clearHistory();
              if (!mounted) return;
              setState(() {
                _history.data = [];
                _offlineHistory = const [];
                _historyOffline = false;
              });
              messenger
                ..hideCurrentSnackBar()
                ..showSnackBar(
                  const SnackBar(
                    content: Text('History cleared'),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
            },
            child: const Text('Clear', style: TextStyle(color: AppColors.coral)),
          ),
        ],
      ),
    );
  }

  Future<void> _unfollowCreator(Creator creator) async {
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Theme.of(context).brightness == Brightness.dark
            ? AppColors.darkSurface
            : Colors.white,
        title: Text('Unfollow ${creator.name.split(' ').first}?'),
        content: const Text(
          'You will stop seeing their new episodes in your library.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Unfollow', style: TextStyle(color: AppColors.coral)),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await ref.read(followRepositoryProvider).unfollow(creator.id);
      if (!mounted) return;
      setState(() {
        _following.data?.removeWhere((c) => c.id == creator.id);
      });
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Unfollowed'),
            behavior: SnackBarBehavior.floating,
          ),
        );
    } catch (_) {
      if (!mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Could not unfollow right now'),
            behavior: SnackBarBehavior.floating,
          ),
        );
    }
  }

  // ── Sorting ────────────────────────────────────────────────────────

  static double _parsePlays(String plays) {
    if (plays.endsWith('M')) {
      return double.parse(plays.substring(0, plays.length - 1)) * 1e6;
    }
    if (plays.endsWith('K')) {
      return double.parse(plays.substring(0, plays.length - 1)) * 1e3;
    }
    return double.tryParse(plays) ?? 0;
  }

  List<LibraryHistoryEntry> _sortedHistory() {
    final list = [...?_history.data];
    switch (_sort) {
      case LibrarySort.recent:
        break;
      case LibrarySort.alpha:
        list.sort((a, b) => a.episode.title
            .toLowerCase()
            .compareTo(b.episode.title.toLowerCase()));
      case LibrarySort.popular:
        list.sort(
          (a, b) => _parsePlays(b.episode.plays).compareTo(_parsePlays(a.episode.plays)),
        );
    }
    return list;
  }

  List<Podcast> _sortedSaved() {
    final list = [...?_saved.data];
    switch (_sort) {
      case LibrarySort.recent:
        break;
      case LibrarySort.alpha:
        list.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
      case LibrarySort.popular:
        list.sort((a, b) => _parsePlays(b.plays).compareTo(_parsePlays(a.plays)));
    }
    return list;
  }

  List<LibraryDownload> _sortedDownloads(List<LibraryDownload> downloads) {
    final list = [...downloads];
    switch (_sort) {
      case LibrarySort.recent:
        break;
      case LibrarySort.alpha:
        list.sort((a, b) => a.episode.title
            .toLowerCase()
            .compareTo(b.episode.title.toLowerCase()));
      case LibrarySort.popular:
        list.sort(
          (a, b) =>
              _parsePlays(b.episode.plays).compareTo(_parsePlays(a.episode.plays)),
        );
    }
    return list;
  }

  String get _sortLabel => switch (_sort) {
        LibrarySort.recent => 'Recent',
        LibrarySort.alpha => 'A–Z',
        LibrarySort.popular => 'Most Played',
      };

  static LibrarySort _sortFromLabel(String label) => switch (label) {
        'Recent' => LibrarySort.recent,
        'Title A–Z' => LibrarySort.alpha,
        _ => LibrarySort.popular,
      };

  void _showSortSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.4),
      builder: (sheetContext) => OptionSheet(
        title: 'Sort Library',
        subtitle: 'Ordering applies to lists on this screen',
        options: const ['Recent', 'Title A–Z', 'Most Played'],
        selected: _sortLabel,
        onSelect: (label) {
          setState(() => _sort = _sortFromLabel(label));
          Navigator.of(sheetContext).pop();
        },
      ),
    );
  }

  // ── Build ─────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final text = AppColors.textPrimary;
    final muted =
        AppColors.textSecondary;
    final downloads = ref.watch(downloadsProvider);

    return Scaffold(
      backgroundColor:
          AppColors.background,
      body: SafeArea(
        top: true,
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppConstants.phoneShellMaxWidth,
            ),
            child: RefreshIndicator(
              color: AppColors.eco,
              onRefresh: _loadAll,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.only(
                  bottom: AppSpacing.navBottom + AppSpacing.xxl,
                ),
                children: [
                  _wrapEntrance(0, _buildHeader(text, muted)),
                  _wrapEntrance(1, _buildSearchField(isDark, muted)),
                  _wrapEntrance(2, _buildFilters(isDark)),
                  if (_historyOffline) _buildOfflineBanner(isDark),
                  if (_query.trim().isNotEmpty)
                    _wrapEntrance(3, _buildSearchResults(isDark, text, muted, downloads))
                  else
                    ..._buildSections(isDark, text, muted, downloads),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _wrapEntrance(int index, Widget child) {
    if (!_active) return child;
    return SectionEntrance(index: index, child: child);
  }

  // ── Header + search ────────────────────────────────────────────────

  Widget _buildHeader(Color text, Color muted) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.xl,
        AppSpacing.xl,
        AppSpacing.m,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Library',
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.headlineS,
                fontWeight: FontWeight.w800,
                letterSpacing: AppTypography.trackingTightSmall,
                color: text,
              ),
            ),
          ),
          _SortPill(label: _sortLabel, muted: muted, onTap: _showSortSheet),
        ],
      ),
    );
  }

  /// Apple-style search: frosted glass, thin hairline border, no outline.
  Widget _buildSearchField(bool isDark, Color muted) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.xs,
        AppSpacing.xl,
        AppSpacing.m,
      ),
      child: Semantics(
        textField: true,
        label: 'Search your library',
        child: Container(
          height: 42,
          decoration: BoxDecoration(
            color: isDark
                ? Colors.white.withValues(alpha: 0.07)
                : AppColors.lightSurface.withValues(alpha: 0.7),
            borderRadius: BorderRadius.circular(AppRadius.circle),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : Colors.black.withValues(alpha: 0.06),
              width: 0.8,
            ),
            boxShadow: isDark ? null : AppShadows.chipRest,
          ),
          child: Row(
            children: [
              const SizedBox(width: AppSpacing.mPlus),
              Icon(Icons.search_rounded, size: AppIconSizes.compact, color: muted),
              const SizedBox(width: AppSpacing.s),
              Expanded(
                child: TextField(
                  controller: _search,
                  onChanged: (value) => setState(() => _query = value),
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.body,
                    color: isDark
                        ? AppColors.darkTextPrimary
                        : AppColors.lightTextPrimary,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Search podcasts, episodes, creators…',
                    hintStyle: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.body,
                      color: muted,
                    ),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ),
              if (_query.isNotEmpty)
                GestureDetector(
                  onTap: () {
                    _search.clear();
                    setState(() => _query = '');
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.s),
                    child: Icon(
                      Icons.cancel_rounded,
                      size: AppIconSizes.compact,
                      color: muted,
                    ),
                  ),
                )
              else
                const SizedBox(width: AppSpacing.m),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFilters(bool isDark) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xl),
      child: HorizontalScroll(
        children: [
          for (final filter in _filters)
            CategoryChip(
              label: filter,
              selected: _filter == filter,
              isDark: isDark,
              onTap: () => setState(() => _filter = filter),
            ),
        ],
      ),
    );
  }

  Widget _buildOfflineBanner(bool isDark) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        0,
        AppSpacing.xl,
        AppSpacing.m,
      ),
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.m),
        decoration: BoxDecoration(
          color: AppColors.amber.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(AppRadius.l),
          border: Border.all(color: AppColors.amber.withValues(alpha: 0.3)),
        ),
        child: Row(
          children: [
            const Icon(Icons.cloud_off_rounded, color: AppColors.amber, size: 18),
            const SizedBox(width: AppSpacing.s),
            Expanded(
              child: Text(
                'Offline — showing a saved copy of your history.',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.caption,
                  fontWeight: FontWeight.w600,
                  color: isDark
                      ? AppColors.darkTextPrimary
                      : AppColors.lightTextPrimary,
                ),
              ),
            ),
            GestureDetector(
              onTap: () {
                setState(() => _historyOffline = false);
                _loadAll();
              },
              child: const Text(
                'Retry',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.caption,
                  fontWeight: FontWeight.w800,
                  color: AppColors.eco,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Search results (library-scoped) ───────────────────────────────

  Widget _buildSearchResults(
    bool isDark,
    Color text,
    Color muted,
    DownloadsState downloads,
  ) {
    final query = _query.trim().toLowerCase();
    final rows = <_SearchRowData>[];

    // History.
    for (final entry in _sortedHistory()) {
      final podcast = entry.podcast;
      if (podcast != null &&
          !_matches(query, [entry.episode.title, podcast.title, podcast.creator])) {
        continue;
      }
      if (podcast == null && !_matches(query, [entry.episode.title])) continue;
      rows.add(_SearchRowData(
        tag: 'History',
        title: entry.episode.title,
        subtitle: podcast?.title ?? '',
        cover: podcast?.cover ?? '',
        onTap: podcast == null
            ? null
            : () => _resume(podcast, entry.episode, entry.position),
      ));
    }

    // Downloads.
    for (final item in _sortedDownloads(downloads.downloads)) {
      if (!_matches(
        query,
        [item.episode.title, item.podcast.title, item.podcast.creator],
      )) {
        continue;
      }
      rows.add(_SearchRowData(
        tag: 'Download',
        title: item.episode.title,
        subtitle: item.podcast.title,
        cover: item.podcast.cover,
        onTap: () => _play(item.podcast, item.episode),
      ));
    }

    // Saved podcasts.
    for (final podcast in _sortedSaved()) {
      if (!_matches(query, [podcast.title, podcast.creator])) continue;
      rows.add(_SearchRowData(
        tag: 'Saved',
        title: podcast.title,
        subtitle: podcast.creator,
        cover: podcast.cover,
        onTap: () => _openPodcast(podcast.id),
      ));
    }

    // Following.
    for (final creator in [...?_following.data]) {
      if (!_matches(query, [creator.name, creator.handle])) continue;
      rows.add(_SearchRowData(
        tag: 'Following',
        title: creator.name,
        subtitle: creator.handle,
        cover: creator.avatar,
        isAvatar: true,
        onTap: () => _openCreator(creator),
      ));
    }

    // Playlists.
    for (final playlist in [...?_playlists.data]) {
      if (!_matches(query, [playlist.name, playlist.description ?? ''])) continue;
      rows.add(_SearchRowData(
        tag: 'Playlist',
        title: playlist.name,
        subtitle: '${playlist.episodeCount} '
            '${playlist.episodeCount == 1 ? 'episode' : 'episodes'}',
        color: playlist.color,
        onTap: () => _openPlaylist(playlist.id),
      ));
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.section),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(title: 'Results for “$_query”'),
          if (rows.isEmpty)
            Padding(
              padding: const EdgeInsets.all(AppSpacing.xxl),
              child: Text(
                'Nothing in your library matches.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.body,
                  color: muted,
                ),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
              child: Column(
                children: [
                  for (final row in rows)
                    _SearchRow(isDark: isDark, text: text, muted: muted, data: row),
                ],
              ),
            ),
        ],
      ),
    );
  }

  static bool _matches(String query, List<String> haystacks) =>
      haystacks.any((h) => h.toLowerCase().contains(query));

  // ── Sections (filtered) ───────────────────────────────────────────

  List<Widget> _buildSections(
    bool isDark,
    Color text,
    Color muted,
    DownloadsState downloads,
  ) {
    final widgets = <Widget>[];
    var index = 3;

    void add(Widget widget) => widgets.add(_wrapEntrance(index++, widget));

    final history = _sortedHistory();
    final continueEntries = _continue.data ?? const <ContinueEntry>[];

    if (_filter == 'All' || _filter == 'Episodes') {
      // Gate on resolvable podcasts so the rails never render empty.
      if (continueEntries.any((e) => e.podcast != null)) {
        add(_buildContinueListening(isDark, continueEntries));
      }
      if (history.any((e) => e.podcast != null)) {
        add(_buildRecentlyPlayed(isDark, history.take(6).toList()));
      }
    }
    if (_filter == 'All' || _filter == 'Podcasts') {
      add(_buildSavedPodcasts(isDark, text, muted));
    }
    if (_filter == 'All' || _filter == 'Downloads') {
      add(_buildDownloads(isDark, text, muted, downloads));
    }
    if (_filter == 'All' || _filter == 'Episodes') {
      add(_buildHistory(isDark, text, muted, history));
    }
    if (_filter == 'All' || _filter == 'Following') {
      add(_buildFollowing(isDark));
    }
    if (_filter == 'All' || _filter == 'Playlists') {
      add(_buildPlaylists(isDark, text, muted));
    }
    return widgets;
  }

  // ── Continue Listening (hidden when empty) ────────────────────────

  Widget _buildContinueListening(bool isDark, List<ContinueEntry> entries) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.section),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader(title: 'Continue Listening'),
          HorizontalScroll(
            children: [
              for (final entry in entries)
                if (entry.podcast != null)
                  _ContinueCard(
                    isDark: isDark,
                    entry: entry,
                    onTap: () => _resume(
                      entry.podcast!,
                      entry.episode,
                      entry.position,
                    ),
                  ),
            ],
          ),
        ],
      ),
    );
  }

  // ── Recently Played (hidden when empty) ───────────────────────────

  Widget _buildRecentlyPlayed(bool isDark, List<LibraryHistoryEntry> entries) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.section),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader(title: 'Recently Played'),
          HorizontalScroll(
            children: [
              for (final entry in entries)
                if (entry.podcast != null)
                  _RecentCard(
                    isDark: isDark,
                    entry: entry,
                    onTap: () => _resume(
                      entry.podcast!,
                      entry.episode,
                      entry.position,
                    ),
                  ),
            ],
          ),
        ],
      ),
    );
  }

  // ── Saved Podcasts (bookmarks) ────────────────────────────────────

  Widget _buildSavedPodcasts(bool isDark, Color text, Color muted) {
    final saved = _sortedSaved();
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.section),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(
            title: 'Saved Podcasts',
            onSeeAll: () => context.go(AppRoutes.discover),
          ),
          _buildSectionContent<List<Podcast>>(
            section: _saved,
            onData: (podcasts) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
              child: Column(
                children: [
                  for (final podcast in podcasts)
                    _LibraryRow(
                      isDark: isDark,
                      text: text,
                      muted: muted,
                      leading: Cover(
                        photoId: podcast.cover,
                        size: 56,
                        radius: AppRadius.thumb,
                      ),
                      title: podcast.title,
                      subtitle: podcast.creator,
                      trailing: _PlayCircle(onTap: () => _openPodcast(podcast.id)),
                      onTap: () => _openPodcast(podcast.id),
                    ),
                ],
              ),
            ),
            empty: _EmptyState(
              icon: Icons.bookmark_border_rounded,
              title: 'No saved podcasts',
              message: 'Tap the bookmark icon on any podcast to save it here.',
              muted: muted,
            ),
            isEmpty: (list) => list.isEmpty,
            fallbackData: saved,
          ),
        ],
      ),
    );
  }

  // ── Downloads (episode_downloads) ─────────────────────────────────

  Widget _buildDownloads(
    bool isDark,
    Color text,
    Color muted,
    DownloadsState downloads,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.section),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader(title: 'Downloads'),
          if (downloads.loading)
            const _SectionSkeleton(rows: 3)
          else if (downloads.error != null)
            _ErrorRetry(message: downloads.error!, onRetry: () {
              ref.read(downloadsProvider.notifier).refresh();
            }, muted: muted)
          else if (downloads.downloads.isEmpty)
            _EmptyState(
              icon: Icons.download_rounded,
              title: 'No downloads yet',
              message: 'Episodes you download appear here and play offline.',
              muted: muted,
            )
          else
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
              child: Column(
                children: [
                  for (final item in _sortedDownloads(downloads.downloads))
                    _LibraryRow(
                      isDark: isDark,
                      text: text,
                      muted: muted,
                      leading: Cover(
                        photoId: item.podcast.cover,
                        size: 48,
                        radius: AppRadius.m,
                      ),
                      title: item.episode.title,
                      subtitle:
                          '${item.podcast.title} · ${item.episode.duration}',
                      trailing: _RemoveButton(
                        busy: downloads.isBusy(item.episode.id ?? -1),
                        onTap: () =>
                            ref.read(downloadsProvider.notifier).remove(item),
                      ),
                      onTap: () => _play(item.podcast, item.episode),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  // ── History (listening_history) ───────────────────────────────────

  Widget _buildHistory(bool isDark, Color text, Color muted, List<LibraryHistoryEntry> history) {
    final header = Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        0,
        AppSpacing.xl,
        AppSpacing.mPlus,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            'History',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.section,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          if (history.isNotEmpty)
            Semantics(
              label: 'Clear listening history',
              button: true,
              child: GestureDetector(
                onTap: _confirmClearHistory,
                behavior: HitTestBehavior.opaque,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                  child: Text(
                    'Clear',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.cardTitle,
                      fontWeight: FontWeight.w600,
                      color: AppColors.coral,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.section),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          header,
          if (_history.loading)
            const _SectionSkeleton(rows: 4)
          else if (_history.error != null && !_historyOffline)
            _ErrorRetry(message: _history.error!, onRetry: _loadAll, muted: muted)
          else if (_historyOffline && history.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
              child: Column(
                children: [
                  for (final row in _offlineHistory) _buildOfflineRow(isDark, text, muted, row),
                ],
              ),
            )
          else if (history.isEmpty)
            _EmptyState(
              icon: Icons.history_rounded,
              title: 'No history yet',
              message: 'Episodes you play show up here.',
              muted: muted,
            )
          else
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
              child: Column(
                children: [
                  for (final entry in history)
                    _HistoryRow(
                      isDark: isDark,
                      text: text,
                      muted: muted,
                      entry: entry,
                      onTap: entry.podcast == null
                          ? null
                          : () => _resume(entry.podcast!, entry.episode, entry.position),
                      onDownload: entry.podcast == null
                          ? null
                          : () => _downloadEntry(entry),
                      onDelete: () => _deleteHistoryEntry(entry),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildOfflineRow(bool isDark, Color text, Color muted, Map<dynamic, dynamic> row) {
    final position = Duration(seconds: (row['positionSeconds'] as num?)?.toInt() ?? 0);
    final duration = Duration(seconds: (row['durationSeconds'] as num?)?.toInt() ?? 0);
    return _LibraryRow(
      isDark: isDark,
      text: text,
      muted: muted,
      leading: Cover(photoId: row['cover'] as String? ?? '', size: 48, radius: AppRadius.m),
      title: row['title'] as String? ?? 'Episode',
      subtitle: row['podcastTitle'] as String? ?? '',
      progress: duration.inSeconds > 0
          ? (position.inSeconds / duration.inSeconds).clamp(0.0, 1.0)
          : 0,
      onTap: null,
    );
  }

  // ── Following ─────────────────────────────────────────────────────

  Widget _buildFollowing(bool isDark) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.section),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(
            title: 'Following',
            onSeeAll: () => context.push(AppRoutes.profile),
          ),
          _buildSectionContent<List<Creator>>(
            section: _following,
            onData: (creators) => HorizontalScroll(
              children: [
                for (final creator in creators)
                  GestureDetector(
                    onTap: () => _openCreator(creator),
                    onLongPress: () => _unfollowCreator(creator),
                    behavior: HitTestBehavior.opaque,
                    child: SizedBox(
                      width: 90,
                      child: Column(
                        children: [
                          Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Avatar(photoId: creator.avatar, size: 64, ring: true),
                              if (creator.verified)
                                const Positioned(
                                  right: -2,
                                  bottom: -2,
                                  child: Icon(
                                    Icons.verified_rounded,
                                    color: AppColors.eco,
                                    size: AppIconSizes.verified,
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.sPlus),
                          Text(
                            creator.name.split(' ').first,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: AppTypography.fontFamily,
                              fontSize: AppTypography.meta,
                              fontWeight: FontWeight.w700,
                              color: isDark
                                  ? AppColors.darkTextPrimary
                                  : AppColors.lightTextPrimary,
                            ),
                          ),
                          Text(
                            creator.followers,
                            style: TextStyle(
                              fontFamily: AppTypography.fontFamily,
                              fontSize: AppTypography.micro,
                              color: isDark
                                  ? AppColors.darkTextSecondary
                                  : AppColors.lightTextSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            empty: _EmptyState(
              icon: Icons.person_add_alt_1_rounded,
              title: 'Not following anyone yet',
              message: 'Long-press a creator here to unfollow.',
              muted: isDark
                  ? AppColors.darkTextSecondary
                  : AppColors.lightTextSecondary,
            ),
            isEmpty: (list) => list.isEmpty,
            fallbackData: _following.data,
          ),
        ],
      ),
    );
  }

  // ── Playlists ─────────────────────────────────────────────────────

  Widget _buildPlaylists(bool isDark, Color text, Color muted) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.section),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(title: 'Playlists', onSeeAll: _showAllPlaylists),
          _buildSectionContent<List<Playlist>>(
            section: _playlists,
            onData: (playlists) => HorizontalScroll(
              children: [
                for (final playlist in playlists)
                  _PlaylistCard(
                    playlist: playlist,
                    text: text,
                    muted: muted,
                    onTap: () => _openPlaylist(playlist.id),
                  ),
                _NewPlaylistCard(muted: muted, onTap: _createPlaylist),
              ],
            ),
            empty: HorizontalScroll(
              children: [
                _NewPlaylistCard(muted: muted, onTap: _createPlaylist),
              ],
            ),
            isEmpty: (list) => list.isEmpty,
            fallbackData: _playlists.data,
          ),
        ],
      ),
    );
  }

  // ── Shared section state wrapper ──────────────────────────────────

  /// Renders loading / error / empty / data for one section.
  Widget _buildSectionContent<T>({
    required _Section<T> section,
    required Widget Function(T data) onData,
    required Widget empty,
    required bool Function(T data) isEmpty,
    T? fallbackData,
  }) {
    if (section.loading) {
      return const _SectionSkeleton(rows: 3);
    }
    final error = section.error;
    if (error != null) {
      return _ErrorRetry(
        message: error,
        onRetry: _loadAll,
        muted: Theme.of(context).brightness == Brightness.dark
            ? AppColors.darkTextSecondary
            : AppColors.lightTextSecondary,
      );
    }
    final data = section.data ?? fallbackData;
    if (data == null || isEmpty(data)) return empty;
    return onData(data);
  }
}

// ═══════════════════════════════════════════════════════════════════
// Helpers
// ═══════════════════════════════════════════════════════════════════

String _timeAgo(DateTime? time) {
  if (time == null) return '';
  final diff = DateTime.now().difference(time);
  if (diff.inMinutes < 1) return 'Just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  if (diff.inDays == 1) return 'Yesterday';
  if (diff.inDays < 7) return '${diff.inDays}d ago';
  if (diff.inDays < 30) return '${(diff.inDays / 7).floor()}w ago';
  return '${(diff.inDays / 30).floor()}mo ago';
}

String _formatRemaining(Duration remaining) {
  final minutes = (remaining.inSeconds / 60).ceil();
  if (minutes <= 0) return '';
  if (minutes < 60) return '$minutes min left';
  final h = minutes ~/ 60;
  final m = minutes % 60;
  return m == 0 ? '$h hr left' : '$h hr $m min left';
}

// ── Sort pill ────────────────────────────────────────────────────────

class _SortPill extends StatelessWidget {
  const _SortPill({required this.label, required this.muted, required this.onTap});

  final String label;
  final Color muted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Semantics(
      label: 'Sort by $label',
      button: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.mPlus),
          decoration: BoxDecoration(
            color: isDark
                ? Colors.white.withValues(alpha: 0.07)
                : AppColors.lightSurface,
            borderRadius: BorderRadius.circular(AppRadius.circle),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : Colors.black.withValues(alpha: 0.07),
            ),
            boxShadow: isDark ? null : AppShadows.chipRest,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.tune_rounded, size: AppIconSizes.compact, color: muted),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.meta,
                  fontWeight: FontWeight.w600,
                  color: muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Continue-listening card ───────────────────────────────────────────

class _ContinueCard extends StatelessWidget {
  const _ContinueCard({required this.isDark, required this.entry, required this.onTap});

  final bool isDark;
  final ContinueEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final podcast = entry.podcast!;
    final muted = AppColors.textSecondary;
    final remaining = entry.duration - entry.position;

    return Semantics(
      label: 'Resume ${entry.episode.title}',
      button: true,
      child: GestureDetector(
        onTap: onTap,
        child: SizedBox(
          width: 200,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Cover(photoId: podcast.cover, size: 200, radius: AppRadius.l),
              const SizedBox(height: AppSpacing.sPlus),
              Text(
                entry.episode.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.cardTitle,
                  fontWeight: FontWeight.w700,
                  color:
                      AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                podcast.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.micro,
                  color: muted,
                ),
              ),
              const SizedBox(height: AppSpacing.s),
              Row(
                children: [
                  Expanded(child: _ProgressBar(percent: entry.progress, isDark: isDark)),
                  const SizedBox(width: AppSpacing.s),
                  Text(
                    _formatRemaining(remaining),
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.micro,
                      fontWeight: FontWeight.w600,
                      color: AppColors.eco,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Recently-played rail card ─────────────────────────────────────────

class _RecentCard extends StatelessWidget {
  const _RecentCard({required this.isDark, required this.entry, required this.onTap});

  final bool isDark;
  final LibraryHistoryEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final podcast = entry.podcast!;
    final titleColor = AppColors.textPrimary;
    final mutedColor = AppColors.textSecondary;

    return Semantics(
      label: 'Resume ${entry.episode.title}',
      button: true,
      child: GestureDetector(
        onTap: onTap,
        child: SizedBox(
          width: 100,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Cover(photoId: podcast.cover, size: 100, radius: AppRadius.l),
              const SizedBox(height: AppSpacing.sPlus),
              Text(
                entry.episode.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.meta,
                  fontWeight: FontWeight.w700,
                  color: titleColor,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                _timeAgo(entry.playedAt),
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.micro,
                  color: mutedColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Shared library row (glass card) ─────────────────────────────────

class _LibraryRow extends StatelessWidget {
  const _LibraryRow({
    required this.isDark,
    required this.text,
    required this.muted,
    required this.leading,
    required this.title,
    required this.subtitle,
    this.trailing,
    this.onTap,
    this.progress,
  });

  final bool isDark;
  final Color text;
  final Color muted;
  final Widget leading;
  final String title;
  final String subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  /// Optional 0..1 playback progress bar under the subtitle.
  final double? progress;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sPlus),
      child: SurfaceCard(
        onTap: onTap,
        radius: AppRadius.button,
        padding: const EdgeInsets.all(AppSpacing.m),
        child: Row(
          children: [
            leading,
            const SizedBox(width: AppSpacing.mPlus),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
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
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.caption,
                      fontWeight: FontWeight.w500,
                      color: muted,
                    ),
                  ),
                  if (progress != null) ...[
                    const SizedBox(height: AppSpacing.xsPlus),
                    _ProgressBar(percent: progress!, isDark: isDark),
                  ],
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.s),
            trailing ?? const SizedBox.shrink(),
          ],
        ),
      ),
    );
  }
}

// ── History row (progress + time + delete) ───────────────────────────

class _HistoryRow extends StatelessWidget {
  const _HistoryRow({
    required this.isDark,
    required this.text,
    required this.muted,
    required this.entry,
    this.onTap,
    this.onDownload,
    required this.onDelete,
  });

  final bool isDark;
  final Color text;
  final Color muted;
  final LibraryHistoryEntry entry;
  final VoidCallback? onTap;
  final VoidCallback? onDownload;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final podcast = entry.podcast;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sPlus),
      child: SurfaceCard(
        onTap: onTap,
        radius: AppRadius.button,
        padding: const EdgeInsets.all(AppSpacing.m),
        child: Row(
          children: [
            Cover(
              photoId: podcast?.cover ?? '',
              size: 48,
              radius: AppRadius.m,
            ),
            const SizedBox(width: AppSpacing.mPlus),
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
                      fontWeight: FontWeight.w700,
                      color: text,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${podcast?.title ?? ''} · ${_timeAgo(entry.playedAt)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.caption,
                      fontWeight: FontWeight.w500,
                      color: muted,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xsPlus),
                  _ProgressBar(percent: entry.progress, isDark: isDark),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.s),
            Text(
              _formatRemaining(entry.duration - entry.position),
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.micro,
                fontWeight: FontWeight.w600,
                color: AppColors.eco,
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            if (onDownload != null)
              GestureDetector(
                onTap: onDownload,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(
                    Icons.download_rounded,
                    size: AppIconSizes.compact,
                    color: AppColors.eco,
                  ),
                ),
              ),
            GestureDetector(
              onTap: onDelete,
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(
                  Icons.close_rounded,
                  size: AppIconSizes.compact,
                  color: muted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Search result row ────────────────────────────────────────────────

class _SearchRowData {
  const _SearchRowData({
    required this.tag,
    required this.title,
    required this.subtitle,
    this.cover = '',
    required this.onTap,
    this.color,
    this.isAvatar = false,
  });

  final String tag;
  final String title;
  final String subtitle;
  final String cover;
  final VoidCallback? onTap;
  final Color? color;
  final bool isAvatar;
}

class _SearchRow extends StatelessWidget {
  const _SearchRow({
    required this.isDark,
    required this.text,
    required this.muted,
    required this.data,
  });

  final bool isDark;
  final Color text;
  final Color muted;
  final _SearchRowData data;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sPlus),
      child: SurfaceCard(
        onTap: data.onTap,
        radius: AppRadius.button,
        padding: const EdgeInsets.all(AppSpacing.m),
        child: Row(
          children: [
            if (data.color != null)
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: data.color!.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(AppRadius.m),
                ),
                child: Icon(
                  Icons.queue_music_rounded,
                  size: AppIconSizes.action,
                  color: data.color,
                ),
              )
            else if (data.isAvatar)
              Avatar(photoId: data.cover, size: 48, ring: true)
            else
              Cover(photoId: data.cover, size: 48, radius: AppRadius.m),
            const SizedBox(width: AppSpacing.mPlus),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    data.title,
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
                    data.subtitle,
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
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.s,
                vertical: 3,
              ),
              decoration: BoxDecoration(
                color: AppColors.eco.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(AppRadius.circle),
              ),
              child: Text(
                data.tag,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.micro,
                  fontWeight: FontWeight.w700,
                  color: AppColors.eco,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Small trailing widgets ───────────────────────────────────────────

/// React-style 34px `${ECO}18` play circle.
class _PlayCircle extends StatelessWidget {
  const _PlayCircle({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Play',
      button: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.accent.withValues(alpha: 0x18 / 255),
          ),
          child: const Icon(
            Icons.play_arrow_rounded,
            color: AppColors.accent,
            size: AppIconSizes.playInline,
          ),
        ),
      ),
    );
  }
}

/// Remove-download action with an in-flight spinner.
class _RemoveButton extends StatelessWidget {
  const _RemoveButton({required this.busy, required this.onTap});

  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Remove download',
      button: true,
      child: GestureDetector(
        onTap: busy ? null : onTap,
        child: Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.coral.withValues(alpha: 0.12),
          ),
          child: busy
              ? const Padding(
                  padding: EdgeInsets.all(7),
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.coral,
                  ),
                )
              : const Icon(
                  Icons.download_done_rounded,
                  color: AppColors.coral,
                  size: AppIconSizes.compact,
                ),
        ),
      ),
    );
  }
}

class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.percent, required this.isDark});

  final double percent;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final track = isDark
        ? Colors.white.withValues(alpha: 0.1)
        : Colors.black.withValues(alpha: 0.08);

    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.micro),
      child: SizedBox(
        height: 3,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: track),
            Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: percent.clamp(0, 1),
                child: const ColoredBox(color: AppColors.eco),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Section states ───────────────────────────────────────────────────

/// Lightweight pulsing skeleton for a section while it loads.
class _SectionSkeleton extends StatefulWidget {
  const _SectionSkeleton({this.rows = 3});

  final int rows;

  @override
  State<_SectionSkeleton> createState() => _SectionSkeletonState();
}

class _SectionSkeletonState extends State<_SectionSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final base = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : Colors.black.withValues(alpha: 0.06);
    final highlight = isDark
        ? Colors.white.withValues(alpha: 0.14)
        : Colors.black.withValues(alpha: 0.1);

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final color = Color.lerp(base, highlight, _controller.value)!;
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
          child: Column(
            children: [
              for (var i = 0; i < widget.rows; i++)
                Container(
                  height: 64,
                  margin: const EdgeInsets.only(bottom: AppSpacing.s),
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(AppRadius.button),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// Error state with a retry action.
class _ErrorRetry extends StatelessWidget {
  const _ErrorRetry({required this.message, required this.onRetry, required this.muted});

  final String message;
  final VoidCallback onRetry;
  final Color muted;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
      child: Column(
        children: [
          const SizedBox(height: AppSpacing.l),
          Icon(Icons.wifi_off_rounded, size: 40, color: muted),
          const SizedBox(height: AppSpacing.s),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.body,
              color: muted,
            ),
          ),
          const SizedBox(height: AppSpacing.m),
          GestureDetector(
            onTap: onRetry,
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.l,
                vertical: AppSpacing.s,
              ),
              decoration: BoxDecoration(
                color: AppColors.eco.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(AppRadius.circle),
              ),
              child: const Text(
                'Retry',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.button,
                  fontWeight: FontWeight.w700,
                  color: AppColors.eco,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Shared empty state for sections with nothing to show yet.
class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.icon,
    required this.title,
    required this.message,
    required this.muted,
  });

  final IconData icon;
  final String title;
  final String message;
  final Color muted;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xl,
        vertical: AppSpacing.l,
      ),
      child: Column(
        children: [
          Icon(icon, size: 40, color: muted.withValues(alpha: 0.7)),
          const SizedBox(height: AppSpacing.s),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.body,
              fontWeight: FontWeight.w700,
              color: muted,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.caption,
              color: muted,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Playlist cards ──────────────────────────────────────────────────

class _PlaylistCard extends StatelessWidget {
  const _PlaylistCard({
    required this.playlist,
    required this.text,
    required this.muted,
    required this.onTap,
  });

  final Playlist playlist;
  final Color text;
  final Color muted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = playlist.color;

    return Semantics(
      label: 'Open ${playlist.name} playlist',
      button: true,
      child: GestureDetector(
        onTap: onTap,
        child: SizedBox(
          width: 150,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 150,
                height: 110,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      color.withValues(alpha: 0.3),
                      color.withValues(alpha: 0.12),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(AppRadius.l),
                  border: Border.all(color: color.withValues(alpha: 0.28 / 255)),
                ),
                child: Center(
                  child: Icon(
                    Icons.queue_music_rounded,
                    size: 36,
                    color: color,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.sPlus),
              Text(
                playlist.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.cardTitle,
                  fontWeight: FontWeight.w700,
                  color: text,
                ),
              ),
              Text(
                '${playlist.episodeCount} ${playlist.episodeCount == 1 ? 'episode' : 'episodes'}',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.caption,
                  color: muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Dashed-style "create your first playlist" empty-state card.
class _NewPlaylistCard extends StatelessWidget {
  const _NewPlaylistCard({required this.muted, required this.onTap});

  final Color muted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Create new playlist',
      button: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 150,
          height: 110,
          decoration: BoxDecoration(
            color: AppColors.eco.withValues(alpha: 0x08 / 255),
            borderRadius: BorderRadius.circular(AppRadius.l),
            border: Border.all(
              color: AppColors.eco.withValues(alpha: 0.28 / 255),
              width: 1.2,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.eco.withValues(alpha: 0x18 / 255),
                ),
                child: const Icon(
                  Icons.add_rounded,
                  color: AppColors.eco,
                  size: AppIconSizes.action,
                ),
              ),
              const SizedBox(height: AppSpacing.s),
              Text(
                'New Playlist',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.meta,
                  fontWeight: FontWeight.w600,
                  color: muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
