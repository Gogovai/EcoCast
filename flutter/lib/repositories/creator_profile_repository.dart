import 'avatar_upload.dart';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/theme/app_colors.dart';
import '../core/utils/db_parse.dart';

import '../core/config/supabase_config.dart';
import '../features/creator/creator_profile_data.dart';

/// Abstract interface for Creator Profile Management data.
///
/// Covers every editable profile surface: identity fields, avatar/cover,
/// bio, website, contact email, categories, languages, country, social /
/// donation / podcast links, plus followers and visibility settings.
/// Interface only â€” no backend. `MockCreatorProfileRepository` simulates
/// the network with small delays and in-memory state, ready to be swapped
/// for a Supabase-backed implementation.
abstract class CreatorProfileRepository {
  // â”€â”€ Read â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€

  /// Load the full editable profile.
  Future<CreatorProfileSettings> getSettings();

  /// Whether a username is still available (excludes the current user).
  Future<bool> isUsernameAvailable(String username);

  // â”€â”€ Pick-list sources â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€

  Future<List<String>> getCategories();
  Future<List<String>> getLanguages();
  Future<List<String>> getCountries();
  Future<List<SocialPlatform>> getSocialPlatforms();
  Future<List<DonationPlatform>> getDonationPlatforms();
  Future<List<PodcastPlatform>> getPodcastPlatforms();

  // â”€â”€ Mutations (each returns the refreshed settings) â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€

  /// Identity fields â€” display name, username, bio.
  Future<CreatorProfileSettings> updateIdentity({
    required String displayName,
    required String username,
    required String bio,
  });

  /// Upload a local image file as the profile picture and return its public
  /// URL (persists to the `avatars` Storage bucket when Supabase is wired).
  Future<String> uploadAvatarImage(Uint8List bytes, String extension);

  /// Upload a local image file as the cover/banner and return its public URL
  /// (persists to the `banners` Storage bucket when Supabase is wired).
  Future<String> uploadCoverImage(Uint8List bytes, String extension);

  /// Replace the avatar image (remote URL).
  Future<CreatorProfileSettings> changeAvatar(String? url);

  /// Replace the cover image (remote URL).
  Future<CreatorProfileSettings> changeCover(String? url);

  Future<CreatorProfileSettings> updateWebsite(String? website);

  Future<CreatorProfileSettings> updateContactEmail(String email);

  Future<CreatorProfileSettings> updateCountry(String country);

  Future<CreatorProfileSettings> updateCategories(List<String> categories);

  Future<CreatorProfileSettings> updateLanguages(List<String> languages);

  Future<CreatorProfileSettings> updateSocialLinks(List<SocialLink> links);

  Future<CreatorProfileSettings> updateDonationLinks(List<DonationLink> links);

  Future<CreatorProfileSettings> updatePodcastLinks(List<PodcastLink> links);

  Future<CreatorProfileSettings> updateFollowersSettings(
    FollowersSettings settings,
  );

  Future<CreatorProfileSettings> updateVisibilitySettings(
    VisibilitySettings settings,
  );
}

// â”€â”€ Supabase implementation â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€

/// Supabase-backed implementation.
///
/// Identity fields (display name, username, bio, avatar/cover, website,
/// contact email, country) live in `profiles`; creator-only fields
/// (categories, languages, links, followers & visibility settings) live in
/// `creator_profiles`. Pick-list sources stay on the mock constants.
class SupabaseCreatorProfileRepository implements CreatorProfileRepository {
  SupabaseCreatorProfileRepository({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  String get _userId {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw StateError('CreatorProfileRepository requires a signed-in user.');
    }
    return user.id;
  }

  /// Uploads image bytes to a public bucket under `<uid>/...` and returns its public URL.
  /// Byte-based uploads are used for every platform so browser builds never
  /// depend on `dart:io` or a local filesystem path.
  Future<String> _uploadImage(
    Uint8List bytes,
    String extension,
    String bucket,
  ) async {
    final uid = _userId;
    final ext = extension.trim().toLowerCase().replaceFirst('.', '');
    final safeExt = <String>{'jpg', 'jpeg', 'png', 'webp'}.contains(ext)
        ? ext
        : 'jpg';
    final path = '$uid/${DateTime.now().millisecondsSinceEpoch}.$safeExt';
    await _client.storage
        .from(bucket)
        .uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(
            contentType: safeExt == 'png'
                ? 'image/png'
                : safeExt == 'webp'
                ? 'image/webp'
                : 'image/jpeg',
            upsert: false,
          ),
        );
    return _client.storage.from(bucket).getPublicUrl(path);
  }

  // -- Platform lookup tables (inline) --

  static const _socialPlatforms = [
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

  static const _donationPlatforms = [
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

  static const _podcastPlatforms = [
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

  static const _categories = [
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

  static const _languages = [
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

  static const _countries = [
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
  // â”€â”€ Serialization helpers â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€

  static Map<String, dynamic> _socialLinkToJson(SocialLink link) => {
    'platform': link.platform.name,
    'handle': link.handle,
    'url': link.url,
  };

  static SocialLink _socialLinkFromJson(Map<String, dynamic> json) {
    final name = json['platform'] as String? ?? '';
    final platform = _socialPlatforms.firstWhere(
      (p) => p.name == name,
      orElse: () => _socialPlatforms.first,
    );
    return SocialLink(
      platform: platform,
      handle: json['handle'] as String? ?? '',
      url: json['url'] as String? ?? '',
    );
  }

  static Map<String, dynamic> _donationLinkToJson(DonationLink link) => {
    'platform': link.platform.name,
    'url': link.url,
    'label': link.label,
  };

  static DonationLink _donationLinkFromJson(Map<String, dynamic> json) {
    final name = json['platform'] as String? ?? '';
    final platform = _donationPlatforms.firstWhere(
      (p) => p.name == name,
      orElse: () => _donationPlatforms.first,
    );
    return DonationLink(
      platform: platform,
      url: json['url'] as String? ?? '',
      label: json['label'] as String?,
    );
  }

  static Map<String, dynamic> _podcastLinkToJson(PodcastLink link) => {
    'platform': link.platform.name,
    'url': link.url,
  };

  static PodcastLink _podcastLinkFromJson(Map<String, dynamic> json) {
    final name = json['platform'] as String? ?? '';
    final platform = _podcastPlatforms.firstWhere(
      (p) => p.name == name,
      orElse: () => _podcastPlatforms.first,
    );
    return PodcastLink(platform: platform, url: json['url'] as String? ?? '');
  }

  static Map<String, dynamic> _followersToJson(FollowersSettings s) => {
    'allowFollowers': s.allowFollowers,
    'showFollowerCount': s.showFollowerCount,
    'requireApproval': s.requireApproval,
    'notifyOnFollow': s.notifyOnFollow,
    'showFollowButton': s.showFollowButton,
  };

  static FollowersSettings _followersFromJson(Map<String, dynamic>? json) =>
      FollowersSettings(
        allowFollowers: json?['allowFollowers'] as bool? ?? true,
        showFollowerCount: json?['showFollowerCount'] as bool? ?? true,
        requireApproval: json?['requireApproval'] as bool? ?? false,
        notifyOnFollow: json?['notifyOnFollow'] as bool? ?? true,
        showFollowButton: json?['showFollowButton'] as bool? ?? true,
      );

  static Map<String, dynamic> _visibilityToJson(VisibilitySettings s) => {
    'showEmail': s.showEmail,
    'showLocation': s.showLocation,
    'showActivity': s.showActivity,
    'showOnlineStatus': s.showOnlineStatus,
    'showStats': s.showStats,
  };

  static VisibilitySettings _visibilityFromJson(Map<String, dynamic>? json) =>
      VisibilitySettings(
        showEmail: json?['showEmail'] as bool? ?? false,
        showLocation: json?['showLocation'] as bool? ?? true,
        showActivity: json?['showActivity'] as bool? ?? true,
        showOnlineStatus: json?['showOnlineStatus'] as bool? ?? true,
        showStats: json?['showStats'] as bool? ?? true,
      );

  List<Map<String, dynamic>> _toJsonList<T>(
    List<T> links,
    Map<String, dynamic> Function(T) toJson,
  ) => links.map(toJson).toList();

  // â”€â”€ Read â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€

  @override
  Future<CreatorProfileSettings> getSettings() async {
    final userId = _userId;
    final profile = await _client
        .from('profiles')
        .select(
          'display_name,username,bio,avatar_url,cover_url,website,country,created_at',
        )
        .eq('id', userId)
        .maybeSingle();
    // Contact email must never be loaded through public profile SELECT.
    final sensitive = await _client.rpc('get_my_profile_sensitive');
    final privateProfile = sensitive is Map
        ? Map<String, dynamic>.from(sensitive)
        : <String, dynamic>{};
    final creatorPrivateResult = await _client.rpc(
      'get_my_creator_private_settings',
    );
    final creatorPrivate = creatorPrivateResult is Map
        ? Map<String, dynamic>.from(creatorPrivateResult)
        : <String, dynamic>{};
    final creator = await _client
        .from('creator_profiles')
        .select('categories,languages,social_links,donation_links,podcast_links')
        .eq('user_id', userId)
        .maybeSingle();

    final categories = (creator?['categories'] as List?)?.cast<String>() ?? [];
    final languages = (creator?['languages'] as List?)?.cast<String>() ?? [];
    final socialLinks = ((creator?['social_links'] as List?) ?? [])
        .map((e) => _socialLinkFromJson((e as Map).cast<String, dynamic>()))
        .toList();
    final donationLinks = ((creator?['donation_links'] as List?) ?? [])
        .map((e) => _donationLinkFromJson((e as Map).cast<String, dynamic>()))
        .toList();
    final podcastLinks = ((creator?['podcast_links'] as List?) ?? [])
        .map((e) => _podcastLinkFromJson((e as Map).cast<String, dynamic>()))
        .toList();

    return CreatorProfileSettings(
      displayName: profile?['display_name'] as String? ?? '',
      username: profile?['username'] as String? ?? '',
      bio: profile?['bio'] as String? ?? '',
      avatarUrl: profile?['avatar_url'] as String?,
      coverUrl: profile?['cover_url'] as String?,
      website: profile?['website'] as String?,
      contactEmail: privateProfile['contact_email'] as String?,
      country: profile?['country'] as String? ?? '',
      joined: '${dbDateTime(profile?['created_at'])?.year ?? ''}',
      categories: categories,
      languages: languages,
      socialLinks: socialLinks,
      donationLinks: donationLinks,
      podcastLinks: podcastLinks,
      followers: _followersFromJson(
        (creatorPrivate['followers_settings'] as Map?)?.cast<String, dynamic>(),
      ),
      visibility: _visibilityFromJson(
        (creatorPrivate['visibility_settings'] as Map?)?.cast<String, dynamic>(),
      ),
    );
  }

  @override
  Future<bool> isUsernameAvailable(String username) async {
    final row = await _client
        .from('profiles')
        .select('id')
        .eq('username', username)
        .neq('id', _userId)
        .maybeSingle();
    return row == null;
  }

  // â”€â”€ Pick-list sources (inline constants) â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€

  @override
  Future<List<String>> getCategories() async => _categories;

  @override
  Future<List<String>> getLanguages() async => _languages;

  @override
  Future<List<String>> getCountries() async => _countries;

  @override
  Future<List<SocialPlatform>> getSocialPlatforms() async => _socialPlatforms;

  @override
  Future<List<DonationPlatform>> getDonationPlatforms() async =>
      _donationPlatforms;

  @override
  Future<List<PodcastPlatform>> getPodcastPlatforms() async =>
      _podcastPlatforms;

  // â”€â”€ Mutations â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€

  Future<CreatorProfileSettings> _applyProfile(
    Map<String, dynamic> patch,
  ) async {
    // Google/OAuth accounts created before profile provisioning was repaired
    // can still arrive without a public profile row. The UPDATE below would
    // silently affect zero rows in that case, making the UI appear to save
    // while the old avatar reappears on the next screen.
    try {
      await _client.rpc('ensure_user_profile');
    } catch (error) {
      // Existing rows can still be edited if this idempotent repair RPC is
      // unavailable in a local/test environment.
      debugPrint('Profile provisioning check skipped: $error');
    }
    // UPDATE can silently affect zero rows under RLS unless checked.
    // Never show "Profile updated" when the canonical profile was unchanged.
    final saved = await _client
        .from('profiles')
        .update(patch)
        .eq('id', _userId)
        .select('id')
        .maybeSingle();
    if (saved == null) {
      throw StateError('Profile update was not confirmed. Check account permissions.');
    }
    return getSettings();
  }

  Future<CreatorProfileSettings> _applyCreator(
    Map<String, dynamic> patch,
  ) async {
    await _client.from('creator_profiles').upsert({
      'user_id': _userId,
      ...patch,
    });
    return getSettings();
  }

  @override
  Future<CreatorProfileSettings> updateIdentity({
    required String displayName,
    required String username,
    required String bio,
  }) async {
    await _client
        .from('users')
        .update({'full_name': displayName, 'username': username})
        .eq('id', _userId);
    return _applyProfile({
      'display_name': displayName,
      'username': username,
      'bio': bio,
    });
  }

  @override
  Future<String> uploadAvatarImage(Uint8List bytes, String extension) =>
      uploadProfileAvatar(_client, bytes);

  @override
  Future<String> uploadCoverImage(Uint8List bytes, String extension) =>
      _uploadImage(bytes, extension, 'banners');

  @override
  Future<CreatorProfileSettings> changeAvatar(String? url) async {
    // Persist to the canonical profile table first. A legacy users-table
    // mismatch must not prevent the app's actual profile picture changing.
    final settings = await _applyProfile({'avatar_url': url});

    // Keep legacy rows synchronized when supported, without failing a save
    // that has already succeeded in the canonical profile table.
    try {
      await _client.from('users').update({'avatar_url': url}).eq('id', _userId);
    } catch (error) {
      debugPrint('Profile avatar saved; legacy users sync skipped: $error');
    }

    // Some avatar surfaces fall back to OAuth metadata. Update that fallback
    // too so refreshing a Google session cannot resurrect the old picture.
    try {
      await _client.auth.updateUser(
        UserAttributes(data: {'avatar_url': url, 'picture': url}),
      );
    } catch (error) {
      debugPrint('Profile avatar saved; auth metadata sync skipped: $error');
    }
    return settings;
  }

  @override
  Future<CreatorProfileSettings> changeCover(String? url) =>
      _applyProfile({'cover_url': url});

  @override
  Future<CreatorProfileSettings> updateWebsite(String? website) =>
      _applyProfile({'website': website});

  @override
  Future<CreatorProfileSettings> updateContactEmail(String email) =>
      _applyProfile({'contact_email': email});

  @override
  Future<CreatorProfileSettings> updateCountry(String country) =>
      _applyProfile({'country': country});

  @override
  Future<CreatorProfileSettings> updateCategories(List<String> categories) =>
      _applyCreator({'categories': categories});

  @override
  Future<CreatorProfileSettings> updateLanguages(List<String> languages) =>
      _applyCreator({'languages': languages});

  @override
  Future<CreatorProfileSettings> updateSocialLinks(List<SocialLink> links) =>
      _applyCreator({'social_links': _toJsonList(links, _socialLinkToJson)});

  @override
  Future<CreatorProfileSettings> updateDonationLinks(
    List<DonationLink> links,
  ) => _applyCreator({
    'donation_links': _toJsonList(links, _donationLinkToJson),
  });

  @override
  Future<CreatorProfileSettings> updatePodcastLinks(List<PodcastLink> links) =>
      _applyCreator({'podcast_links': _toJsonList(links, _podcastLinkToJson)});

  @override
  Future<CreatorProfileSettings> updateFollowersSettings(
    FollowersSettings settings,
  ) => _applyCreator({'followers_settings': _followersToJson(settings)});

  @override
  Future<CreatorProfileSettings> updateVisibilitySettings(
    VisibilitySettings settings,
  ) => _applyCreator({'visibility_settings': _visibilityToJson(settings)});
}

// â”€â”€ Riverpod provider â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€

final creatorProfileRepositoryProvider = Provider<CreatorProfileRepository>((
  ref,
) {
  final client = SupabaseConfig.tryResolveClient();
  if (client != null) {
    return SupabaseCreatorProfileRepository(client: client);
  }
  if (!SupabaseConfig.isConfigured) {
    throw StateError(
      'Supabase is not configured. Build with production credentials.',
    );
  }
  throw StateError(
    'Supabase is configured but the client could not be resolved. '
    'Ensure Supabase.init() completed successfully.',
  );
});
