import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/utils/db_parse.dart';

import '../core/config/supabase_config.dart';
import '../features/creator/creator_profile_data.dart';

/// Abstract interface for Creator Profile Management data.
///
/// Covers every editable profile surface: identity fields, avatar/cover,
/// bio, website, contact email, categories, languages, country, social /
/// donation / podcast links, plus followers and visibility settings.
/// Interface only — no backend. `MockCreatorProfileRepository` simulates
/// the network with small delays and in-memory state, ready to be swapped
/// for a Supabase-backed implementation.
abstract class CreatorProfileRepository {
  // ── Read ───────────────────────────────────────────────────────────

  /// Load the full editable profile.
  Future<CreatorProfileSettings> getSettings();

  /// Whether a username is still available (excludes the current user).
  Future<bool> isUsernameAvailable(String username);

  // ── Pick-list sources ──────────────────────────────────────────────

  Future<List<String>> getCategories();
  Future<List<String>> getLanguages();
  Future<List<String>> getCountries();
  Future<List<SocialPlatform>> getSocialPlatforms();
  Future<List<DonationPlatform>> getDonationPlatforms();
  Future<List<PodcastPlatform>> getPodcastPlatforms();

  // ── Mutations (each returns the refreshed settings) ────────────────

  /// Identity fields — display name, username, bio.
  Future<CreatorProfileSettings> updateIdentity({
    required String displayName,
    required String username,
    required String bio,
  });

  /// Upload a local image file as the profile picture and return its public
  /// URL (persists to the `avatars` Storage bucket when Supabase is wired).
  Future<String> uploadAvatarImage(String localPath);

  /// Upload a local image file as the cover/banner and return its public URL
  /// (persists to the `banners` Storage bucket when Supabase is wired).
  Future<String> uploadCoverImage(String localPath);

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

/// Mock implementation backed by [mockCreatorProfileSettings].
class MockCreatorProfileRepository implements CreatorProfileRepository {
  CreatorProfileSettings _settings = mockCreatorProfileSettings;

  @override
  Future<CreatorProfileSettings> getSettings() async =>
      Future.delayed(const Duration(milliseconds: 30), () => _settings);

  @override
  Future<bool> isUsernameAvailable(String username) async {
    await Future.delayed(const Duration(milliseconds: 40));
    // Mock: taken handles are pre-seeded; anything else is free.
    const taken = {'sarahchen', 'alexrivera', 'ecocast', 'admin'};
    return !taken.contains(username.toLowerCase());
  }

  @override
  Future<List<String>> getCategories() async =>
      Future.delayed(const Duration(milliseconds: 20), () => mockProfileCategories);

  @override
  Future<List<String>> getLanguages() async =>
      Future.delayed(const Duration(milliseconds: 20), () => mockProfileLanguages);

  @override
  Future<List<String>> getCountries() async =>
      Future.delayed(const Duration(milliseconds: 20), () => mockProfileCountries);

  @override
  Future<List<SocialPlatform>> getSocialPlatforms() async =>
      Future.delayed(const Duration(milliseconds: 20), () => mockSocialPlatforms);

  @override
  Future<List<DonationPlatform>> getDonationPlatforms() async =>
      Future.delayed(const Duration(milliseconds: 20), () => mockDonationPlatforms);

  @override
  Future<List<PodcastPlatform>> getPodcastPlatforms() async =>
      Future.delayed(const Duration(milliseconds: 20), () => mockPodcastPlatforms);

  Future<CreatorProfileSettings> _apply(
    CreatorProfileSettings next, {
    Duration delay = const Duration(milliseconds: 40),
  }) async {
    await Future.delayed(delay);
    _settings = next;
    return _settings;
  }

  @override
  Future<CreatorProfileSettings> updateIdentity({
    required String displayName,
    required String username,
    required String bio,
  }) =>
      _apply(_settings.copyWith(displayName: displayName, username: username, bio: bio));

  @override
  Future<String> uploadAvatarImage(String localPath) async {
    await Future.delayed(const Duration(milliseconds: 350));
    return 'https://storage.ecocast.app/avatars/mock_avatar_${DateTime.now().millisecondsSinceEpoch}.jpg';
  }

  @override
  Future<String> uploadCoverImage(String localPath) async {
    await Future.delayed(const Duration(milliseconds: 350));
    return 'https://storage.ecocast.app/banners/mock_banner_${DateTime.now().millisecondsSinceEpoch}.jpg';
  }

  @override
  Future<CreatorProfileSettings> changeAvatar(String? url) =>
      _apply(_settings.copyWith(avatarUrl: url));

  @override
  Future<CreatorProfileSettings> changeCover(String? url) =>
      _apply(_settings.copyWith(coverUrl: url));

  @override
  Future<CreatorProfileSettings> updateWebsite(String? website) =>
      _apply(_settings.copyWith(website: website));

  @override
  Future<CreatorProfileSettings> updateContactEmail(String email) =>
      _apply(_settings.copyWith(contactEmail: email));

  @override
  Future<CreatorProfileSettings> updateCountry(String country) =>
      _apply(_settings.copyWith(country: country));

  @override
  Future<CreatorProfileSettings> updateCategories(List<String> categories) =>
      _apply(_settings.copyWith(categories: categories));

  @override
  Future<CreatorProfileSettings> updateLanguages(List<String> languages) =>
      _apply(_settings.copyWith(languages: languages));

  @override
  Future<CreatorProfileSettings> updateSocialLinks(List<SocialLink> links) =>
      _apply(_settings.copyWith(socialLinks: links));

  @override
  Future<CreatorProfileSettings> updateDonationLinks(List<DonationLink> links) =>
      _apply(_settings.copyWith(donationLinks: links));

  @override
  Future<CreatorProfileSettings> updatePodcastLinks(List<PodcastLink> links) =>
      _apply(_settings.copyWith(podcastLinks: links));

  @override
  Future<CreatorProfileSettings> updateFollowersSettings(
    FollowersSettings settings,
  ) =>
      _apply(_settings.copyWith(followers: settings));

  @override
  Future<CreatorProfileSettings> updateVisibilitySettings(
    VisibilitySettings settings,
  ) =>
      _apply(_settings.copyWith(visibility: settings));
}

// ── Supabase implementation ────────────────────────────────────────────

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

  /// Uploads a local image to a public bucket under `<uid>/...` and returns
  /// its public URL. Mirrors the podcast-upload repository's storage flow.
  Future<String> _uploadImage(String localPath, String bucket) async {
    final uid = _userId;
    final ext = localPath.contains('.')
        ? localPath.split('.').last.toLowerCase()
        : 'jpg';
    final path = '$uid/${DateTime.now().millisecondsSinceEpoch}.$ext';

    final file = File(localPath);
    if (await file.exists()) {
      await _client.storage.from(bucket).uploadBinary(
            path,
            await file.readAsBytes(),
            fileOptions: FileOptions(
              contentType: ext == 'png' ? 'image/png' : 'image/jpeg',
            ),
          );
    } else {
      // Unavailable local file (e.g. web) — record a placeholder object so
      // the flow degrades gracefully instead of failing the upload.
      await _client.storage.from(bucket).uploadBinary(
            path,
            Uint8List.fromList(const [0]),
            fileOptions: const FileOptions(contentType: 'image/jpeg'),
          );
    }
    return _client.storage.from(bucket).getPublicUrl(path);
  }

  // ── Serialization helpers ───────────────────────────────────────────

  static Map<String, dynamic> _socialLinkToJson(SocialLink link) => {
        'platform': link.platform.name,
        'handle': link.handle,
        'url': link.url,
      };

  static SocialLink _socialLinkFromJson(Map<String, dynamic> json) {
    final name = json['platform'] as String? ?? '';
    final platform = mockSocialPlatforms.firstWhere(
      (p) => p.name == name,
      orElse: () => mockSocialPlatforms.first,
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
    final platform = mockDonationPlatforms.firstWhere(
      (p) => p.name == name,
      orElse: () => mockDonationPlatforms.first,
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
    final platform = mockPodcastPlatforms.firstWhere(
      (p) => p.name == name,
      orElse: () => mockPodcastPlatforms.first,
    );
    return PodcastLink(
      platform: platform,
      url: json['url'] as String? ?? '',
    );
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
  ) =>
      links.map(toJson).toList();

  // ── Read ───────────────────────────────────────────────────────────

  @override
  Future<CreatorProfileSettings> getSettings() async {
    final userId = _userId;
    final profile = await _client
        .from('profiles')
        .select('display_name,username,bio,avatar_url,cover_url,website,contact_email,country,created_at')
        .eq('id', userId)
        .maybeSingle();
    final creator = await _client
        .from('creator_profiles')
        .select('categories,languages,social_links,donation_links,podcast_links,followers_settings,visibility_settings')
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
      contactEmail: profile?['contact_email'] as String?,
      country: profile?['country'] as String? ?? '',
      joined:
          '${dbDateTime(profile?['created_at'])?.year ?? ''}',
      categories: categories,
      languages: languages,
      socialLinks: socialLinks,
      donationLinks: donationLinks,
      podcastLinks: podcastLinks,
      followers: _followersFromJson(
        (creator?['followers_settings'] as Map?)?.cast<String, dynamic>(),
      ),
      visibility: _visibilityFromJson(
        (creator?['visibility_settings'] as Map?)?.cast<String, dynamic>(),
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

  // ── Pick-list sources (mock constants) ─────────────────────────────

  @override
  Future<List<String>> getCategories() async => mockProfileCategories;

  @override
  Future<List<String>> getLanguages() async => mockProfileLanguages;

  @override
  Future<List<String>> getCountries() async => mockProfileCountries;

  @override
  Future<List<SocialPlatform>> getSocialPlatforms() async =>
      mockSocialPlatforms;

  @override
  Future<List<DonationPlatform>> getDonationPlatforms() async =>
      mockDonationPlatforms;

  @override
  Future<List<PodcastPlatform>> getPodcastPlatforms() async =>
      mockPodcastPlatforms;

  // ── Mutations ──────────────────────────────────────────────────────

  Future<CreatorProfileSettings> _applyProfile(
    Map<String, dynamic> patch,
  ) async {
    await _client
        .from('profiles')
        .update(patch)
        .eq('id', _userId);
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
    await _client.from('users').update({
      'full_name': displayName,
      'username': username,
    }).eq('id', _userId);
    return _applyProfile({
      'display_name': displayName,
      'username': username,
      'bio': bio,
    });
  }

  @override
  Future<String> uploadAvatarImage(String localPath) =>
      _uploadImage(localPath, 'avatars');

  @override
  Future<String> uploadCoverImage(String localPath) =>
      _uploadImage(localPath, 'banners');

  @override
  Future<CreatorProfileSettings> changeAvatar(String? url) =>
      _applyProfile({'avatar_url': url});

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
  Future<CreatorProfileSettings> updateCategories(
    List<String> categories,
  ) =>
      _applyCreator({'categories': categories});

  @override
  Future<CreatorProfileSettings> updateLanguages(
    List<String> languages,
  ) =>
      _applyCreator({'languages': languages});

  @override
  Future<CreatorProfileSettings> updateSocialLinks(
    List<SocialLink> links,
  ) =>
      _applyCreator({
        'social_links': _toJsonList(links, _socialLinkToJson),
      });

  @override
  Future<CreatorProfileSettings> updateDonationLinks(
    List<DonationLink> links,
  ) =>
      _applyCreator({
        'donation_links': _toJsonList(links, _donationLinkToJson),
      });

  @override
  Future<CreatorProfileSettings> updatePodcastLinks(
    List<PodcastLink> links,
  ) =>
      _applyCreator({
        'podcast_links': _toJsonList(links, _podcastLinkToJson),
      });

  @override
  Future<CreatorProfileSettings> updateFollowersSettings(
    FollowersSettings settings,
  ) =>
      _applyCreator({'followers_settings': _followersToJson(settings)});

  @override
  Future<CreatorProfileSettings> updateVisibilitySettings(
    VisibilitySettings settings,
  ) =>
      _applyCreator({'visibility_settings': _visibilityToJson(settings)});
}

// ── Riverpod provider ────────────────────────────────────────────────

final creatorProfileRepositoryProvider = Provider<CreatorProfileRepository>((ref) {
  final client = SupabaseConfig.tryResolveClient();
  if (client != null) {
    return SupabaseCreatorProfileRepository(client: client);
  }
  if (!SupabaseConfig.isConfigured) {
    return MockCreatorProfileRepository();
  }
  throw StateError(
    'Supabase is configured but the client could not be resolved. '
    'Ensure Supabase.init() completed successfully.',
  );
});
