import 'dart:async';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/animations/app_animations.dart';
import '../../core/constants/app_constants.dart';
import '../../core/icons/icon_sizes.dart';
import '../../core/router/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/avatar.dart';
import '../../core/widgets/cover.dart';
import '../../core/widgets/follow_button.dart';
import '../../core/widgets/glass_icon_button.dart';
import '../../core/widgets/section_entrance.dart';
import '../../core/widgets/shell_scope.dart';
import '../../core/widgets/surface_card.dart';
import '../creator/creator_profile_data.dart';
import '../home/home_data.dart';
import '../library/playlist_data.dart';
import '../player/player_provider.dart';
import '../podcast/podcast_data.dart';
import '../../repositories/authentication_repository.dart';
import '../../repositories/creator_profile_repository.dart';
import '../../repositories/creator_repository.dart';
import '../../repositories/follow_repository.dart';
import '../../repositories/playlist_repository.dart';
import '../../repositories/podcast_repository.dart';
import '../../repositories/profile_repository.dart';
import 'profile_data.dart';
import 'profile_widgets.dart';

/// Profile tab (shell index 4) — the signed-in user's own profile.
///
/// Role-aware: creators get the Studio-style surface (Dashboard / Support /
/// Podcasts / Episodes / Activity), listeners get their personal media hub
/// (Saved / Playlists / Recently Played / About). Every value comes from the
/// repositories — no mock fallbacks in the production path; failures surface
/// an error state with retry.
class ProfilePage extends ConsumerStatefulWidget {
  const ProfilePage({super.key});

  @override
  ConsumerState<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends ConsumerState<ProfilePage> {
  /// This tab's branch index inside the shell (Home=0, Discover=1, Live=2,
  /// Library=3, Profile=4).
  static const int _tabIndex = 4;

  Creator? _creator;
  CreatorProfileSettings? _settings;
  List<Podcast> _podcasts = [];
  List<Episode> _episodes = [];
  List<ProfileActivity> _activity = [];
  List<Podcast> _savedPodcasts = [];
  List<Playlist> _playlists = [];
  List<LibraryHistoryEntry> _recent = [];
  String _bio = '';
  Map<String, String> _stats = const {};

  /// Listener stats (hours listened / playlists) from `get_profile_stats`.
  ProfileStats? _listenerStats;
  bool _loading = true;
  String? _error;
  bool _isCreator = true;
  int _tab = 0;
  bool _active = false;
  StreamSubscription<bool>? _followSub;

  /// Image types accepted by the avatar / banner pickers.
  static const XTypeGroup _imageTypes = XTypeGroup(
    label: 'Images',
    extensions: ['jpg', 'jpeg', 'png', 'webp'],
  );

  String get _tabsLabel => _isCreator ? 'Creator' : 'Listener';

  @override
  void initState() {
    super.initState();
    _loadData();
    _listenFollows();
  }

  @override
  void dispose() {
    _followSub?.cancel();
    super.dispose();
  }

  /// Realtime: when someone follows the signed-in user, refresh the follower
  /// count + activity so the profile never shows stale numbers.
  void _listenFollows() {
    final userId = ref.read(currentUserProvider)?.id;
    if (userId == null) return;
    _followSub = ref
        .read(followRepositoryProvider)
        .followStatusStream(userId)
        .listen((_) => _loadStats());
  }

  Future<void> _loadStats() async {
    try {
      final stats = await ref.read(creatorRepositoryProvider).getStats();
      if (mounted) setState(() => _stats = stats);
    } catch (_) {
      // Non-fatal — keep whatever stats are already on screen.
    }
  }

  Future<void> _loadData() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final creatorRepo = ref.read(creatorRepositoryProvider);
    final podcastRepo = ref.read(podcastRepositoryProvider);
    final profileRepo = ref.read(creatorProfileRepositoryProvider);

    Future<CreatorProfileSettings?> loadSettings() async {
      try {
        return await profileRepo.getSettings();
      } catch (_) {
        return null;
      }
    }

    final currentUserId = ref.read(currentUserProvider)?.id ?? '';

    // Episodes across the creator's own podcasts (never another creator's).
    Future<List<Episode>> loadCreatorEpisodes() async {
      final podcasts =
          await podcastRepo.getPodcastsForCreator(currentUserId);
      final lists = await Future.wait(
        podcasts.map((p) => podcastRepo.getEpisodes(p.id)),
      );
      final episodes = lists.expand((e) => e).toList();
      episodes.sort((a, b) {
        final ia = a.id;
        final ib = b.id;
        if (ia == null && ib == null) return 0;
        if (ia == null) return 1;
        if (ib == null) return -1;
        return ib.compareTo(ia); // higher PublicId = newer
      });
      return episodes;
    }

    try {
      final isCreator = await creatorRepo.isCreator();
      final results = await Future.wait<Object?>([
        creatorRepo.getProfile(),
        creatorRepo.getStats(),
        creatorRepo.getActivity(),
        loadSettings(),
        if (isCreator)
          podcastRepo.getPodcastsForCreator(currentUserId)
        else
          Future.value(const <Podcast>[]),
        if (isCreator)
          loadCreatorEpisodes()
        else
          Future.value(const <Episode>[]),
        if (!isCreator)
          podcastRepo.getBookmarkedPodcasts()
        else
          Future.value(const <Podcast>[]),
        if (!isCreator)
          ref.read(playlistRepositoryProvider).getMyPlaylists()
        else
          Future.value(const <Playlist>[]),
        if (!isCreator)
          podcastRepo.getHistoryEntries()
        else
          Future.value(const <LibraryHistoryEntry>[]),
        if (!isCreator)
          ref
              .read(profileRepositoryProvider)
              .getStats(ref.read(currentUserProvider)?.id ?? '')
        else
          Future.value(null),
      ]);
      if (!mounted) return;
      final creator = results[0] as Creator;
      final stats = results[1] as Map<String, String>;
      final settings = results[3] as CreatorProfileSettings?;
      setState(() {
        _creator = creator;
        _settings = settings;
        _stats = stats;
        _isCreator = isCreator;
        final bio = settings?.bio;
        _bio = (bio != null && bio.isNotEmpty) ? bio : creatorRepo.getBio();
        _activity = results[2] as List<ProfileActivity>;
        _podcasts = results[4] as List<Podcast>;
        _episodes = results[5] as List<Episode>;
        _savedPodcasts = results[6] as List<Podcast>;
        _playlists = results[7] as List<Playlist>;
        _recent = results[8] as List<LibraryHistoryEntry>;
        _listenerStats = results[9] as ProfileStats?;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      // No placeholder fallbacks — surface an actionable error state.
      setState(() {
        _loading = false;
        _error = 'We couldn\'t load your profile. Check your connection '
            'and try again.';
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scope = context.dependOnInheritedWidgetOfExactType<ShellScope>();
    final active = scope != null && scope.currentIndex == _tabIndex;
    if (active != _active) {
      _active = active;
      // Re-read the backend role + stats every time the tab becomes visible
      // so creator activation (or any external change) is reflected.
      if (active && !_loading) _loadData();
    }
  }

  // ── Navigation ────────────────────────────────────────────────────

  void _goHome() => context.go(AppRoutes.home);
  void _openSettings() => context.push(AppRoutes.settings);
  void _openDashboard() => context.push(AppRoutes.dashboard);
  void _openWallet() => context.push(AppRoutes.wallet);

  void _openPodcast(int id) =>
      context.push(AppRoutes.podcast.replaceFirst(':id', '$id'));

  void _openPlaylist(int id) =>
      context.push(AppRoutes.playlist.replaceFirst(':id', '$id'));

  void _play(Podcast? podcast, Episode? episode) {
    if (podcast == null || episode == null) return;
    ref.read(playerProvider.notifier).start(podcast, episode);
    context.push(AppRoutes.player);
  }

  /// Copies the public profile link to the clipboard (real share action).
  Future<void> _shareProfile() async {
    final creator = _creator;
    if (creator == null) return;
    final username = _settings?.username.isNotEmpty == true
        ? _settings!.username
        : creator.handle.replaceFirst('@', '');
    final url = 'https://ecocast.vercel.app/profile/$username';
    await Clipboard.setData(ClipboardData(text: url));
    if (mounted) _toast(context, 'Profile link copied');
  }

  /// Followers / Following sheet backed by the paginated profile lists.
  Future<void> _openProfileList({required bool followers}) async {
    final userId = ref.read(currentUserProvider)?.id;
    if (userId == null) return;
    final profileRepo = ref.read(profileRepositoryProvider);
    final followRepo = ref.read(followRepositoryProvider);
    final muted =
        AppColors.textSecondary;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        maxChildSize: 0.9,
        builder: (_, scrollController) => _ProfileListSheet(
          title: followers ? 'Followers' : 'Following',
          muted: muted,
          loadPage: (offset, limit) => followers
              ? profileRepo.getFollowers(userId, offset: offset, limit: limit)
              : profileRepo.getFollowing(userId, offset: offset, limit: limit),
          followRepo: followRepo,
          scrollController: scrollController,
          onOpen: (view) {
            Navigator.of(context).pop(); // close the sheet first
            context.push(
              AppRoutes.publicProfile.replaceFirst(
                ':username',
                view.username,
              ),
            );
          },
        ),
      ),
    );
  }

  /// Edit-profile dialog with username validation + optimistic updates.
  Future<void> _editProfile() async {
    final creator = _creator;
    final settings = _settings;
    if (creator == null) return;

    final result = await showDialog<_EditProfileResult>(
      context: context,
      builder: (dialogContext) => _EditProfileDialog(
        creator: creator,
        settings: settings,
        initialBio: _bio,
        imageTypes: _imageTypes,
      ),
    );
    if (result == null || !mounted) return;

    final name = result.name;
    final handle = result.handle.replaceFirst('@', '');
    final bio = result.bio;
    final website = result.website;
    final location = result.location;
    final avatarChanged = result.avatarChanged;
    final coverChanged = result.coverChanged;
    final avatarPreview = result.avatarPreview;
    final coverPreview = result.coverPreview;

    if (name.isEmpty && handle.isEmpty && bio.isEmpty) return;

    // Optimistic update: apply locally, reload from the backend on success
    // and restore on failure.
    final previousBio = _bio;
    final previousName = creator.name;
    final previousHandle = creator.handle;
    setState(() {
      _bio = bio.isNotEmpty ? bio : _bio;
      if (name.isNotEmpty) {
        _creator = Creator(
          id: creator.id,
          name: name,
          handle: handle.isNotEmpty ? '@$handle' : creator.handle,
          avatar: creator.avatar,
          followers: creator.followers,
          category: creator.category,
          verified: creator.verified,
          podcasts: creator.podcasts,
        );
      }
    });

    try {
      final repo = ref.read(creatorProfileRepositoryProvider);
      await repo.updateIdentity(
        displayName: name.isEmpty ? creator.name : name,
        username: handle.isEmpty
            ? (settings?.username ?? creator.handle.replaceFirst('@', ''))
            : handle,
        bio: bio,
      );
      if (website != (settings?.website ?? '')) {
        await repo.updateWebsite(website.isEmpty ? null : website);
      }
      if (location != (settings?.country ?? '')) {
        await repo.updateCountry(location);
      }
      if (avatarChanged) await repo.changeAvatar(avatarPreview);
      if (coverChanged) await repo.changeCover(coverPreview);
      await _loadData();
      if (mounted) _toast(context, 'Profile updated');
    } catch (_) {
      if (!mounted) return;
      // Rollback the optimistic values.
      setState(() {
        _bio = previousBio;
        if (name.isNotEmpty) {
          _creator = Creator(
            id: creator.id,
            name: previousName,
            handle: previousHandle,
            avatar: creator.avatar,
            followers: creator.followers,
            category: creator.category,
            verified: creator.verified,
            podcasts: creator.podcasts,
          );
        }
      });
      _toast(context, 'Could not save changes. Please try again.');
    }
  }

  static void _toast(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }

  // ── Build ─────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    // React to a server-side role change (e.g. creator activation) so the
    // profile badge + tabs update immediately without a logout/login.
    // `ref.listen` is only legal inside `build` (Riverpod requirement).
    ref.listen(currentUserProvider, (previous, next) {
      // Ignore the logout transition (next == null) — the router takes the
      // user to Sign In; the tab would otherwise land in an error state.
      if (next == null) return;
      if (previous?.role != next.role) _loadData();
    });

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final text = AppColors.textPrimary;
    final muted =
        AppColors.textSecondary;

    if (_loading) {
      return Scaffold(
        backgroundColor:
            AppColors.background,
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    if (_error != null || _creator == null) {
      return Scaffold(
        backgroundColor:
            AppColors.background,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xxl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.cloud_off_rounded,
                  size: 44,
                  color: muted.withValues(alpha: 0.7),
                ),
                const SizedBox(height: AppSpacing.m),
                Text(
                  _error ?? 'We couldn\'t load your profile.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.cardTitle,
                    color: muted,
                  ),
                ),
                const SizedBox(height: AppSpacing.l),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.eco,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: _loadData,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
      );
    }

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
              onRefresh: _loadData,
              color: AppColors.eco,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.only(
                  bottom: AppSpacing.navBottom + AppSpacing.xxl,
                ),
                children: [
                  _wrapEntrance(
                    0,
                    // The identity is the Stack's only non-positioned child
                    // (it sizes the Stack), while the cover is pinned to the
                    // top and the identity sits on a 136px spacer so its
                    // avatar overlaps the cover by 44px. The identity must
                    // never overflow the Stack's box, or the later ListView
                    // children paint over it and swallow taps on the stats /
                    // actions.
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned(
                          top: 0,
                          left: 0,
                          right: 0,
                          child: _buildCover(),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const SizedBox(height: 180 - 44),
                            _buildProfile(isDark, text, muted),
                          ],
                        ),
                      ],
                    ),
                  ),
                  _wrapEntrance(1, _buildTabs(isDark, text, muted)),
                  _wrapEntrance(2, _buildTabContent(isDark, text, muted)),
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

  // ── Cover hero ────────────────────────────────────────────────────

  Widget _buildCover() {
    return ProfileCoverHero(
      coverUrl: _settings?.coverUrl,
      onBack: _goHome,
      backSemanticsLabel: 'Back to home',
      trailing: GlassIconButton(
        icon: Icons.settings_rounded,
        size: 38,
        onTap: _openSettings,
        semanticsLabel: 'Settings',
      ),
    );
  }

  // ── Identity ──────────────────────────────────────────────────────

  Widget _buildProfile(bool isDark, Color text, Color muted) {
    final bg = AppColors.background;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        0,
        AppSpacing.xl,
        AppSpacing.xl,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Avatar + creator entry point ─────────────────────────
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              ProfileAvatarBorder(
                photoId: _creator!.avatar,
                background: bg,
              ),
              const Spacer(),
              if (_isCreator)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.m),
                  child: ProfileOutlineButton(
                    label: 'Dashboard',
                    muted: muted,
                    onTap: _openDashboard,
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.mPlus),

          // ── Name + verified badge ────────────────────────────────
          Row(
            children: [
              Flexible(
                child: Text(
                  _creator!.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.titleM,
                    fontWeight: FontWeight.w800,
                    letterSpacing: AppTypography.trackingTightSmall,
                    color: text,
                  ),
                ),
              ),
              if (_creator!.verified) ...[
                const SizedBox(width: 6),
                const Icon(
                  Icons.verified_rounded,
                  color: AppColors.eco,
                  size: 18,
                ),
              ],
            ],
          ),
          const SizedBox(height: 2),
          Text(
            '${_creator!.handle} · ${_creator!.category.isEmpty ? _tabsLabel : _creator!.category}',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.cardTitle,
              color: muted,
            ),
          ),
          const SizedBox(height: AppSpacing.m),

          // ── Bio ──────────────────────────────────────────────────
          Text(
            _bio,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.body,
              height: 1.6,
              color: isDark
                  ? Colors.white.withValues(alpha: 0.7)
                  : AppColors.lightTextExtra,
            ),
          ),
          const SizedBox(height: AppSpacing.xl),

          // ── Stats (tap opens the followers / following sheets) ────
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _StatCell(
                value: _stats['followers'] ?? '0',
                label: 'Followers',
                text: text,
                muted: muted,
                onTap: () => _openProfileList(followers: true),
              ),
              _StatCell(
                value: _stats['following'] ?? '0',
                label: 'Following',
                text: text,
                muted: muted,
                onTap: () => _openProfileList(followers: false),
              ),
              _StatCell(
                value: _isCreator
                    ? (_stats['episodes'] ?? '0')
                    : (_listenerStats?.hoursLabel ?? '0'),
                label: _isCreator ? 'Episodes' : 'Hours',
                text: text,
                muted: muted,
              ),
              _StatCell(
                value: _isCreator
                    ? (_stats['plays'] ?? '0')
                    : '${_listenerStats?.playlists ?? 0}',
                label: _isCreator ? 'Plays' : 'Playlists',
                text: text,
                muted: muted,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xl),

          // ── Actions: Edit Profile / Support / share ──────────────
          Row(
            children: [
              Expanded(
                child: Semantics(
                  label: 'Edit profile',
                  button: true,
                  child: ProfileOutlineButton(
                    label: 'Edit Profile',
                    height: 44,
                    text: text,
                    muted: muted,
                    onTap: _editProfile,
                  ),
                ),
              ),
              if (_isCreator) ...[
                const SizedBox(width: AppSpacing.s),
                Expanded(
                  child: Semantics(
                    label: 'Support Creator',
                    button: true,
                    child: ProfileWalletButton(
                      label: 'Support Creator',
                      onTap: _openWallet,
                    ),
                  ),
                ),
              ],
              const SizedBox(width: AppSpacing.s),
              Semantics(
                label: 'Share profile',
                button: true,
                child: ProfileGlassSquareButton(
                  icon: Icons.ios_share_rounded,
                  onTap: _shareProfile,
                  semanticsLabel: 'Share profile',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── Tabs ──────────────────────────────────────────────────────────

  List<String> get _tabs => _isCreator
      ? const ['Podcasts', 'Episodes', 'About', 'Activity']
      : const ['Saved', 'Playlists', 'Recent', 'About'];

  Widget _buildTabs(bool isDark, Color text, Color muted) {
    final border = isDark
        ? Colors.white.withValues(alpha: 0.09)
        : Colors.black.withValues(alpha: 0.07);

    return Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: border)),
      ),
      child: Row(
        children: [
          for (var i = 0; i < _tabs.length; i++)
            Expanded(
              child: GestureDetector(
                onTap: () => setState(() => _tab = i),
                behavior: HitTestBehavior.opaque,
                child: AnimatedContainer(
                  duration: AppAnimations.toggle,
                  curve: Curves.easeOutCubic,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        width: 2,
                        color: _tab == i ? AppColors.eco : Colors.transparent,
                      ),
                    ),
                  ),
                  child: Text(
                    _tabs[i],
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.cardTitle,
                      fontWeight: FontWeight.w700,
                      color: _tab == i ? AppColors.eco : muted,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ── Tab content ───────────────────────────────────────────────────

  Widget _buildTabContent(bool isDark, Color text, Color muted) {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xl),
      child: AnimatedSwitcher(
        duration: AppAnimations.toggle,
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.04),
              end: Offset.zero,
            ).animate(animation),
            child: child,
          ),
        ),
        child: KeyedSubtree(
          key: ValueKey<int>(_tab),
          child: switch (_tab) {
            0 => _isCreator
                ? _buildPodcastsTab(isDark, text, muted)
                : _buildSavedTab(isDark, text, muted),
            1 => _isCreator
                ? _buildEpisodesTab(isDark, text, muted)
                : _buildPlaylistsTab(isDark, text, muted),
            2 => _isCreator
                ? _buildAboutTab(isDark, text, muted)
                : _buildRecentTab(isDark, text, muted),
            _ => _isCreator
                ? _buildActivityTab(isDark, text, muted)
                : _buildAboutTab(isDark, text, muted),
          },
        ),
      ),
    );
  }

  // ── Creator tabs ──────────────────────────────────────────────────

  Widget _buildPodcastsTab(bool isDark, Color text, Color muted) {
    if (_podcasts.isEmpty) {
      return ProfileEmptyState(
        icon: Icons.mic_none_rounded,
        message: 'No podcasts yet — publish one from the Studio.',
        muted: muted,
      );
    }
    return Column(
      children: [
        for (final podcast in _podcasts.take(4))
          ProfilePodcastRow(
            text: text,
            muted: muted,
            podcast: podcast,
            onTap: () => _openPodcast(podcast.id),
            onPlay: () =>
                _play(podcast, _episodes.isNotEmpty ? _episodes.first : null),
          ),
      ],
    );
  }

  Widget _buildEpisodesTab(bool isDark, Color text, Color muted) {
    if (_episodes.isEmpty) {
      return ProfileEmptyState(
        icon: Icons.playlist_play_rounded,
        message: 'No episodes yet.',
        muted: muted,
      );
    }
    return Column(
      children: [
        for (final episode in _episodes)
          ProfileEpisodeRow(
            text: text,
            muted: muted,
            episode: episode,
            onTap: () => _play(
              _podcasts.isNotEmpty ? _podcasts.first : null,
              episode,
            ),
          ),
      ],
    );
  }

  // ── Listener tabs ─────────────────────────────────────────────────

  Widget _buildSavedTab(bool isDark, Color text, Color muted) {
    if (_savedPodcasts.isEmpty) {
      return ProfileEmptyState(
        icon: Icons.bookmark_border_rounded,
        message: 'Podcasts you save will appear here.',
        muted: muted,
      );
    }
    return Column(
      children: [
        for (final podcast in _savedPodcasts.take(6))
          ProfilePodcastRow(
            text: text,
            muted: muted,
            podcast: podcast,
            onTap: () => _openPodcast(podcast.id),
            onPlay: () =>
                _play(podcast, _episodes.isNotEmpty ? _episodes.first : null),
          ),
      ],
    );
  }

  Widget _buildPlaylistsTab(bool isDark, Color text, Color muted) {
    if (_playlists.isEmpty) {
      return ProfileEmptyState(
        icon: Icons.queue_music_rounded,
        message: 'Playlists you create will appear here.',
        muted: muted,
      );
    }
    return Column(
      children: [
        for (final playlist in _playlists.take(6))
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sPlus),
            child: SurfaceCard(
              onTap: () => _openPlaylist(playlist.id),
              radius: AppRadius.button,
              padding: const EdgeInsets.all(AppSpacing.m),
              child: Row(
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.eco.withValues(alpha: 0x18 / 255),
                      borderRadius: BorderRadius.circular(AppRadius.thumb),
                    ),
                    child: const Icon(
                      Icons.queue_music_rounded,
                      color: AppColors.eco,
                      size: AppIconSizes.action,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.mPlus),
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
                        const SizedBox(height: 3),
                        Text(
                          '${playlist.episodeCount} episodes',
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: AppTypography.caption,
                            color: muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildRecentTab(bool isDark, Color text, Color muted) {
    if (_recent.isEmpty) {
      return ProfileEmptyState(
        icon: Icons.history_rounded,
        message: 'Episodes you listen to will appear here.',
        muted: muted,
      );
    }
    return Column(
      children: [
        for (final entry in _recent.take(6))
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sPlus),
            child: SurfaceCard(
              onTap: () => _play(entry.podcast, entry.episode),
              radius: AppRadius.l,
              padding: const EdgeInsets.all(AppSpacing.m),
              child: Row(
                children: [
                  Cover(
                    photoId: entry.podcast?.cover ?? '',
                    size: 52,
                    radius: AppRadius.thumb,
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
                          entry.podcast?.title ?? '',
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
                  Icon(
                    Icons.play_circle_fill_rounded,
                    color: AppColors.eco,
                    size: AppIconSizes.playInline,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  // ── About + Activity ──────────────────────────────────────────────

  Widget _buildAboutTab(bool isDark, Color text, Color muted) {
    final settings = _settings;
    final joined = (settings?.joined.isNotEmpty ?? false)
        ? settings!.joined
        : mockProfileJoined;
    final website = (settings?.website?.isNotEmpty ?? false)
        ? settings!.website!
        : mockProfileWebsite;
    final location = (settings?.country.isNotEmpty ?? false)
        ? settings!.country
        : mockProfileLocation;
    final email =
        ref.watch(currentUserProvider)?.email ?? mockProfileEmail;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _bio,
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.body,
            height: 1.7,
            color: muted,
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        ProfileAboutCard(
          children: [
            ProfileAboutRow(
              icon: Icons.calendar_month_rounded,
              iconColor: AppColors.eco,
              label: 'Joined',
              value: joined,
              muted: muted,
            ),
            ProfileAboutRow(
              icon: Icons.public_rounded,
              iconColor: AppColors.indigo,
              label: 'Website',
              value: website,
              muted: muted,
            ),
            ProfileAboutRow(
              icon: Icons.place_rounded,
              iconColor: AppColors.coral,
              label: 'Location',
              value: location,
              muted: muted,
            ),
            ProfileAboutRow(
              icon: Icons.mail_rounded,
              iconColor: AppColors.amber,
              label: 'Email',
              value: email,
              muted: muted,
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildActivityTab(bool isDark, Color text, Color muted) {
    if (_activity.isEmpty) {
      return ProfileEmptyState(
        icon: Icons.notifications_none_rounded,
        message: 'Your recent activity will appear here.',
        muted: muted,
      );
    }
    return Column(
      children: [
        for (final activity in _activity)
          ProfileActivityRow(
            text: text,
            muted: muted,
            activity: activity,
            onTap: () => context.push(AppRoutes.notifications),
          ),
      ],
    );
  }
}

// ── Edit-profile dialog ───────────────────────────────────────────────

/// Values captured by [_EditProfileDialog] (null result = cancelled).
class _EditProfileResult {
  const _EditProfileResult({
    required this.name,
    required this.handle,
    required this.bio,
    required this.website,
    required this.location,
    required this.avatarChanged,
    required this.coverChanged,
    required this.avatarPreview,
    required this.coverPreview,
  });

  final String name;
  final String handle;
  final String bio;
  final String website;
  final String location;
  final bool avatarChanged;
  final bool coverChanged;
  final String avatarPreview;
  final String? coverPreview;
}

/// Owns the edit form's controllers so they are disposed by the dialog's own
/// State (never while the pop animation still builds the form).
class _EditProfileDialog extends ConsumerStatefulWidget {
  const _EditProfileDialog({
    required this.creator,
    required this.settings,
    required this.initialBio,
    required this.imageTypes,
  });

  final Creator creator;
  final CreatorProfileSettings? settings;
  final String initialBio;
  final XTypeGroup imageTypes;

  @override
  ConsumerState<_EditProfileDialog> createState() => _EditProfileDialogState();
}

class _EditProfileDialogState extends ConsumerState<_EditProfileDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _handleController;
  late final TextEditingController _bioController;
  late final TextEditingController _websiteController;
  late final TextEditingController _locationController;

  late String _avatarPreview;
  String? _coverPreview;
  bool _avatarChanged = false;
  bool _coverChanged = false;
  bool _uploading = false;
  bool _usernameAvailable = true;
  bool _checkingUsername = false;
  String? _usernameError;

  @override
  void initState() {
    super.initState();
    final settings = widget.settings;
    _nameController = TextEditingController(text: widget.creator.name);
    _handleController = TextEditingController(
      text: widget.creator.handle.replaceFirst('@', ''),
    );
    _bioController = TextEditingController(
      text: (settings?.bio.isNotEmpty ?? false) ? settings!.bio : widget.initialBio,
    );
    _websiteController = TextEditingController(text: settings?.website ?? '');
    _locationController =
        TextEditingController(text: settings?.country ?? '');
    _avatarPreview = (settings?.avatarUrl?.isNotEmpty ?? false)
        ? settings!.avatarUrl!
        : widget.creator.avatar;
    _coverPreview = settings?.coverUrl;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _handleController.dispose();
    _bioController.dispose();
    _websiteController.dispose();
    _locationController.dispose();
    super.dispose();
  }

  Future<void> _checkUsername() async {
    final value = _handleController.text.trim().replaceFirst('@', '');
    if (value.isEmpty || value == widget.settings?.username) {
      setState(() => _usernameAvailable = true);
      return;
    }
    setState(() => _checkingUsername = true);
    try {
      final available = await ref
          .read(creatorProfileRepositoryProvider)
          .isUsernameAvailable(value);
      if (mounted) setState(() => _usernameAvailable = available);
    } catch (_) {
      if (mounted) setState(() => _usernameAvailable = true);
    } finally {
      if (mounted) setState(() => _checkingUsername = false);
    }
  }

  Future<void> _pickImage({required bool isAvatar}) async {
    if (_uploading) return;
    final messenger = ScaffoldMessenger.of(context);
    final file = await openFile(acceptedTypeGroups: [widget.imageTypes]);
    if (file == null) return;
    setState(() => _uploading = true);
    try {
      final repo = ref.read(creatorProfileRepositoryProvider);
      final bytes = await file.readAsBytes();
      final extension = file.name.contains('.')
          ? file.name.split('.').last.toLowerCase()
          : 'jpg';
      final url = isAvatar
          ? await repo.uploadAvatarImage(bytes, extension)
          : await repo.uploadCoverImage(bytes, extension);
      if (!mounted) return;
      setState(() {
        if (isAvatar) {
          _avatarPreview = url;
          _avatarChanged = true;
        } else {
          _coverPreview = url;
          _coverChanged = true;
        }
      });
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Upload failed. Please try again.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  void _submit() {
    final handle = _handleController.text.trim().replaceFirst('@', '');
    final handleChanged = handle.isNotEmpty && handle != widget.settings?.username;
    final validHandle = RegExp(r'^[a-zA-Z0-9_.]{3,30}$').hasMatch(handle);
    if (handleChanged && !validHandle) {
      setState(() => _usernameError =
          'Username must be 3–30 letters, numbers, _ or .');
      return;
    }
    if (handleChanged && !_usernameAvailable) {
      setState(() => _usernameError = 'That username is taken — try another.');
      return;
    }
    Navigator.of(context).pop(
      _EditProfileResult(
        name: _nameController.text.trim(),
        handle: _handleController.text.trim().replaceFirst('@', ''),
        bio: _bioController.text.trim(),
        website: _websiteController.text.trim(),
        location: _locationController.text.trim(),
        avatarChanged: _avatarChanged,
        coverChanged: _coverChanged,
        avatarPreview: _avatarPreview,
        coverPreview: _coverPreview,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: Theme.of(context).brightness == Brightness.dark
          ? AppColors.darkSurface
          : AppColors.lightSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.l),
      ),
      title: const Text('Edit Profile'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                ProfilePhotoTile(
                  label: 'Photo',
                  preview: _avatarPreview,
                  circle: true,
                  uploading: _uploading,
                  onTap: () => _pickImage(isAvatar: true),
                ),
                ProfilePhotoTile(
                  label: 'Banner',
                  preview: _coverPreview,
                  circle: false,
                  uploading: _uploading,
                  onTap: () => _pickImage(isAvatar: false),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.l),
            TextField(
              controller: _nameController,
              autofocus: true,
              maxLength: 40,
              decoration: const InputDecoration(
                labelText: 'Display name',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: AppSpacing.m),
            TextField(
              controller: _handleController,
              maxLength: 30,
              onChanged: (_) => _checkUsername(),
              decoration: InputDecoration(
                labelText: 'Username',
                prefixText: '@',
                border: const OutlineInputBorder(),
                helperText: _usernameError ??
                    (_checkingUsername
                        ? 'Checking…'
                        : (_usernameAvailable
                            ? 'Letters, numbers, _ and . only'
                            : 'That username is taken')),
                helperStyle: TextStyle(
                  color: _usernameError != null || !_usernameAvailable
                      ? AppColors.coral
                      : null,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.m),
            TextField(
              controller: _bioController,
              maxLines: 3,
              maxLength: 200,
              decoration: const InputDecoration(
                labelText: 'Bio',
                alignLabelWithHint: true,
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: AppSpacing.m),
            TextField(
              controller: _websiteController,
              maxLength: 80,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'Website',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: AppSpacing.m),
            TextField(
              controller: _locationController,
              maxLength: 60,
              decoration: const InputDecoration(
                labelText: 'Location',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.eco,
            foregroundColor: Colors.white,
          ),
          onPressed: _submit,
          child: const Text('Save'),
        ),
      ],
    );
  }
}

// ── Stat cell (tappable followers/following) ─────────────────────────

class _StatCell extends StatelessWidget {
  const _StatCell({
    required this.value,
    required this.label,
    required this.text,
    required this.muted,
    this.onTap,
  });

  final String value;
  final String label;
  final Color text;
  final Color muted;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final stat = ProfileStat(
      value: value,
      label: label,
      text: text,
      muted: muted,
    );
    if (onTap == null) return stat;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: stat,
    );
  }
}

// ── Followers / Following sheet ──────────────────────────────────────

class _ProfileListSheet extends ConsumerStatefulWidget {
  const _ProfileListSheet({
    required this.title,
    required this.muted,
    required this.loadPage,
    required this.followRepo,
    required this.scrollController,
    required this.onOpen,
  });

  final String title;
  final Color muted;
  final Future<List<ProfileView>> Function(int offset, int limit) loadPage;
  final FollowRepository followRepo;
  final ScrollController scrollController;
  final ValueChanged<ProfileView> onOpen;

  @override
  ConsumerState<_ProfileListSheet> createState() => _ProfileListSheetState();
}

class _ProfileListSheetState extends ConsumerState<_ProfileListSheet> {
  final List<ProfileView> _rows = [];
  bool _loading = false;
  bool _hasMore = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadMore();
  }

  Future<void> _loadMore() async {
    if (_loading || !_hasMore) return;
    setState(() => _loading = true);
    try {
      final page = await widget.loadPage(_rows.length, 25);
      if (!mounted) return;
      setState(() {
        _rows.addAll(page);
        _hasMore = page.length == 25;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load. Pull to retry.';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = AppColors.textPrimary;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(AppSpacing.l),
          child: Text(
            widget.title,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.titleM,
              fontWeight: FontWeight.w800,
              color: text,
            ),
          ),
        ),
        Expanded(
          child: _rows.isEmpty && _error == null
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: () async {
                    _rows.clear();
                    _hasMore = true;
                    _error = null;
                    await _loadMore();
                  },
                  child: ListView.builder(
                    controller: widget.scrollController,
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.xl,
                      0,
                      AppSpacing.xl,
                      AppSpacing.xxl,
                    ),
                    itemCount: _rows.length + (_hasMore ? 1 : 0),
                    itemBuilder: (context, index) {
                      if (index >= _rows.length) {
                        return const Padding(
                          padding: EdgeInsets.all(AppSpacing.l),
                          child: Center(
                            child: SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          ),
                        );
                      }
                      return _ProfileListRow(
                        view: _rows[index],
                        text: text,
                        muted: widget.muted,
                        onTap: () => widget.onOpen(_rows[index]),
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }
}

class _ProfileListRow extends ConsumerStatefulWidget {
  const _ProfileListRow({
    required this.view,
    required this.text,
    required this.muted,
    required this.onTap,
  });

  final ProfileView view;
  final Color text;
  final Color muted;
  final VoidCallback onTap;

  @override
  ConsumerState<_ProfileListRow> createState() => _ProfileListRowState();
}

class _ProfileListRowState extends ConsumerState<_ProfileListRow> {
  bool? _following;

  @override
  void initState() {
    super.initState();
    _loadState();
  }

  Future<void> _loadState() async {
    final following = await ref
        .read(followRepositoryProvider)
        .isFollowingUser(widget.view.userId);
    if (mounted) setState(() => _following = following);
  }

  @override
  Widget build(BuildContext context) {
    final view = widget.view;
    final isSelf = ref.read(currentUserProvider)?.id == view.userId;

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sPlus),
      child: SurfaceCard(
        onTap: widget.onTap,
        radius: AppRadius.button,
        padding: const EdgeInsets.all(AppSpacing.m),
        child: Row(
          children: [
            Avatar(photoId: view.avatarUrl, size: 44),
            const SizedBox(width: AppSpacing.mPlus),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          view.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: AppTypography.cardTitle,
                            fontWeight: FontWeight.w700,
                            color: widget.text,
                          ),
                        ),
                      ),
                      if (view.verified) ...[
                        const SizedBox(width: 4),
                        const Icon(
                          Icons.verified_rounded,
                          color: AppColors.eco,
                          size: 15,
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${view.handle} · ${view.followers} followers',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.caption,
                      color: widget.muted,
                    ),
                  ),
                ],
              ),
            ),
            if (!isSelf) ...[
              const SizedBox(width: AppSpacing.s),
              FollowButton(
                following: _following ?? false,
                onPressed: () {
                  final current = _following;
                  if (current == null) return;
                  final repo = ref.read(followRepositoryProvider);
                  setState(() => _following = !current); // optimistic
                  Future<void>(() async {
                    try {
                      if (current) {
                        await repo.unfollowUser(widget.view.userId);
                      } else {
                        await repo.followUser(widget.view.userId);
                      }
                    } catch (_) {
                      if (mounted) {
                        setState(() => _following = current); // rollback
                      }
                    }
                  });
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}
