/// Data models for Creator Profile Management.
///
/// Everything a creator can edit about their profile: identity fields,
/// avatar/cover, bio, website, contact email, categories, languages,
/// country, social links, donation links, podcast links, plus followers
/// and visibility settings. Consumed by `CreatorProfileRepository`.
library;

import 'package:flutter/material.dart';

// ═══════════════════════════════════════════════════════════════════
// Platforms (pick-list sources for the link editors)
// ═══════════════════════════════════════════════════════════════════

/// A social network a creator can link (Instagram, X, TikTok, ...).
class SocialPlatform {
  const SocialPlatform({
    required this.name,
    required this.handleHint,
    required this.icon,
    required this.color,
  });

  final String name;
  final String handleHint;
  final IconData icon;
  final Color color;
}

/// A donation / tipping service (PayPal, Ko-fi, Patreon, ...).
class DonationPlatform {
  const DonationPlatform({
    required this.name,
    required this.urlHint,
    required this.icon,
    required this.color,
  });

  final String name;
  final String urlHint;
  final IconData icon;
  final Color color;
}

/// A podcast directory where the creator's show is listed.
class PodcastPlatform {
  const PodcastPlatform({
    required this.name,
    required this.icon,
    required this.color,
  });

  final String name;
  final IconData icon;
  final Color color;
}

// ═══════════════════════════════════════════════════════════════════
// Editable profile model
// ═══════════════════════════════════════════════════════════════════

/// One linked social account.
class SocialLink {
  const SocialLink({
    required this.platform,
    required this.handle,
    required this.url,
  });

  final SocialPlatform platform;
  final String handle;
  final String url;
}

/// One donation / support link.
class DonationLink {
  const DonationLink({
    required this.platform,
    required this.url,
    this.label,
  });

  final DonationPlatform platform;
  final String url;

  /// Optional custom display label (falls back to the platform name).
  final String? label;
}

/// One podcast-directory link.
class PodcastLink {
  const PodcastLink({required this.platform, required this.url});

  final PodcastPlatform platform;
  final String url;
}

/// Followers interaction settings.
class FollowersSettings {
  const FollowersSettings({
    this.allowFollowers = true,
    this.showFollowerCount = true,
    this.requireApproval = false,
    this.notifyOnFollow = true,
    this.showFollowButton = true,
  });

  /// Whether other users can follow the creator.
  final bool allowFollowers;
  final bool showFollowerCount;

  /// New followers must be manually approved.
  final bool requireApproval;
  final bool notifyOnFollow;
  final bool showFollowButton;

  FollowersSettings copyWith({
    bool? allowFollowers,
    bool? showFollowerCount,
    bool? requireApproval,
    bool? notifyOnFollow,
    bool? showFollowButton,
  }) {
    return FollowersSettings(
      allowFollowers: allowFollowers ?? this.allowFollowers,
      showFollowerCount: showFollowerCount ?? this.showFollowerCount,
      requireApproval: requireApproval ?? this.requireApproval,
      notifyOnFollow: notifyOnFollow ?? this.notifyOnFollow,
      showFollowButton: showFollowButton ?? this.showFollowButton,
    );
  }
}

/// What visitors can see on the creator's profile.
class VisibilitySettings {
  const VisibilitySettings({
    this.showEmail = false,
    this.showLocation = true,
    this.showActivity = true,
    this.showOnlineStatus = true,
    this.showStats = true,
  });

  /// Whether the contact email is shown publicly.
  final bool showEmail;
  final bool showLocation;
  final bool showActivity;
  final bool showOnlineStatus;
  final bool showStats;

  VisibilitySettings copyWith({
    bool? showEmail,
    bool? showLocation,
    bool? showActivity,
    bool? showOnlineStatus,
    bool? showStats,
  }) {
    return VisibilitySettings(
      showEmail: showEmail ?? this.showEmail,
      showLocation: showLocation ?? this.showLocation,
      showActivity: showActivity ?? this.showActivity,
      showOnlineStatus: showOnlineStatus ?? this.showOnlineStatus,
      showStats: showStats ?? this.showStats,
    );
  }
}

/// Sentinel for "field not provided" in [CreatorProfileSettings.copyWith], so
/// nullable fields can be explicitly cleared (null) instead of left unchanged.
const Object _profileFieldUnset = Object();

/// The full set of editable creator profile fields.
class CreatorProfileSettings {
  const CreatorProfileSettings({
    required this.displayName,
    required this.username,
    required this.bio,
    this.avatarUrl,
    this.coverUrl,
    this.website,
    this.contactEmail,
    required this.country,
    this.joined = '',
    this.categories = const [],
    this.languages = const [],
    this.socialLinks = const [],
    this.donationLinks = const [],
    this.podcastLinks = const [],
    this.followers = const FollowersSettings(),
    this.visibility = const VisibilitySettings(),
  });

  final String displayName;
  final String username;
  final String bio;
  final String? avatarUrl;
  final String? coverUrl;
  final String? website;
  final String? contactEmail;
  final String country;

  /// Year the account was created (e.g. `'2021'`), shown on the About tab.
  final String joined;
  final List<String> categories;
  final List<String> languages;
  final List<SocialLink> socialLinks;
  final List<DonationLink> donationLinks;
  final List<PodcastLink> podcastLinks;
  final FollowersSettings followers;
  final VisibilitySettings visibility;

  CreatorProfileSettings copyWith({
    String? displayName,
    String? username,
    String? bio,
    Object? avatarUrl = _profileFieldUnset,
    Object? coverUrl = _profileFieldUnset,
    Object? website = _profileFieldUnset,
    Object? contactEmail = _profileFieldUnset,
    String? country,
    String? joined,
    List<String>? categories,
    List<String>? languages,
    List<SocialLink>? socialLinks,
    List<DonationLink>? donationLinks,
    List<PodcastLink>? podcastLinks,
    FollowersSettings? followers,
    VisibilitySettings? visibility,
  }) {
    return CreatorProfileSettings(
      displayName: displayName ?? this.displayName,
      username: username ?? this.username,
      bio: bio ?? this.bio,
      avatarUrl: identical(avatarUrl, _profileFieldUnset)
          ? this.avatarUrl
          : avatarUrl as String?,
      coverUrl: identical(coverUrl, _profileFieldUnset)
          ? this.coverUrl
          : coverUrl as String?,
      website: identical(website, _profileFieldUnset)
          ? this.website
          : website as String?,
      contactEmail: identical(contactEmail, _profileFieldUnset)
          ? this.contactEmail
          : contactEmail as String?,
      country: country ?? this.country,
      joined: joined ?? this.joined,
      categories: categories ?? this.categories,
      languages: languages ?? this.languages,
      socialLinks: socialLinks ?? this.socialLinks,
      donationLinks: donationLinks ?? this.donationLinks,
      podcastLinks: podcastLinks ?? this.podcastLinks,
      followers: followers ?? this.followers,
      visibility: visibility ?? this.visibility,
    );
  }
}
