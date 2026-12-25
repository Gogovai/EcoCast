import 'dart:async';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_constants.dart';
import '../../core/icons/icon_sizes.dart';
import '../../core/router/app_routes.dart';
import '../../core/services/app_user.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_gradients.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_shadows.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/apple_search_field.dart';
import '../../core/widgets/category_chip.dart';
import '../../core/widgets/live_badge.dart';
import '../../core/widgets/section_entrance.dart';
import '../../core/widgets/shell_scope.dart';
import '../../core/widgets/skeleton.dart';
import '../../repositories/authentication_repository.dart';
import '../../repositories/live_host_repository.dart';
import '../../repositories/live_repository.dart';
import '../player/player_provider.dart';
import 'live_data.dart';
import 'live_host_provider.dart';
import 'live_room_list_provider.dart';
import 'live_room_screen.dart';
import 'widgets/live_discovery_page.dart';

/// Live categories for the chip row, derived from real live rooms.
final liveCategoriesProvider = FutureProvider<List<String>>((ref) async {
  final repo = ref.watch(liveRepositoryProvider);
  try {
    final names = await repo.getCategories();
    if (names.isNotEmpty) return names;
  } catch (e) {
    debugPrint('[live_page] getCategories failed: $e');
  }
  return liveCategories;
});

/// Live tab: a premium live-rooms hub — header + creator-only \"Go Live\" →
/// search → category chips → realtime discovery sections. Tapping a room
/// opens the full [LiveRoomScreen]; \"Go Live\" creates a room owned by the
/// current creator and opens it in host mode.
class LivePage extends ConsumerStatefulWidget {
  const LivePage({super.key});

  @override
  ConsumerState<LivePage> createState() => _LivePageState();
}

class _LivePageState extends ConsumerState<LivePage> {
  /// This tab's branch index inside the shell (Discover=0, Live=1, …).
  static const int _tabIndex = 1;

  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  Timer? _searchDebounce;
  bool _active = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scope = context.dependOnInheritedWidgetOfExactType<ShellScope>();
    final active = scope != null && scope.currentIndex == _tabIndex;
    if (active && !_active) {
      _active = true;
    } else if (!active && _active) {
      _active = false;
    }
  }

  // ── Interactions ──────────────────────────────────────────────────

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    if (_scrollController.position.extentAfter < 400) {
      ref.read(liveRoomListProvider.notifier).loadMore();
    }
  }

  void _selectCategory(String category) =>
      ref.read(liveRoomListProvider.notifier).setCategory(category);

  void _onSearchChanged(String query) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) {
        ref.read(liveRoomListProvider.notifier).setSearch(query);
      }
    });
  }

  void _clearSearch() {
    _searchDebounce?.cancel();
    _searchController.clear();
    ref.read(liveRoomListProvider.notifier).setSearch('');
  }

  /// Opens the Go Live setup flow: topic, description, category and hashtags
  /// are collected, then the room starts immediately in host mode.
  /// Supabase-backed rooms persist to `live_audio_rooms` (RLS-gated); demo
  /// mode falls back to the in-memory host sim.
  Future<void> _goLive() async {
    final messenger = ScaffoldMessenger.of(context);
    final state = ref.read(liveRoomListProvider);
    final initialCategory = state.category == 'All'
        ? 'Technology'
        : state.category;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => _GoLiveSetupSheet(
        initialCategory: initialCategory,
        categories: liveCategories,
        onGoLive:
            (
              title,
              description,
              category,
              tags,
              coverImageBytes,
              coverImageExt,
            ) async {
              Navigator.of(sheetContext).pop();
              try {
                final repo = ref.read(liveHostRepositoryProvider);
                final room = await repo.createRoom(
                  title: title,
                  category: category,
                  description: description,
                  tags: tags,
                  coverImageBytes: coverImageBytes,
                  coverImageExt: coverImageExt,
                );
                if (!mounted) return;
                // Start the host subscription before entering the room so the
                // creator controls and stage state are ready on first frame.
                ref.read(liveHostProvider.notifier).startListening(room.id);
                context.push(
                  AppRoutes.liveRoom,
                  extra: LiveRoomRouteArgs(room: room, isHost: true),
                );
              } catch (e) {
                if (!mounted) return;
                messenger
                  ..hideCurrentSnackBar()
                  ..showSnackBar(
                    SnackBar(
                      content: Text('Could not go live: $e'),
                      behavior: SnackBarBehavior.floating,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.m),
                      ),
                    ),
                  );
              }
            },
      ),
    );
  }

  // ── Build ─────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final background = AppColors.background;
    final user = ref.watch(currentUserProvider);
    final canHost =
        user?.role == UserRole.creator || user?.role == UserRole.admin;
    final listState = ref.watch(liveRoomListProvider);
    // Show the mini player only while something is actually loaded in the
    // shared player (mirrors Home). Closing it stops playback entirely —
    // consistent behavior on every tab.
    final showMiniPlayer = ref.watch(playerProvider).podcast != null;

    return Scaffold(
      backgroundColor: background,
      body: Stack(
        children: [
          // ── Scrollable content ───────────────────────────────
          Positioned.fill(
            child: SafeArea(
              top: true,
              bottom: false,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: AppConstants.phoneShellMaxWidth,
                  ),
                  child: RefreshIndicator(
                    onRefresh: () =>
                        ref.read(liveRoomListProvider.notifier).refresh(),
                    child: _buildBody(
                      isDark,
                      canHost,
                      listState,
                      showMiniPlayer: showMiniPlayer,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(
    bool isDark,
    bool canHost,
    LiveRoomListState listState, {
    required bool showMiniPlayer,
  }) {
    // Full-page states take over the whole scroll area.
    if (listState.error && listState.rooms.isEmpty) {
      return _buildErrorState(isDark);
    }
    if (listState.loading && listState.rooms.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          _wrapEntrance(0, _buildHeader(isDark, 0, canHost)),
          const SizedBox(height: AppSpacing.xl),
          _wrapEntrance(1, _buildSearch()),
          const SizedBox(height: AppSpacing.l),
          _wrapEntrance(2, _buildCategoryChips(isDark)),
          const SizedBox(height: AppSpacing.xl),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: AppSpacing.l),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonBlock(width: 160, height: 18),
                SizedBox(height: AppSpacing.m),
                SkeletonCardRow(count: 3),
                SizedBox(height: AppSpacing.xl),
                SkeletonBlock(width: 140, height: 18),
                SizedBox(height: AppSpacing.m),
                SkeletonCardRow(count: 4, cardWidth: 140, cardHeight: 180),
              ],
            ),
          ),
        ],
      );
    }

    return ListView(
      controller: _scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.only(
        bottom:
            (showMiniPlayer
                ? AppSpacing.navBottomWithMiniPlayer
                : AppSpacing.navBottom) +
            AppSpacing.xxl,
      ),
      children: [
        _wrapEntrance(
          0,
          _buildHeader(isDark, listState.rooms.length, canHost),
        ),
        _wrapEntrance(1, _buildSearch()),
        _wrapEntrance(2, _buildCategoryChips(isDark)),
        if (listState.isEmpty)
          _wrapEntrance(3, _buildEmptyState(isDark, listState))
        else
          _wrapEntrance(3, _buildDiscoverySection(isDark)),
        if (listState.loadingMore)
          const Padding(
            padding: EdgeInsets.all(AppSpacing.xl),
            child: Center(
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  color: AppColors.eco,
                  strokeWidth: 2.5,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildErrorState(bool isDark) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        _wrapEntrance(0, _buildHeader(isDark, 0, false)),
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.xxxl * 2),
          child: Column(
            children: [
              Icon(
                Icons.wifi_off_rounded,
                size: 48,
                color: isDark
                    ? Colors.white.withValues(alpha: 0.3)
                    : Colors.black.withValues(alpha: 0.25),
              ),
              const SizedBox(height: AppSpacing.m),
              Text(
                "Couldn't load live rooms",
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.body,
                  color: isDark
                      ? AppColors.darkTextSecondary
                      : AppColors.lightTextSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.m),
              TextButton.icon(
                onPressed: () =>
                    ref.read(liveRoomListProvider.notifier).refresh(),
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyState(bool isDark, LiveRoomListState state) {
    final searching = state.search.trim().isNotEmpty;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xl,
        vertical: AppSpacing.xxxl,
      ),
      child: Column(
        children: [
          Icon(
            searching ? Icons.search_off_rounded : Icons.mic_none_rounded,
            size: 44,
            color: isDark
                ? Colors.white.withValues(alpha: 0.3)
                : Colors.black.withValues(alpha: 0.25),
          ),
          const SizedBox(height: AppSpacing.m),
          Text(
            searching
                ? 'No rooms match "$state.search"'
                : 'No live rooms right now',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.body,
              color: isDark
                  ? AppColors.darkTextSecondary
                  : AppColors.lightTextSecondary,
            ),
          ),
        ],
      ),
    );
  }

  /// Staggered fade-in-up entrance, replayed whenever this tab becomes the
  /// active shell branch (the tab stays alive in the IndexedStack otherwise).
  Widget _wrapEntrance(int index, Widget child) {
    if (!_active) return child;
    return SectionEntrance(index: index, child: child);
  }

  // ── Header ────────────────────────────────────────────────────────

  Widget _buildHeader(bool isDark, int roomCount, bool canHost) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.xl,
        AppSpacing.xl,
        0,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Live',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.largeTitle,
                    fontWeight: FontWeight.w800,
                    letterSpacing: AppTypography.trackingTight,
                    height: 1.1,
                    color: isDark
                        ? AppColors.darkTextPrimary
                        : AppColors.lightTextPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const LiveDot(),
                    const SizedBox(width: AppSpacing.xs),
                    Flexible(
                      child: Text(
                        '$roomCount ${roomCount == 1 ? 'room' : 'rooms'} live now',
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: AppTypography.meta,
                          fontWeight: FontWeight.w600,
                          color: isDark
                              ? AppColors.darkTextSecondary
                              : AppColors.lightTextSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          // ── Community — creator posts, likes and replies (§37) ──
          Semantics(
            label: 'Community',
            button: true,
            child: GestureDetector(
              onTap: () => context.push(AppRoutes.community),
              behavior: HitTestBehavior.opaque,
              child: Container(
                height: 40,
                width: 40,
                margin: const EdgeInsets.only(right: AppSpacing.s),
                decoration: BoxDecoration(
                  color: AppColors.surfaceElevated,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.border),
                ),
                child: const Icon(
                  Icons.forum_outlined,
                  size: AppIconSizes.compact,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
          ),
          // ── Go Live CTA uses the same roles as start_live_room ──
          if (canHost)
            Semantics(
              label: 'Go live',
              button: true,
              child: GestureDetector(
                onTap: _goLive,
                behavior: HitTestBehavior.opaque,
                child: Container(
                  height: 40,
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.l),
                  decoration: BoxDecoration(
                    gradient: AppGradients.liveButton,
                    borderRadius: BorderRadius.circular(AppRadius.control),
                    boxShadow: AppShadows.buttonSmall(AppColors.eco),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.mic_rounded,
                        color: Colors.white,
                        size: AppIconSizes.compact,
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Text(
                        'Go Live',
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: AppTypography.cardTitle,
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
    );
  }

  // ── Search (shared Apple-style frosted field) ───────────────────

  Widget _buildSearch() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.l,
        AppSpacing.xl,
        0,
      ),
      child: AppleSearchField(
        controller: _searchController,
        hintText: 'Search live rooms, hosts, topics…',
        onChanged: _onSearchChanged,
        onClear: _clearSearch,
      ),
    );
  }

  // ── Category chips ────────────────────────────────────────────────

  Widget _buildCategoryChips(bool isDark) {
    final categories = ref.watch(liveCategoriesProvider).value;
    final list = categories ?? liveCategories;
    final selected = ref.watch(liveRoomListProvider).category;
    return SizedBox(
      width: double.infinity,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.xl,
          AppSpacing.l,
          AppSpacing.xl,
          AppSpacing.l,
        ),
        child: Row(
          children: [
            for (var i = 0; i < list.length; i++) ...[
              if (i > 0) const SizedBox(width: AppSpacing.s),
              CategoryChip(
                label: list[i],
                selected: selected == list[i],
                isDark: isDark,
                onTap: () => _selectCategory(list[i]),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ── Discovery sections ────────────────────────────────────────────

  Widget _buildDiscoverySection(bool isDark) {
    return const LiveDiscoveryPage();
  }
}

// ═══════════════════════════════════════════════════════════════════
// Go Live setup sheet — topic, description, category and hashtags,
// then the room starts immediately (Apple-style creator flow).
// ═══════════════════════════════════════════════════════════════════

class _GoLiveSetupSheet extends StatefulWidget {
  const _GoLiveSetupSheet({
    required this.initialCategory,
    required this.categories,
    required this.onGoLive,
  });

  final String initialCategory;
  final List<String> categories;
  final Future<void> Function(
    String title,
    String description,
    String category,
    List<String> tags,
    Uint8List? coverImageBytes,
    String? coverImageExt,
  )
  onGoLive;

  @override
  State<_GoLiveSetupSheet> createState() => _GoLiveSetupSheetState();
}

class _GoLiveSetupSheetState extends State<_GoLiveSetupSheet> {
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _tagsController = TextEditingController();
  late String _category;
  bool _saving = false;
  Uint8List? _coverBytes;
  String? _coverExt;

  @override
  void initState() {
    super.initState();
    _category = widget.initialCategory;
    // Re-enable the Go Live button as soon as a topic is typed.
    _titleController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _tagsController.dispose();
    super.dispose();
  }

  List<String> get _tags => _tagsController.text
      .split(',')
      .map((t) => t.trim())
      .where((t) => t.isNotEmpty)
      .map((t) => t.startsWith('#') ? t.substring(1) : t)
      .toList();

  Future<void> _submit() async {
    final title = _titleController.text.trim();
    if (title.isEmpty || _saving) return;
    setState(() => _saving = true);
    await widget.onGoLive(
      title,
      _descriptionController.text.trim(),
      _category,
      _tags,
      _coverBytes,
      _coverExt,
    );
    if (mounted) setState(() => _saving = false);
  }

  Future<void> _pickCover() async {
    const types = XTypeGroup(
      label: 'Live room artwork',
      extensions: ['jpg', 'jpeg', 'png', 'webp'],
    );
    final file = await openFile(acceptedTypeGroups: const [types]);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (!mounted) return;
    setState(() {
      _coverBytes = bytes;
      final name = file.name.toLowerCase();
      _coverExt = name.endsWith('.png')
          ? 'png'
          : name.endsWith('.webp')
          ? 'webp'
          : 'jpg';
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final background = isDark
        ? AppColors.glassSheetBackground
        : AppColors.lightSection;
    final textPrimary = AppColors.textPrimary;
    final textSecondary = AppColors.textSecondary;

    return Container(
      decoration: BoxDecoration(
        color: background,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppRadius.xl),
        ),
      ),
      padding: EdgeInsets.only(
        left: AppSpacing.xl,
        right: AppSpacing.xl,
        top: AppSpacing.xl,
        bottom: MediaQuery.of(context).viewInsets.bottom + AppSpacing.xl,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.25)
                      : Colors.black.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.l),
            Text(
              'Go Live',
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.titleS,
                fontWeight: FontWeight.w800,
                color: textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Set up your room — it starts the moment you tap Go Live.',
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.caption,
                color: textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.l),

            OutlinedButton.icon(
              onPressed: _pickCover,
              icon: Icon(
                _coverBytes == null
                    ? Icons.image_outlined
                    : Icons.check_circle_outline_rounded,
              ),
              label: Text(
                _coverBytes == null ? 'Add room cover' : 'Room cover selected',
              ),
            ),
            const SizedBox(height: AppSpacing.m),

            // ── Topic ────────────────────────────────────────────
            TextField(
              controller: _titleController,
              maxLength: 60,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Topic',
                hintText: 'e.g. Startup Stories — Live Q&A',
              ),
            ),
            const SizedBox(height: AppSpacing.m),

            // ── Description ──────────────────────────────────────
            TextField(
              controller: _descriptionController,
              maxLines: 3,
              maxLength: 300,
              decoration: const InputDecoration(
                labelText: 'Description',
                hintText: 'What is this room about?',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: AppSpacing.m),

            // ── Category ─────────────────────────────────────────
            Text(
              'Category',
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.cardTitle,
                fontWeight: FontWeight.w700,
                color: textPrimary,
              ),
            ),
            const SizedBox(height: AppSpacing.s),
            Wrap(
              spacing: AppSpacing.s,
              runSpacing: AppSpacing.s,
              children: [
                for (final c in widget.categories)
                  if (c != 'All')
                    CategoryChip(
                      label: c,
                      selected: _category == c,
                      isDark: isDark,
                      onTap: () => setState(() => _category = c),
                    ),
              ],
            ),
            const SizedBox(height: AppSpacing.l),

            // ── Hashtags ─────────────────────────────────────────
            TextField(
              controller: _tagsController,
              textInputAction: TextInputAction.done,
              decoration: const InputDecoration(
                labelText: 'Hashtags',
                hintText: 'tech, startups, founder (comma separated)',
              ),
            ),
            const SizedBox(height: AppSpacing.l),

            // ── Go Live ─────────────────────────────────────────
            SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton(
                onPressed: _titleController.text.trim().isEmpty || _saving
                    ? null
                    : _submit,
                child: _saving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Go Live'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
