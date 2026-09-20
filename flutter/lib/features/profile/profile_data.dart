import 'package:flutter/material.dart';

// ═══════════════════════════════════════════════════════════════════
// Profile models.
//
// [ProfileView] is the public-facing identity of any user (own profile or a
// public profile); [ProfileStats] is the backend-computed stat set returned
// by the `get_profile_stats` RPC. Both are populated by ProfileRepository
// from real Supabase data.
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

/// One row in the Activity tab.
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
