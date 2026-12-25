import 'package:ecocast/core/widgets/creator_check.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_constants.dart';
import '../../core/router/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/glass_icon_button.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/widgets/surface_card.dart';
import '../home/home_data.dart';
import '../live/live_data.dart';
import '../live/live_room_screen.dart';
import '../player/player_provider.dart';
import '../../repositories/authentication_repository.dart';
import '../../repositories/follow_repository.dart';
import '../../repositories/podcast_repository.dart';
import '../../repositories/profile_repository.dart';
import '../../core/share/share_models.dart';
import '../share/widgets/universal_share_sheet.dart';
import 'profile_data.dart';
import 'profile_widgets.dart';

/// Public profile of any user — deep-linked via `/profile/<username>`.
///
/// Read-only identity + backend stats, with real Follow / Unfollow (realtime
/// sync), share, report and block entry points. When the username belongs to
/// the signed-in user, the page becomes their own profile entry point
/// ("Edit Profile" → Profile tab).
class PublicProfilePage extends ConsumerStatefulWidget {
  const PublicProfilePage({super.key, required this.username});

  final String username;

  @override
  ConsumerState<PublicProfilePage> createState() => _PublicProfilePageState();
}

class _PublicProfilePageState extends ConsumerState<PublicProfilePage> {
  ProfileView? _profile;
  ProfileStats? _stats;
  List<Podcast> _podcasts = [];
  bool _loading = true;
  String? _error;
  bool _following = false;
  bool _followBusy = false;
  bool _blocked = false;
  bool _isOwn = false;
  LiveRoom? _liveRoom;
  StreamSubscription<bool>? _followSub;
  StreamSubscription<void>? _followCountsSub;

  static const List<String> _reportReasons = [
    'Spam or scam',
    'Harassment or hate',
    'Inappropriate content',
    'Impersonation',
    'Other',
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _followSub?.cancel();
    _followCountsSub?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final profileRepo = ref.read(profileRepositoryProvider);
    try {
      final profile = await profileRepo.getPublicProfile(widget.username);
      ProfileStats stats;
      try {
        stats = await profileRepo.getStats(profile.userId);
      } catch (_) {
        // A statistics outage must not hide the public profile.
        stats = const ProfileStats();
      }
      final current = ref.read(currentUserProvider);
      final isOwn = current?.id == profile.userId;

      var isBlocked = false;
      if (current != null && !isOwn) {
        try {
          isBlocked = await profileRepo.isBlocked(profile.userId);
        } catch (_) {
          // Block-state lookup is optional for rendering public identity.
        }
      }

      List<Podcast> podcasts = const [];
      if (profile.isCreator && !isBlocked) {
        try {
          podcasts = await ref
              .read(podcastRepositoryProvider)
              .getPodcastsForCreator(profile.userId);
        } catch (_) {
          podcasts = const [];
        }
      }

      // LIVE NOW banner: the creator's currently-live room, opened directly
      // from the profile (no Live tab detour).
      LiveRoom? liveRoom;
      if (profile.isCreator && !isBlocked) {
        try {
          liveRoom = await ref
              .read(profileRepositoryProvider)
              .getLiveRoomForCreator(profile.userId);
        } catch (_) {
          liveRoom = null;
        }
      }

      if (!mounted) return;
      setState(() {
        _profile = profile;
        _stats = stats;
        _podcasts = podcasts;
        _isOwn = isOwn;
        _blocked = isBlocked;
        _liveRoom = liveRoom;
        _loading = false;
      });

      if (!isOwn && !isBlocked) {
        _listenFollow(profile.userId);
        _listenFollowCounts(profile.userId);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error =
            'We couldn\'t find @${widget.username.replaceFirst('@', '')}. '
            'The profile may not exist.';
      });
    }
  }

  /// Realtime follow state — emits immediately, then on every backend change.
  void _listenFollow(String userId) {
    _followSub?.cancel();
    _followSub = ref
        .read(followRepositoryProvider)
        .followStatusStream(userId)
        .listen((following) {
          if (mounted) setState(() => _following = following);
        });
  }

  /// Keep both public counters in sync when anyone follows or unfollows
  /// this account, not only when the signed-in viewer taps Follow.
  void _listenFollowCounts(String userId) {
    _followCountsSub?.cancel();
    _followCountsSub = ref
        .read(followRepositoryProvider)
        .followChangesStream(userId)
        .listen((_) => _refreshFollowCounts(userId));
  }

  Future<void> _refreshFollowCounts(String userId) async {
    try {
      final stats = await ref.read(profileRepositoryProvider).getStats(userId);
      if (!mounted || _profile?.userId != userId) return;
      setState(() {
        _stats = stats;
        _profile = _profile?.copyWith(
          followers: stats.followersLabel,
          following: stats.followingLabel,
        );
      });
    } catch (_) {
      // Keep the last confirmed counts visible; pull-to-refresh retries.
    }
  }

  Future<void> _toggleFollow() async {
    final profile = _profile;
    if (profile == null || _followBusy || _isOwn || _blocked) return;

    final repo = ref.read(followRepositoryProvider);
    final previous = _following;
    final next = !previous;
    setState(() {
      _following = next;
      _followBusy = true;
    });

    try {
      if (next) {
        await repo.followUser(profile.userId);
      } else {
        await repo.unfollowUser(profile.userId);
      }
      if (mounted) ref.invalidate(followRevisionProvider);

      // Re-read authoritative counts after the write. The button remains
      // optimistic, while the displayed totals are confirmed by the backend.
      final stats = await ref
          .read(profileRepositoryProvider)
          .getStats(profile.userId);
      if (!mounted) return;
      setState(() {
        _stats = stats;
        _profile = _profile?.copyWith(
          followers: stats.followersLabel,
          following: stats.followingLabel,
        );
      });
    } catch (_) {
      if (mounted) {
        setState(() => _following = previous);
        _toast('Could not update follow state. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _followBusy = false);
    }
  }

  Future<void> _share() async {
    final profile = _profile;
    if (profile == null) return;
    await showUniversalShare(
      context,
      content: ShareContent.creatorProfile(
        id: profile.username.replaceFirst('@', ''),
        title: profile.displayName,
        description: profile.bio,
        thumbnailUrl: profile.avatarUrl,
        creatorName: profile.displayName,
        creatorHandle: profile.username,
      ),
    );
  }

  void _openOverflow() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Theme.of(context).brightness == Brightness.dark
          ? AppColors.darkSurface
          : AppColors.lightSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.flag_rounded, color: AppColors.coral),
                title: const Text('Report profile'),
                subtitle: const Text('We\'ll review this profile'),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _report();
                },
              ),
              ListTile(
                leading: Icon(
                  _blocked ? Icons.person_remove_rounded : Icons.block_rounded,
                  color: AppColors.coral,
                ),
                title: Text(_blocked ? 'Unblock' : 'Block'),
                subtitle: Text(
                  _blocked
                      ? 'Allow @${_profile!.username} to see you again'
                      : '@${_profile!.username} won\'t be able to find you',
                ),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _toggleBlock();
                },
              ),
              const SizedBox(height: AppSpacing.s),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _report() async {
    final profile = _profile;
    if (profile == null) return;
    final reason = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Theme.of(context).brightness == Brightness.dark
          ? AppColors.darkSurface
          : AppColors.lightSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.all(AppSpacing.l),
                child: Text(
                  'Why are you reporting @${profile.username}?',
                  style: const TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.titleM,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              for (final reason in _reportReasons)
                ListTile(
                  title: Text(reason),
                  onTap: () => Navigator.of(sheetContext).pop(reason),
                ),
              const SizedBox(height: AppSpacing.s),
            ],
          ),
        ),
      ),
    );
    if (reason == null || !mounted) return;
    try {
      await ref
          .read(profileRepositoryProvider)
          .reportUser(profile.userId, reason);
      if (mounted) _toast('Thanks — we\'ve received your report.');
    } catch (_) {
      if (mounted) _toast('Could not send the report. Please try again.');
    }
  }

  Future<void> _toggleBlock() async {
    final profile = _profile;
    if (profile == null) return;
    final repo = ref.read(profileRepositoryProvider);

    if (!_blocked) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text('Block @${profile.username}?'),
          content: const Text(
            'You won\'t see their content and they won\'t be able to '
            'follow or message you. You can unblock them anytime.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.coral,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Block'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }

    try {
      if (_blocked) {
        await repo.unblockUser(profile.userId);
      } else {
        await repo.blockUser(profile.userId);
      }
      if (!mounted) return;
      setState(() {
        _blocked = !_blocked;
        _following = false;
      });
      if (_blocked) {
        _toast('@${profile.username} blocked');
      } else {
        _toast('@${profile.username} unblocked');
      }
    } catch (_) {
      if (mounted) _toast('Could not update. Please try again.');
    }
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }

  // ── Build ─────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final text = AppColors.textPrimary;
    final muted = AppColors.textSecondary;

    if (_loading) {
      return Scaffold(
        backgroundColor: AppColors.background,
        body: ListView(
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: const [
            // Avatar + name skeleton
            Center(child: SkeletonCircle(size: 96)),
            SizedBox(height: 16),
            Center(child: SkeletonBlock(width: 180, height: 22)),
            SizedBox(height: 8),
            Center(child: SkeletonBlock(width: 120, height: 14)),
            SizedBox(height: 16),
            // Stats row skeleton
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SkeletonBlock(width: 70, height: 36, radius: AppRadius.l),
                SizedBox(width: 12),
                SkeletonBlock(width: 70, height: 36, radius: AppRadius.l),
                SizedBox(width: 12),
                SkeletonBlock(width: 70, height: 36, radius: AppRadius.l),
              ],
            ),
            SizedBox(height: 24),
            // Content tabs skeleton
            SkeletonListRow(),
            SkeletonListRow(),
            SkeletonListRow(),
            SkeletonListRow(),
          ],
        ),
      );
    }

    final profile = _profile;

    if (_error != null || profile == null) {
      return Scaffold(
        backgroundColor: AppColors.background,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xxl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.person_off_rounded,
                  size: 44,
                  color: muted.withValues(alpha: 0.7),
                ),
                const SizedBox(height: AppSpacing.m),
                Text(
                  _error ?? 'Profile not found.',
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
                  onPressed: _load,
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
      backgroundColor: AppColors.background,
      body: SafeArea(
        top: true,
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppConstants.phoneShellMaxWidth,
            ),
            child: RefreshIndicator(
              onRefresh: _load,
              color: AppColors.eco,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.only(
                  bottom: AppSpacing.navBottom + AppSpacing.xxl,
                ),
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        child: ProfileCoverHero(
                          coverUrl: profile.coverUrl.isEmpty
                              ? null
                              : profile.coverUrl,
                          onBack: () => context.pop(),
                          backSemanticsLabel: 'Back',
                          // Report / Block never apply to your own profile.
                          trailing: _isOwn
                              ? null
                              : GlassIconButton(
                                  icon: Icons.more_horiz_rounded,
                                  size: 38,
                                  onTap: _openOverflow,
                                  semanticsLabel: 'More options',
                                ),
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const SizedBox(height: 180 - 44),
                          _buildIdentity(profile, isDark, text, muted),
                        ],
                      ),
                    ],
                  ),
                  if (!_blocked && _liveRoom != null && !_isOwn)
                    _buildLiveNowBanner(isDark, muted),
                  if (_blocked) _buildBlockedState(muted),
                  if (!_blocked) _buildContent(profile, isDark, text, muted),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildIdentity(
    ProfileView profile,
    bool isDark,
    Color text,
    Color muted,
  ) {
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
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              ProfileAvatarBorder(
                photoId: profile.avatarUrl,
                background: bg,
                cacheBuster: profile.avatarUrl.isNotEmpty
                    ? profile.avatarUrl.hashCode.toString()
                    : null,
              ),
              const Spacer(),
              if (!_blocked && !_isOwn)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.m),
                  child: ProfileFollowPill(
                    following: _following,
                    disabled: _followBusy,
                    onPressed: _toggleFollow,
                  ),
                ),
              if (!_blocked && _isOwn)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.m),
                  child: ProfileOutlineButton(
                    label: 'Edit Profile',
                    muted: muted,
                    onTap: () => context.go(AppRoutes.profile),
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.mPlus),
          Row(
            children: [
              Flexible(
                child: Text(
                  profile.displayName,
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
              if (profile.verified) ...[
                const SizedBox(width: 6),
                CreatorCheck(profile.userId, size: 18),
              ],
            ],
          ),
          const SizedBox(height: 2),
          Text(
            '${profile.handle} · ${profile.isCreator ? 'Creator' : 'Listener'}',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.cardTitle,
              color: muted,
            ),
          ),
          if (profile.joined.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Joined ${profile.joined}',
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.caption,
                color: muted,
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.m),
          if (profile.bio.isNotEmpty)
            Text(
              profile.bio,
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
          Row(
            children: [
              Expanded(
                child: Semantics(
                  label: 'Share profile',
                  button: true,
                  child: ProfileOutlineButton(
                    label: 'Share',
                    height: 44,
                    text: text,
                    muted: muted,
                    onTap: _share,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.s),
              Semantics(
                label: 'More options',
                button: true,
                child: ProfileGlassSquareButton(
                  icon: Icons.more_horiz_rounded,
                  onTap: _openOverflow,
                  semanticsLabel: 'More options',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Prominent "LIVE NOW" banner — tapping it enters the room directly.
  Widget _buildLiveNowBanner(bool isDark, Color muted) {
    final room = _liveRoom!;
    final bannerColor = isDark ? AppColors.redDark : AppColors.red;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.xs,
        AppSpacing.xl,
        AppSpacing.s,
      ),
      child: Semantics(
        label: 'LIVE NOW - ${room.title} - tap to join',
        button: true,
        child: GestureDetector(
          onTap: () {
            context.push(
              AppRoutes.liveRoom,
              extra: LiveRoomRouteArgs(room: room),
            );
          },
          behavior: HitTestBehavior.opaque,
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.l,
              vertical: AppSpacing.m,
            ),
            decoration: BoxDecoration(
              color: bannerColor,
              borderRadius: BorderRadius.circular(AppRadius.l),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.s,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.92),
                    borderRadius: BorderRadius.circular(AppRadius.circle),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.circle, size: 8, color: Color(0xFFE53935)),
                      SizedBox(width: 4),
                      Text(
                        'LIVE NOW',
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.4,
                          color: Color(0xFF7A0C1E),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.m),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        room.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: AppTypography.cardTitle,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                      Text(
                        '${room.listeners} listening',
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: AppTypography.caption,
                          color: Colors.white.withValues(alpha: 0.85),
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.play_circle_fill_rounded,
                  size: 34,
                  color: Colors.white,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStats(ProfileView profile, Color text, Color muted) {
    final stats = _stats ?? const ProfileStats();
    final isCreator = profile.isCreator;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        ProfileStat(
          value: profile.followers.isEmpty
              ? stats.followersLabel
              : profile.followers,
          label: 'Followers',
          text: text,
          muted: muted,
        ),
        ProfileStat(
          value: profile.following.isEmpty
              ? stats.followingLabel
              : profile.following,
          label: 'Following',
          text: text,
          muted: muted,
        ),
        ProfileStat(
          value: isCreator ? '${stats.podcasts}' : stats.hoursLabel,
          label: isCreator ? 'Podcasts' : 'Hours',
          text: text,
          muted: muted,
        ),
        ProfileStat(
          value: isCreator ? stats.playsLabel : '${stats.playlists}',
          label: isCreator ? 'Plays' : 'Playlists',
          text: text,
          muted: muted,
        ),
      ],
    );
  }

  Widget _buildContent(
    ProfileView profile,
    bool isDark,
    Color text,
    Color muted,
  ) {
    final isCreator = profile.isCreator;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildStats(profile, text, muted),
          const SizedBox(height: AppSpacing.xl),
          if (isCreator) ...[
            Text(
              'Podcasts',
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.section,
                fontWeight: FontWeight.w800,
                color: text,
              ),
            ),
            const SizedBox(height: AppSpacing.m),
            if (_podcasts.isEmpty)
              ProfileEmptyState(
                icon: Icons.mic_none_rounded,
                message: 'No published podcasts yet.',
                muted: muted,
              )
            else
              for (final podcast in _podcasts.take(8))
                ProfilePodcastRow(
                  text: text,
                  muted: muted,
                  podcast: podcast,
                  onTap: () => context.push(
                    AppRoutes.podcast.replaceFirst(':id', '${podcast.id}'),
                  ),
                  onPlay: () => _playFirst(podcast),
                ),
            const SizedBox(height: AppSpacing.xl),
          ],
          _buildAbout(profile, muted),
        ],
      ),
    );
  }

  Future<void> _playFirst(Podcast podcast) async {
    try {
      final episodes = await ref
          .read(podcastRepositoryProvider)
          .getEpisodes(podcast.id);
      if (episodes.isEmpty || !mounted) return;
      ref.read(playerProvider.notifier).start(podcast, episodes.first);
      context.push(AppRoutes.player);
    } catch (_) {
      if (mounted) _toast('Could not play this podcast right now.');
    }
  }

  Widget _buildAbout(ProfileView profile, Color muted) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'About',
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.section,
            fontWeight: FontWeight.w800,
            color: Theme.of(context).brightness == Brightness.dark
                ? AppColors.darkTextPrimary
                : AppColors.lightTextPrimary,
          ),
        ),
        const SizedBox(height: AppSpacing.m),
        ProfileAboutCard(
          children: [
            if (profile.website.isNotEmpty)
              ProfileAboutRow(
                icon: Icons.public_rounded,
                iconColor: AppColors.indigo,
                label: 'Website',
                value: profile.website,
                muted: muted,
              ),
            if (profile.country.isNotEmpty)
              ProfileAboutRow(
                icon: Icons.place_rounded,
                iconColor: AppColors.coral,
                label: 'Location',
                value: profile.country,
                muted: muted,
              ),
            if (profile.joined.isNotEmpty)
              ProfileAboutRow(
                icon: Icons.calendar_month_rounded,
                iconColor: AppColors.eco,
                label: 'Joined',
                value: profile.joined,
                muted: muted,
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildBlockedState(Color muted) {
    final profile = _profile!;
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: SurfaceCard(
        radius: AppRadius.button,
        padding: const EdgeInsets.all(AppSpacing.l),
        child: Column(
          children: [
            Icon(
              Icons.block_rounded,
              size: 36,
              color: muted.withValues(alpha: 0.7),
            ),
            const SizedBox(height: AppSpacing.m),
            Text(
              'You blocked @${profile.username}',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.cardTitle,
                fontWeight: FontWeight.w700,
                color: muted,
              ),
            ),
            const SizedBox(height: AppSpacing.s),
            Text(
              'Their podcasts and activity are hidden from you.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.caption,
                color: muted,
              ),
            ),
            const SizedBox(height: AppSpacing.l),
            ProfileOutlineButton(
              label: 'Unblock',
              muted: muted,
              onTap: _toggleBlock,
            ),
          ],
        ),
      ),
    );
  }
}
