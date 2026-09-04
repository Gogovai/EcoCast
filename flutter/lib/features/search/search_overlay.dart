import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/icons/icon_sizes.dart';
import '../../core/router/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/apple_search_field.dart';
import '../../core/widgets/cover.dart';
import '../../repositories/podcast_repository.dart';
import '../home/home_data.dart' show Creator, Podcast;
import '../discover/discover_launch.dart';
import '../discover/discover_models.dart';
import '../discover/discover_provider.dart';
import '../live/live_room_screen.dart';

/// Embeddable universal search surface.
///
/// Apple Music–style: on the Home tab the pill morphs into this surface
/// **in place** (the tab stays mounted, the floating nav stays visible, and
/// popping back returns to Home exactly where the user left off). One box
/// searches everything — podcasts, episodes, creators, live rooms, hashtags,
/// categories — via the same backend `discover_search` the Discover tab
/// uses, so nothing is mocked and "if nothing relevant exists in Home, query
/// Discover" is automatic (the results ARE Discover's).
class SearchSurface extends ConsumerStatefulWidget {
  const SearchSurface({super.key, this.onBack, this.autoFocus = true});

  /// When provided, a back affordance appears in the header row. Omit to
  /// embed without chrome (callers render their own top bar).
  final VoidCallback? onBack;

  final bool autoFocus;

  @override
  ConsumerState<SearchSurface> createState() => _SearchSurfaceState();
}

/// The `/search` route wrapper — used by deep links and any external entry
/// point. Everything else (Home, and in the future other tabs) embeds
/// [SearchSurface] directly so the bottom navigation stays visible.
class SearchOverlay extends StatelessWidget {
  const SearchOverlay({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: isDark
          ? AppColors.darkBackground
          : AppColors.lightBackground,
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: SearchSurface(onBack: () => context.pop()),
          ),
        ),
      ),
    );
  }
}

class _SearchSurfaceState extends ConsumerState<SearchSurface> {
  final TextEditingController _controller = TextEditingController();
  Timer? _debounce;
  String _query = '';
  bool _loading = false;
  bool _error = false;
  DiscoverSearchResults? _results;

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String text) {
    final q = text.trim();
    setState(() => _loading = true);
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () => _runSearch(q));
  }

  Future<void> _runSearch(String q) async {
    if (q.isEmpty) {
      if (mounted) {
        setState(() {
          _query = '';
          _results = null;
          _error = false;
          _loading = false;
        });
      }
      return;
    }
    try {
      final results = await ref
          .read(podcastRepositoryProvider)
          .discoverSearch(q);
      if (!mounted || _controller.text.trim() != q) return;
      setState(() {
        _query = q;
        _results = results;
        _error = false;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _query = q;
        _error = true;
        _loading = false;
      });
    }
  }

  void _submit(String text) {
    final q = text.trim();
    if (q.isEmpty) return;
    ref.read(searchHistoryProvider.notifier).add(q);
    _runSearch(q);
  }

  void _useQuery(String q) {
    _controller.text = q;
    _controller.selection = TextSelection.collapsed(offset: q.length);
    _submit(q);
  }

  // ── Navigation helpers ───────────────────────────────────────────

  void _openPodcast(int id) => context.push(AppRoutes.podcast.replaceFirst(':id', '$id'));

  void _openCreator(String handle) {
    final username = handle.replaceFirst('@', '');
    if (username.isEmpty) return;
    context.push(AppRoutes.publicProfile.replaceFirst(':username', username));
  }

  void _openLiveRoom(DiscoverLiveRoom room) {
    context.push(
      AppRoutes.liveRoom,
      extra: LiveRoomRouteArgs(room: room.toLiveRoom()),
    );
  }

  void _openDiscover({String? category, String? query}) {
    ref.read(discoverLaunchProvider.notifier).launch(DiscoverLaunch(
      category: category,
      query: query,
    ));
    context.go(AppRoutes.discover);
  }

  // ── Build ────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      children: [
        // ── Top bar: back + morphing search field ────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.m,
            AppSpacing.s,
            AppSpacing.l,
            AppSpacing.m,
          ),
          child: Row(
            children: [
              if (widget.onBack != null) ...[
                Semantics(
                  label: 'Close search',
                  button: true,
                  child: GestureDetector(
                    onTap: widget.onBack,
                    behavior: HitTestBehavior.opaque,
                    child: Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.07)
                            : Colors.black.withValues(alpha: 0.05),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.arrow_back_rounded,
                        size: AppIconSizes.nav,
                        color: isDark
                            ? AppColors.darkTextIcon
                            : AppColors.lightTextTertiary,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.m),
              ],
              Expanded(
                child: AppleSearchField(
                  controller: _controller,
                  hintText: 'Podcasts, creators, episodes, live rooms',
                  autoFocus: widget.autoFocus,
                  loading: _loading,
                  onChanged: _onChanged,
                  onSubmitted: _submit,
                ),
              ),
            ],
          ),
        ),
        // ── Body ──────────────────────────────────────────────
        Expanded(
          child: _query.isEmpty
              ? _buildIdle(isDark)
              : _loading && _results == null
                  ? const Center(
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: AppColors.accent,
                      ),
                    )
                  : _error
                      ? _buildError(isDark)
                      : _buildResults(isDark),
        ),
      ],
    );
  }

  // ── Idle: recent searches ────────────────────────────────────────

  Widget _buildIdle(bool isDark) {
    final history = ref.watch(searchHistoryProvider).value ?? const [];
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.m,
        AppSpacing.xl,
        AppSpacing.xxl,
      ),
      children: [
        if (history.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xxxl * 2),
            child: Column(
              children: [
                Icon(
                  Icons.search_rounded,
                  size: 44,
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.25)
                      : Colors.black.withValues(alpha: 0.2),
                ),
                const SizedBox(height: AppSpacing.m),
                Text(
                  'Search podcasts, creators, episodes\nand live rooms',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.body,
                    height: 1.5,
                    color: isDark
                        ? AppColors.darkTextSecondary
                        : AppColors.lightTextSecondary,
                  ),
                ),
              ],
            ),
          )
        else ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Recent Searches',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.body,
                  fontWeight: FontWeight.w700,
                  color: isDark
                      ? AppColors.darkTextPrimary
                      : AppColors.lightTextPrimary,
                ),
              ),
              GestureDetector(
                onTap: () => ref.read(searchHistoryProvider.notifier).clear(),
                behavior: HitTestBehavior.opaque,
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Text(
                    'Clear',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.cardTitle,
                      fontWeight: FontWeight.w600,
                      color: AppColors.accent,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s),
          Wrap(
            spacing: AppSpacing.s,
            runSpacing: AppSpacing.s,
            children: [
              for (final entry in history.take(20))
                _HistoryChip(
                  query: entry.query,
                  onTap: () => _useQuery(entry.query),
                  onDelete: () =>
                      ref.read(searchHistoryProvider.notifier).remove(entry.query),
                ),
            ],
          ),
        ],
      ],
    );
  }

  // ── Results: grouped sections ────────────────────────────────────

  Widget _buildError(bool isDark) {
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.xxl),
      children: [
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.xxxl * 2),
          child: Column(
            children: [
              Icon(
                Icons.wifi_off_rounded,
                size: 44,
                color: isDark
                    ? Colors.white.withValues(alpha: 0.25)
                    : Colors.black.withValues(alpha: 0.2),
              ),
              const SizedBox(height: AppSpacing.m),
              Text(
                "Couldn't search right now",
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.body,
                  fontWeight: FontWeight.w600,
                  color: isDark
                      ? AppColors.darkTextPrimary
                      : AppColors.lightTextPrimary,
                ),
              ),
              const SizedBox(height: AppSpacing.m),
              OutlinedButton(
                onPressed: () {
                  setState(() {
                    _error = false;
                    _loading = true;
                  });
                  _runSearch(_query);
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.accent,
                  side: BorderSide(color: AppColors.accent.withValues(alpha: 0.4)),
                ),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildResults(bool isDark) {
    final results = _results;
    if (results == null) return const SizedBox.shrink();

    // Suggestions follow the COMMITTED query (updated only by the debounce),
    // so typing never fires a network call per keystroke.
    final suggestions = ref
        .watch(searchSuggestionsProvider(_query))
        .value;

    final sections = <Widget>[
      if (results.podcasts.isNotEmpty)
        _ResultSection(
          title: 'Podcasts',
          child: Column(
            children: [
              for (final p in results.podcasts)
                _PodcastRow(podcast: p, onTap: () => _openPodcast(p.id)),
            ],
          ),
        ),
      if (results.episodes.isNotEmpty)
        _ResultSection(
          title: 'Episodes',
          child: Column(
            children: [
              for (final e in results.episodes)
                _EpisodeRow(hit: e, onTap: () => _openPodcast(e.podcastId)),
            ],
          ),
        ),
      if (results.creators.isNotEmpty)
        _ResultSection(
          title: 'Creators',
          child: Column(
            children: [
              for (final c in results.creators)
                _CreatorRow(creator: c, onTap: () => _openCreator(c.handle)),
            ],
          ),
        ),
      if (results.liveRooms.isNotEmpty)
        _ResultSection(
          title: 'Live Rooms',
          child: Column(
            children: [
              for (final r in results.liveRooms)
                _LiveRoomRow(room: r, onTap: () => _openLiveRoom(r)),
            ],
          ),
        ),
      if (results.hashtags.isNotEmpty)
        _ResultSection(
          title: 'Hashtags',
          child: Wrap(
            spacing: AppSpacing.s,
            runSpacing: AppSpacing.s,
            children: [
              for (final h in results.hashtags)
                _HashtagChip(
                  tag: h.tag,
                  onTap: () => _openDiscover(query: h.tag),
                ),
            ],
          ),
        ),
      if (results.categories.isNotEmpty)
        _ResultSection(
          title: 'Categories',
          child: Wrap(
            spacing: AppSpacing.s,
            runSpacing: AppSpacing.s,
            children: [
              for (final c in results.categories)
                _HashtagChip(
                  tag: c.name,
                  onTap: () => _openDiscover(category: c.name),
                ),
            ],
          ),
        ),
    ];

    if (results.isEmpty && sections.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        children: [
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xxxl * 2),
            child: Column(
              children: [
                Icon(
                  Icons.search_off_rounded,
                  size: 44,
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.25)
                      : Colors.black.withValues(alpha: 0.2),
                ),
                const SizedBox(height: AppSpacing.m),
                Text(
                  'No results for "$_query"',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.body,
                    fontWeight: FontWeight.w600,
                    color: isDark
                        ? AppColors.darkTextPrimary
                        : AppColors.lightTextPrimary,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Nothing relevant here — Discover has more to explore.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.caption,
                    color: isDark
                        ? AppColors.darkTextSecondary
                        : AppColors.lightTextSecondary,
                  ),
                ),
                const SizedBox(height: AppSpacing.l),
                OutlinedButton(
                  onPressed: () => _openDiscover(query: _query),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.accent,
                    side: BorderSide(color: AppColors.accent.withValues(alpha: 0.4)),
                  ),
                  child: const Text('Browse in Discover'),
                ),
              ],
            ),
          ),
        ],
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.s,
        AppSpacing.xl,
        AppSpacing.xxl,
      ),
      children: [
        // Suggestions for the committed query (compact, above results).
        if (suggestions != null && !suggestions.isEmpty)
          _buildSuggestionPills(suggestions, isDark),
        ...sections,
        const SizedBox(height: AppSpacing.m),
        // The results come from the Discover backend — the "query Discover
        // automatically" fallback from the sprint spec, without navigating.
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.explore_outlined,
              size: 13,
              color: isDark
                  ? AppColors.darkTextTertiary
                  : AppColors.lightTextDim,
            ),
            const SizedBox(width: 4),
            Text(
              'Results from Discover · tap a result to open it',
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.micro,
                color: isDark
                    ? AppColors.darkTextTertiary
                    : AppColors.lightTextDim,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSuggestionPills(SearchSuggestionSet s, bool isDark) {
    final rows = <Widget>[];
    if (s.trending.isNotEmpty) {
      rows.add(_SuggestionRow(
        label: 'Trending',
        items: [for (final t in s.trending) t.query],
        isDark: isDark,
        onTap: _useQuery,
      ));
    }
    if (s.hashtags.isNotEmpty) {
      rows.add(_SuggestionRow(
        label: 'Hashtags',
        items: [for (final h in s.hashtags) '#${h.tag}'],
        isDark: isDark,
        onTap: (q) => _useQuery(q.replaceFirst('#', '')),
      ));
    }
    if (rows.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.l),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: rows,
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Result row widgets
// ═══════════════════════════════════════════════════════════════════

class _ResultSection extends StatelessWidget {
  const _ResultSection({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.l, bottom: AppSpacing.s),
          child: Text(
            title,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.body,
              fontWeight: FontWeight.w700,
              color: Theme.of(context).brightness == Brightness.dark
                  ? AppColors.darkTextPrimary
                  : AppColors.lightTextPrimary,
            ),
          ),
        ),
        child,
      ],
    );
  }
}

class _PodcastRow extends StatelessWidget {
  const _PodcastRow({required this.podcast, required this.onTap});

  final Podcast podcast;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      onTap: onTap,
      leading: Cover(photoId: podcast.cover, size: 52, radius: AppRadius.thumb),
      title: Text(
        podcast.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: AppTypography.cardTitle,
          fontWeight: FontWeight.w600,
          color: AppColors.textPrimary,
        ),
      ),
      subtitle: Text(
        podcast.creator,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: AppTypography.caption,
          color:
              AppColors.textSecondary,
        ),
      ),
    );
  }
}

class _EpisodeRow extends StatelessWidget {
  const _EpisodeRow({required this.hit, required this.onTap});

  final EpisodeHit hit;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      onTap: onTap,
      leading: Container(
        width: 52,
        height: 52,
        decoration: BoxDecoration(
          color: isDark
              ? AppColors.darkSurface
              : Colors.black.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(AppRadius.thumb),
        ),
        child: const Icon(Icons.mic_none_rounded, size: 20),
      ),
      title: Text(
        hit.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: AppTypography.cardTitle,
          fontWeight: FontWeight.w600,
          color: AppColors.textPrimary,
        ),
      ),
      subtitle: Text(
        hit.podcastTitle,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: AppTypography.caption,
          color:
              AppColors.textSecondary,
        ),
      ),
    );
  }
}

class _CreatorRow extends StatelessWidget {
  const _CreatorRow({required this.creator, required this.onTap});

  final Creator creator;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      onTap: onTap,
      leading: CircleAvatar(
        radius: 26,
        backgroundColor: isDark ? AppColors.darkSurface : Colors.black.withValues(alpha: 0.05),
        backgroundImage: creator.avatar.isNotEmpty
            ? NetworkImage(creator.avatar)
            : null,
        child: creator.avatar.isEmpty
            ? Icon(
                Icons.person_rounded,
                color: isDark
                    ? AppColors.darkTextSecondary
                    : AppColors.lightTextSecondary,
              )
            : null,
      ),
      title: Text(
        creator.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: AppTypography.cardTitle,
          fontWeight: FontWeight.w600,
          color: AppColors.textPrimary,
        ),
      ),
      subtitle: Text(
        creator.handle,
        style: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: AppTypography.caption,
          color:
              AppColors.textSecondary,
        ),
      ),
    );
  }
}

class _LiveRoomRow extends StatelessWidget {
  const _LiveRoomRow({required this.room, required this.onTap});

  final DiscoverLiveRoom room;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      onTap: onTap,
      leading: Container(
        width: 52,
        height: 52,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF161616), Color(0xFF0D0D0D)],
          ),
          borderRadius: BorderRadius.circular(AppRadius.thumb),
        ),
        child: const Icon(Icons.mic_rounded, color: AppColors.coral, size: 20),
      ),
      title: Text(
        room.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: AppTypography.cardTitle,
          fontWeight: FontWeight.w600,
          color: AppColors.textPrimary,
        ),
      ),
      subtitle: Text(
        '${room.hostName} · ${room.listenersLabel} listening',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: AppTypography.caption,
          color:
              AppColors.textSecondary,
        ),
      ),
      trailing: const Icon(Icons.mic_rounded, size: 18, color: AppColors.coral),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Chips
// ═══════════════════════════════════════════════════════════════════

class _HistoryChip extends StatelessWidget {
  const _HistoryChip({
    required this.query,
    required this.onTap,
    required this.onDelete,
  });

  final String query;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.07)
            : Colors.black.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(AppRadius.circle),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          GestureDetector(
            onTap: onTap,
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.mPlus,
                AppSpacing.s,
                AppSpacing.xs,
                AppSpacing.s,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.history_rounded,
                    size: 14,
                    color: isDark
                        ? AppColors.darkTextSecondary
                        : AppColors.lightTextSecondary,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Text(
                    query,
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.cardTitle,
                      fontWeight: FontWeight.w600,
                      color: isDark
                          ? AppColors.darkTextPrimary
                          : AppColors.lightTextPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          GestureDetector(
            onTap: onDelete,
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.s),
              child: Icon(
                Icons.close_rounded,
                size: 13,
                color: isDark
                    ? AppColors.darkTextTertiary
                    : AppColors.lightTextDim,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HashtagChip extends StatelessWidget {
  const _HashtagChip({required this.tag, required this.onTap});

  final String tag;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.mPlus,
          vertical: AppSpacing.s,
        ),
        decoration: BoxDecoration(
          color: isDark
              ? Colors.white.withValues(alpha: 0.07)
              : Colors.black.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(AppRadius.circle),
          border: Border.all(
            color: AppColors.accent.withValues(alpha: 0.25),
          ),
        ),
        child: Text(
          tag.startsWith('#') ? tag : '#$tag',
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.cardTitle,
            fontWeight: FontWeight.w600,
            color: isDark
                ? AppColors.darkTextPrimary
                : AppColors.lightTextPrimary,
          ),
        ),
      ),
    );
  }
}

class _SuggestionRow extends StatelessWidget {
  const _SuggestionRow({
    required this.label,
    required this.items,
    required this.isDark,
    required this.onTap,
  });

  final String label;
  final List<String> items;
  final bool isDark;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.s),
      child: Row(
        children: [
          Text(
            label,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.caption,
              fontWeight: FontWeight.w700,
              color:
                  AppColors.textDim,
            ),
          ),
          const SizedBox(width: AppSpacing.s),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final item in items) ...[
                    if (item != items.first) const SizedBox(width: AppSpacing.s),
                    _HashtagChip(tag: item, onTap: () => onTap(item)),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
