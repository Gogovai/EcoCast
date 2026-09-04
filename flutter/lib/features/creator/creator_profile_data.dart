/// Mock data models for Creator Profile Management.
///
/// Everything a creator can edit about their profile: identity fields,
/// avatar/cover, bio, website, contact email, categories, languages,
/// country, social links, donation links, podcast links, plus followers
/// and visibility settings. Consumed by `CreatorProfileRepository` only —
/// no UI is wired yet. Values are illustrative; no backend is connected.
library;

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

// ═══════════════════════════════════════════════════════════════════
// Platforms (pick-list sources for the link editors)
// ═══════════════════════════════════════════════════════════════════

/// A social network a creator can link (Instagram, X, TikTok, …).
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

/// A donation / tipping service (PayPal, Ko-fi, Patreon, …).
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

// ═══════════════════════════════════════════════════════════════════
// Mock pick-list data
// ═══════════════════════════════════════════════════════════════════

const List<SocialPlatform> mockSocialPlatforms = [
  SocialPlatform(
    name: 'Instagram',
    handleHint: 'instagram',
    icon: Icons.photo_camera_rounded,
    color: AppColors.rose,
  ),
  SocialPlatform(
    name: 'X (Twitter)',
    handleHint: 'x.com/',
    icon: Icons.alternate_email_rounded,
    color: AppColors.sky,
  ),
  SocialPlatform(
    name: 'TikTok',
    handleHint: 'tiktok.com/@',
    icon: Icons.music_note_rounded,
    color: AppColors.coral,
  ),
  SocialPlatform(
    name: 'YouTube',
    handleHint: 'youtube.com/@',
    icon: Icons.play_circle_rounded,
    color: AppColors.coralHot,
  ),
  SocialPlatform(
    name: 'LinkedIn',
    handleHint: 'linkedin.com/in/',
    icon: Icons.work_rounded,
    color: AppColors.indigo,
  ),
  SocialPlatform(
    name: 'Facebook',
    handleHint: 'facebook.com/',
    icon: Icons.facebook_rounded,
    color: AppColors.indigo,
  ),
  SocialPlatform(
    name: 'Twitch',
    handleHint: 'twitch.tv/',
    icon: Icons.live_tv_rounded,
    color: AppColors.violet,
  ),
  SocialPlatform(
    name: 'Threads',
    handleHint: 'threads.net/@',
    icon: Icons.forum_rounded,
    color: AppColors.eco,
  ),
];

const List<DonationPlatform> mockDonationPlatforms = [
  DonationPlatform(
    name: 'PayPal',
    urlHint: 'paypal.me/',
    icon: Icons.account_balance_wallet_rounded,
    color: AppColors.sky,
  ),
  DonationPlatform(
    name: 'Ko-fi',
    urlHint: 'ko-fi.com/',
    icon: Icons.coffee_rounded,
    color: AppColors.amber,
  ),
  DonationPlatform(
    name: 'Patreon',
    urlHint: 'patreon.com/',
    icon: Icons.favorite_rounded,
    color: AppColors.coral,
  ),
  DonationPlatform(
    name: 'Buy Me a Coffee',
    urlHint: 'buymeacoffee.com/',
    icon: Icons.local_cafe_rounded,
    color: AppColors.orange,
  ),
  DonationPlatform(
    name: 'Cash App',
    urlHint: 'cash.app/',
    icon: Icons.attach_money_rounded,
    color: AppColors.eco,
  ),
];

const List<PodcastPlatform> mockPodcastPlatforms = [
  PodcastPlatform(
    name: 'Spotify',
    icon: Icons.graphic_eq_rounded,
    color: AppColors.eco,
  ),
  PodcastPlatform(
    name: 'Apple Podcasts',
    icon: Icons.podcasts_rounded,
    color: AppColors.violet,
  ),
  PodcastPlatform(
    name: 'Google Podcasts',
    icon: Icons.headphones_rounded,
    color: AppColors.sky,
  ),
  PodcastPlatform(
    name: 'YouTube Music',
    icon: Icons.queue_music_rounded,
    color: AppColors.coralHot,
  ),
  PodcastPlatform(
    name: 'Amazon Music',
    icon: Icons.music_video_rounded,
    color: AppColors.orange,
  ),
  PodcastPlatform(
    name: 'Overcast',
    icon: Icons.radio_rounded,
    color: AppColors.indigo,
  ),
];

/// Selectable profile categories (full app category set).
const List<String> mockProfileCategories = [
  'Podcast',
  'Church',
  'Education',
  'Technology',
  'Business',
  'Comedy',
  'Sports',
  'Health',
  'Music',
  'News',
  'Motivation',
  'Photography',
  'Lifestyle',
  'Food',
  'Gaming',
  'Science',
  'Finance',
];

/// Selectable creator languages.
const List<String> mockProfileLanguages = [
  'English',
  'Spanish',
  'French',
  'German',
  'Portuguese',
  'Italian',
  'Russian',
  'Hindi',
  'Mandarin',
  'Japanese',
  'Korean',
  'Arabic',
  'Dutch',
  'Swahili',
  'Yoruba',
  'Zulu',
  'Filipino',
  'Vietnamese',
  'Thai',
  'Indonesian',
];

/// Selectable countries.
const List<String> mockProfileCountries = [
  'United States',
  'United Kingdom',
  'Canada',
  'Nigeria',
  'Ghana',
  'Kenya',
  'South Africa',
  'India',
  'Germany',
  'France',
  'Spain',
  'Brazil',
  'Mexico',
  'Japan',
  'South Korea',
  'Australia',
  'Philippines',
  'Indonesia',
];

// ═══════════════════════════════════════════════════════════════════
// Mock profile (Sarah Chen — mirrors profile_data's mock creator)
// ═══════════════════════════════════════════════════════════════════

final CreatorProfileSettings mockCreatorProfileSettings =
    CreatorProfileSettings(
  displayName: 'Sarah Chen',
  username: 'sarahchen',
  bio: 'AI researcher & podcast host. Exploring the future of technology '
      'and human creativity.',
  website: 'sarahchen.fm',
  contactEmail: 'hello@sarahchen.fm',
  country: 'United States',
  joined: '2021',
  categories: ['Technology', 'Science'],
  languages: ['English', 'Mandarin'],
  socialLinks: [
    SocialLink(
      platform: mockSocialPlatforms[1],
      handle: '@sarahchen',
      url: 'https://x.com/sarahchen',
    ),
    SocialLink(
      platform: mockSocialPlatforms[0],
      handle: '@sarahchen.fm',
      url: 'https://instagram.com/sarahchen.fm',
    ),
    SocialLink(
      platform: mockSocialPlatforms[3],
      handle: '@sarahchen',
      url: 'https://youtube.com/@sarahchen',
    ),
  ],
  donationLinks: [
    DonationLink(
      platform: mockDonationPlatforms[1],
      url: 'https://ko-fi.com/sarahchen',
    ),
  ],
  podcastLinks: [
    PodcastLink(
      platform: mockPodcastPlatforms[0],
      url: 'https://open.spotify.com/show/sarahchen',
    ),
    PodcastLink(
      platform: mockPodcastPlatforms[1],
      url: 'https://podcasts.apple.com/show/sarahchen',
    ),
  ],
  followers: FollowersSettings(
    allowFollowers: true,
    showFollowerCount: true,
    requireApproval: false,
    notifyOnFollow: true,
    showFollowButton: true,
  ),
  visibility: VisibilitySettings(
    showEmail: false,
    showLocation: true,
    showActivity: true,
    showOnlineStatus: true,
    showStats: true,
  ),
);
