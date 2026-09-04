import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../home/home_data.dart';

// ═══════════════════════════════════════════════════════════════════
// Profile models.
//
// [ProfileView] is the public-facing identity of any user (own profile or a
// public profile); [ProfileStats] is the backend-computed stat set returned
// by the `get_profile_stats` RPC. Both are populated by ProfileRepository
// from real Supabase data — the mock creator constants below are demo-mode
// seeds only, never rendered by the production path.
// ═══════════════════════════════════════════════════════════════════

/// A public (or own) profile — identity + counts.
class ProfileView {
  const ProfileView({
    required this.userId,
    required this.displayName,
    required this.username,
    this.avatarUrl = '',
    this.coverUrl = '',
    this.bio = '',
    this.website = '',
    this.country = '',
    this.joined = '',
    this.role = 'listener',
    this.verified = false,
    this.followers = '0',
    this.following = '0',
  });

  final String userId;
  final String displayName;
  final String username;

  /// Avatar — either a full URL or a bare Unsplash photo id.
  final String avatarUrl;
  final String coverUrl;
  final String bio;
  final String website;
  final String country;

  /// Human-readable join date (e.g. `'Aug 2024'`).
  final String joined;

  /// `'listener'` | `'creator'`.
  final String role;
  final bool verified;

  /// Formatted counts (e.g. `'48.2K'`).
  final String followers;
  final String following;

  bool get isCreator => role == 'creator';

  String get handle => username.startsWith('@') ? username : '@$username';

  ProfileView copyWith({
    String? followers,
    String? following,
    String? bio,
    String? avatarUrl,
    String? coverUrl,
  }) {
    return ProfileView(
      userId: userId,
      displayName: displayName,
      username: username,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      coverUrl: coverUrl ?? this.coverUrl,
      bio: bio ?? this.bio,
      website: website,
      country: country,
      joined: joined,
      role: role,
      verified: verified,
      followers: followers ?? this.followers,
      following: following ?? this.following,
    );
  }
}

/// Backend-computed profile statistics (`get_profile_stats` RPC).
class ProfileStats {
  const ProfileStats({
    this.followers = 0,
    this.following = 0,
    this.podcasts = 0,
    this.episodesPublished = 0,
    this.plays = 0,
    this.hoursListened = 0,
    this.episodesPlayed = 0,
    this.playlists = 0,
    this.likes = 0,
    this.liveSessions = 0,
  });

  final int followers;
  final int following;
  final int podcasts;
  final int episodesPublished;
  final int plays;

  /// Total minutes listened (sum of history durations).
  final int hoursListened;
  final int episodesPlayed;
  final int playlists;
  final int likes;
  final int liveSessions;

  String get followersLabel => _format(followers);
  String get followingLabel => _format(following);
  String get playsLabel => _format(plays);
  String get likesLabel => _format(likes);
  String get hoursLabel => hoursListened >= 60
      ? '${(hoursListened / 60).toStringAsFixed(1)}h'
      : '${hoursListened}m';

  static String _format(int count) {
    if (count >= 1000000) return '${(count / 1000000).toStringAsFixed(1)}M';
    if (count >= 1000) return '${(count / 1000).toStringAsFixed(1)}K';
    return '$count';
  }
}

/// Legacy mock seeds (demo mode only).
//
// Mirrors the React `ProfileScreen` (`src/App.tsx`) which shows Sarah Chen
// (mockCreators[0]) as the signed-in creator. The production profile path
// reads real Supabase data through the repositories; these constants are
// only ever returned by the *mock* repositories used in demo mode / tests.

/// The signed-in creator: Sarah Chen (React `ProfileScreen`).
final Creator mockProfileCreator = mockCreators[0];

/// React ProfileScreen bio.
const String mockProfileBio =
    'AI researcher & podcast host. Exploring the future of technology and '
    'human creativity.';

/// React ProfileScreen stats (Followers come from `creator.followers`).
const String mockProfileFollowing = '1,240';
const String mockProfilePlays = '2.4M';
const int mockProfileEpisodes = 84;

/// Fictional about-section details (React has none — screen only shows bio).
const String mockProfileJoined = '2021';
const String mockProfileWebsite = 'sarahchen.fm';
const String mockProfileLocation = 'San Francisco, CA';
const String mockProfileEmail = 'hello@sarahchen.fm';

/// One row in the Activity tab (mock feed — mirrors the notifications style).
class ProfileActivity {
  const ProfileActivity({
    required this.icon,
    required this.iconColor,
    required this.text,
    required this.time,
  });

  final IconData icon;
  final Color iconColor;
  final String text;
  final String time;
}

/// Mock activity feed shown in the Activity tab.
const List<ProfileActivity> mockProfileActivity = [
  ProfileActivity(
    icon: Icons.favorite_rounded,
    iconColor: AppColors.coral,
    text: 'Kenji Tanaka liked "GPT-5 and What Comes Next"',
    time: '2h',
  ),
  ProfileActivity(
    icon: Icons.person_add_rounded,
    iconColor: AppColors.eco,
    text: 'Priya Nair started following you',
    time: '5h',
  ),
  ProfileActivity(
    icon: Icons.comment_rounded,
    iconColor: AppColors.indigo,
    text: 'James Wilson commented: "Love this episode!"',
    time: '1d',
  ),
  ProfileActivity(
    icon: Icons.card_giftcard_rounded,
    iconColor: AppColors.amber,
    text: 'You received a tip on "The Future of AI"',
    time: '2d',
  ),
  ProfileActivity(
    icon: Icons.trending_up_rounded,
    iconColor: AppColors.eco,
    text: '"The Future of AI" crossed 100K plays',
    time: '3d',
  ),
  ProfileActivity(
    icon: Icons.verified_rounded,
    iconColor: AppColors.indigo,
    text: 'Your creator profile was verified',
    time: '1w',
  ),
];
