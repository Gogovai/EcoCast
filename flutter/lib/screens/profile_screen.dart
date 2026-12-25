import 'package:ecocast/core/widgets/creator_check.dart';

import '../features/home/home_provider.dart' show homeUserProvider;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/router/app_routes.dart';
import '../core/share/share_models.dart';
import '../features/share/widgets/universal_share_sheet.dart';
import '../core/services/app_user.dart';
import '../core/widgets/avatar.dart';
import '../data/ecocast.dart';
import '../features/library/playlist_data.dart' show Playlist;
import '../features/library/library_playback.dart';
import '../features/profile/profile_data.dart';
import '../features/profile/profile_edit_page.dart';
import '../repositories/authentication_repository.dart';
import '../repositories/playlist_repository.dart';
import '../repositories/podcast_repository.dart';
import '../repositories/profile_repository.dart';
import '../responsive/responsive.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

final _profileStatsProvider = FutureProvider.family<ProfileStats, String>((
  ref,
  userId,
) {
  return ref.watch(profileRepositoryProvider).getStats(userId);
});

/// Accounts the signed-in user follows (drives the Followed Creators rail).
final _followedProfilesProvider =
    FutureProvider.family<List<ProfileView>, String>((ref, userId) {
      return ref.watch(profileRepositoryProvider).getFollowing(userId);
    });

/// Playlists the signed-in user follows (Saved Playlists rail).
final _followedPlaylistsProvider = FutureProvider.autoDispose
    .family<List<Playlist>, String>(
      (ref, _) => ref.watch(playlistRepositoryProvider).getFollowedPlaylists(),
    );

/// Real listening history (Recent Activity timeline).
final _profileHistoryProvider = FutureProvider.autoDispose
    .family<List<LibraryHistoryEntry>, String>(
      (ref, _) => ref.watch(podcastRepositoryProvider).getHistoryEntries(),
    );

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key, this.onBackToHome});

  final VoidCallback? onBackToHome;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    final stats = user == null
        ? null
        : ref.watch(_profileStatsProvider(user.id)).value;
    final isCreator = user?.isCreator == true;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        child: ResponsiveFrame(
          child: ListView(
            padding: const EdgeInsets.only(bottom: 150),
            children: [
              _ProfileHeader(
                onBack: onBackToHome ?? () => Navigator.of(context).pop(),
                onSettings: () => context.push(AppRoutes.settings),
                onEditProfile: () => _editProfile(context, ref, user),
                onShareProfile: () {
                  final username =
                      user?.username?.trim().replaceFirst('@', '') ?? '';
                  if (username.isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Set a public username before sharing your profile.',
                        ),
                      ),
                    );
                    return;
                  }
                  showUniversalShare(
                    context,
                    content: ShareContent.creatorProfile(
                      id: username,
                      title: user!.displayName,
                      thumbnailUrl: user.avatarUrl,
                      creatorName: user.displayName,
                      creatorHandle: username,
                      creatorAvatarUrl: user.avatarUrl,
                    ),
                  );
                },
                verifiedId:
                    user != null &&
                        ref.watch(homeUserProvider).value?.isVerified == true
                    ? user.id
                    : null,
                displayName: user?.displayName ?? 'Guest',
                email: user?.email ?? '',
                avatarUrl: user?.avatarUrl ?? '',
                followers: stats == null ? '—' : compactCount(stats.followers),
                following: stats == null ? '—' : compactCount(stats.following),
              ),
              // Creator dashboard — creators only (listeners keep the
              // plain profile: edit profile, playlists, activity).
              if (isCreator)
                _CreatorDashboardCard(
                  onOpen: () => context.push(AppRoutes.dashboard),
                ),
              const _FollowedCreators(),
              const _SavedPlaylists(),
              const _RecentActivity(),
              _LogoutSection(
                onLogout: () async {
                  await ref.read(authUserProvider.notifier).signOut();
                  if (context.mounted) context.go(AppRoutes.login);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader({
    required this.onBack,
    required this.onSettings,
    required this.onEditProfile,
    required this.onShareProfile,
    required this.verifiedId,
    required this.displayName,
    required this.email,
    required this.avatarUrl,
    required this.followers,
    required this.following,
  });

  final VoidCallback onBack;
  final VoidCallback onSettings;
  final VoidCallback onEditProfile;
  final VoidCallback onShareProfile;
  final String? verifiedId;
  final String displayName;
  final String email;
  final String avatarUrl;
  final String followers;
  final String following;

  @override
  Widget build(BuildContext context) {
    // Never display a stock-photo identity for a user who has no avatar.
    final avatar = avatarUrl.trim();
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              GlassIconButton(
                icon: Icons.chevron_left,
                tooltip: 'Back',
                iconSize: 24,
                color: AppColors.textSecondary,
                onTap: onBack,
              ),
              Text(
                'Profile',
                style: TextStyle(
                  fontFamily: AppFonts.display,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
              GlassIconButton(
                icon: Icons.settings_outlined,
                color: AppColors.textSecondary,
                onTap: onSettings,
                tooltip: 'Settings',
              ),
            ],
          ),
          const SizedBox(height: 24),
          Stack(
            children: [
              Container(
                width: 120,
                height: 120,
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: AppColors.evergreen.withValues(alpha: 0.3),
                    width: 2,
                  ),
                ),
                child: Avatar(photoId: avatar, size: 112),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                      child: Text(
                        displayName,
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
                    if (verifiedId != null) ...[
                      const SizedBox(width: 6),
                      CreatorCheck(verifiedId!, size: 20),
                    ],
                  ],
                ),
                if (email.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    email,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      color: AppColors.textTertiary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 24),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _ProfileStat(value: followers, label: 'FOLLOWERS'),
              const SizedBox(width: 48),
              _ProfileStat(value: following, label: 'FOLLOWING'),
            ],
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  onPressed: onEditProfile,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 48),
                    backgroundColor: Colors.white,
                    foregroundColor: Colors.black,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: const Text(
                    'Edit Profile',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              GlassIconButton(
                icon: Icons.ios_share_outlined,
                size: 48,
                radius: 16,
                color: AppColors.textSecondary,
                backgroundColor: AppColors.surface,
                onTap: onShareProfile,
                tooltip: 'Share profile',
              ),
            ],
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

/// Creator dashboard entry — shown on the profile only when the signed-in
/// user has the Creator role (balance, analytics and studio access).
class _CreatorDashboardCard extends StatelessWidget {
  const _CreatorDashboardCard({required this.onOpen});

  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
      child: GestureDetector(
        onTap: onOpen,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            color: AppColors.evergreen.withValues(alpha: 0.08),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.space_dashboard_rounded,
                  size: 22,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Creator Dashboard',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'Balance, analytics & studio',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: Colors.white70,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Opens the full Edit Profile page (supports avatar, name, bio, links).
/// Refreshes the signed-in user so the header reflects the update.
Future<void> _editProfile(
  BuildContext context,
  WidgetRef ref,
  AppUser? user,
) async {
  if (user == null) return;
  await Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => const ProfileEditPage()));
  if (!context.mounted) return;
  try {
    await ref.read(authUserProvider.notifier).refreshCurrentUser();
  } catch (_) {}
}

/// Edit display name / username / bio and save to the backend.
class _EditProfileDialog extends ConsumerStatefulWidget {
  const _EditProfileDialog({required this.displayName, required this.username});

  final String displayName;
  final String username;

  @override
  ConsumerState<_EditProfileDialog> createState() => _EditProfileDialogState();
}

class _EditProfileDialogState extends ConsumerState<_EditProfileDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _usernameController;
  late final TextEditingController _bioController;
  String? _usernameError;
  bool _checking = false;
  bool _available = true;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.displayName);
    _usernameController = TextEditingController(
      text: widget.username.replaceFirst('@', ''),
    );
    _bioController = TextEditingController();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _usernameController.dispose();
    _bioController.dispose();
    super.dispose();
  }

  Future<void> _checkUsername() async {
    final value = _usernameController.text.trim().replaceFirst('@', '');
    if (value.isEmpty || value == widget.username.replaceFirst('@', '')) {
      setState(() {
        _available = true;
        _usernameError = null;
      });
      return;
    }
    setState(() => _checking = true);
    try {
      final available = await ref
          .read(profileRepositoryProvider)
          .isUsernameAvailable(value);
      if (mounted) {
        setState(() {
          _available = available;
          _usernameError = available
              ? null
              : 'That username is taken — try another.';
        });
      }
    } catch (_) {
      if (mounted) setState(() => _available = true);
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  void _submit() {
    final name = _nameController.text.trim();
    final handle = _usernameController.text.trim().replaceFirst('@', '');
    if (name.isEmpty) {
      setState(() => _usernameError = 'Display name is required.');
      return;
    }
    if (handle.isNotEmpty &&
        !RegExp(r'^[a-zA-Z0-9_.]{3,30}$').hasMatch(handle)) {
      setState(
        () => _usernameError = 'Username must be 3–30 letters, numbers, _ or .',
      );
      return;
    }
    if (handle.isNotEmpty && !_available) {
      setState(() => _usernameError = 'That username is taken — try another.');
      return;
    }
    Navigator.of(context).pop(
      ProfileEditResult(
        displayName: name,
        username: handle,
        bio: _bioController.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.surfaceSubtle,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      title: const Text('Edit Profile'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _nameController,
              autofocus: true,
              maxLength: 40,
              decoration: const InputDecoration(
                labelText: 'Display name',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _usernameController,
              maxLength: 30,
              onChanged: (_) => _checkUsername(),
              decoration: InputDecoration(
                labelText: 'Username',
                prefixText: '@',
                border: const OutlineInputBorder(),
                helperText:
                    _usernameError ??
                    (_checking
                        ? 'Checking…'
                        : (_available
                              ? 'Letters, numbers, _ and . only'
                              : 'That username is taken')),
                helperStyle: TextStyle(
                  color: _usernameError != null || !_available
                      ? AppColors.red
                      : null,
                ),
              ),
            ),
            const SizedBox(height: 8),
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
            backgroundColor: AppColors.evergreen,
            foregroundColor: Colors.white,
          ),
          onPressed: _submit,
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _ProfileStat extends StatelessWidget {
  const _ProfileStat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.5,
            color: AppColors.textTertiary,
          ),
        ),
      ],
    );
  }
}

/// Followed creators rail — real accounts from the follow repository,
/// hidden entirely when the user follows nobody.
class _FollowedCreators extends ConsumerWidget {
  const _FollowedCreators();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    if (user == null) return const SizedBox.shrink();
    final followed =
        ref.watch(_followedProfilesProvider(user.id)).value ?? const [];
    if (followed.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
          child: SectionHeader(
            title: 'Followed Creators',
            actionLabel: followed.length > 4 ? 'See all' : null,
          ),
        ),
        SizedBox(
          height: 168,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            itemCount: followed.take(10).length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final c = followed[index];
              final avatar = c.avatarUrl.trim().isEmpty
                  ? '1494790108377-be9c29b29330'
                  : c.avatarUrl.trim();
              return GestureDetector(
                onTap: () => context.push(
                  AppRoutes.publicProfile.replaceFirst(':username', c.username),
                ),
                child: Container(
                  width: 128,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    children: [
                      Stack(
                        children: [
                          Container(
                            width: 64,
                            height: 64,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: c.verified
                                    ? AppColors.evergreen.withValues(alpha: 0.3)
                                    : Colors.white.withValues(alpha: 0.1),
                              ),
                            ),
                            child: ClipOval(
                              child: Image.network(
                                avatarUrl(avatar, width: 100),
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) =>
                                    ColoredBox(color: AppColors.surfaceSubtle),
                              ),
                            ),
                          ),
                          if (c.verified)
                            Positioned(
                              right: 0,
                              bottom: 0,
                              child: CreatorCheck(c.userId, size: 20),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        c.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        c.followers.isEmpty
                            ? 'Following'
                            : '${c.followers} followers',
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
      ],
    );
  }
}

/// Saved (followed) playlists rail — real rows from the playlist repository,
/// hidden when nothing is followed.
class _SavedPlaylists extends ConsumerWidget {
  const _SavedPlaylists();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userId = ref.watch(currentUserProvider.select((user) => user?.id));
    final playlists = userId == null
        ? const <Playlist>[]
        : ref.watch(_followedPlaylistsProvider(userId)).value ??
              const <Playlist>[];
    if (playlists.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 32, 20, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: SectionHeader(title: 'Saved Playlists'),
          ),
          for (final p in playlists.take(5)) ...[
            _PlaylistRow(
              imageUrl: p.artworkUrl == null || p.artworkUrl!.isEmpty
                  ? ''
                  : artworkUrl(p.artworkUrl!),
              title: p.name,
              meta:
                  '${p.episodeCount} ${p.episodeCount == 1 ? 'ITEM' : 'ITEMS'}',
              onTap: () => context.push(
                AppRoutes.playlist.replaceFirst(':id', '${p.id}'),
              ),
            ),
            const SizedBox(height: 16),
          ],
        ],
      ),
    );
  }
}

class _PlaylistRow extends StatelessWidget {
  const _PlaylistRow({
    required this.imageUrl,
    required this.title,
    required this.meta,
    required this.onTap,
  });

  final String imageUrl;
  final String title;
  final String meta;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: GlassPanel(
        radius: 16,
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            ArtworkImage(url: imageUrl, width: 64, height: 64, radius: 12),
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
                  const SizedBox(height: 6),
                  Text(
                    meta,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.2,
                      color: AppColors.textTertiary,
                    ),
                  ),
                ],
              ),
            ),
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.05),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
              ),
              child: const Icon(
                Icons.play_arrow_rounded,
                size: 18,
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Recent Activity timeline — real listening history from the repository,
/// hidden when there is none. Tapping an entry resumes playback in place.
class _RecentActivity extends ConsumerWidget {
  const _RecentActivity();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userId = ref.watch(currentUserProvider.select((user) => user?.id));
    final entries = userId == null
        ? const <LibraryHistoryEntry>[]
        : ref.watch(_profileHistoryProvider(userId)).value ??
              const <LibraryHistoryEntry>[];
    if (entries.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(bottom: 16),
            child: SectionHeader(title: 'Recent Activity'),
          ),
          for (final entry in entries.take(4)) ...[
            _ActivityRow(
              entry: entry,
              onTap: () async {
                await playEpisode(
                  context,
                  ref,
                  podcastForLibraryEntry(entry),
                  entry.episode,
                );
              },
            ),
            const SizedBox(height: 16),
          ],
        ],
      ),
    );
  }
}

class _ActivityRow extends StatelessWidget {
  const _ActivityRow({required this.entry, required this.onTap});

  final LibraryHistoryEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final podcast = entry.podcast;
    final title = entry.episode.title.isEmpty
        ? (podcast?.title ?? 'Unknown episode')
        : entry.episode.title;
    final subtitle = podcast == null
        ? entry.episode.duration
        : '${podcast.title} • ${entry.episode.duration}';
    final time = relativeTime(
      entry.playedAt,
      entry.position > Duration.zero ? 'in progress' : 'played',
    );

    return GestureDetector(
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            children: [
              _ActivityIcon(
                icon: Icons.play_circle_outline,
                color: AppColors.blue,
              ),
              SizedBox(
                height: 32,
                child: VerticalDivider(
                  width: 1,
                  thickness: 1,
                  color: AppColors.border,
                ),
              ),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          text: 'Listened to ',
                          children: [
                            TextSpan(
                              text: title,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      time,
                      style: TextStyle(
                        fontSize: 10,
                        color: AppColors.textTertiary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10, color: AppColors.textTertiary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ActivityIcon extends StatelessWidget {
  const _ActivityIcon({required this.icon, required this.color});

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        color: AppColors.surface,
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.border),
      ),
      child: Icon(icon, size: 16, color: color),
    );
  }
}

class _LogoutSection extends StatelessWidget {
  const _LogoutSection({this.onLogout});

  final VoidCallback? onLogout;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 32, 20, 80),
      child: Column(
        children: [
          GestureDetector(
            onTap: onLogout,
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.red.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.red.withValues(alpha: 0.1)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.logout, size: 20, color: AppColors.red),
                  SizedBox(width: 12),
                  Text(
                    'Logout',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AppColors.red,
                    ),
                  ),
                  Spacer(),
                  Icon(Icons.chevron_right, size: 16, color: AppColors.red),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          Text(
            'Manage Account Privacy & Data',
            style: TextStyle(fontSize: 12, color: AppColors.textDim),
          ),
        ],
      ),
    );
  }
}
