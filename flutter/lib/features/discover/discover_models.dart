import 'package:flutter/material.dart' show Color;

import '../home/home_data.dart' show Creator, Podcast;
import '../live/live_data.dart' show LiveRoom;

// ═══════════════════════════════════════════════════════════════════
// Discover domain models — all consumed by the Discover repository /
// providers and mapped from the Sprint 3 backend (categories, hashtags,
// search_history, featured_collections + the discover RPCs).
// ═══════════════════════════════════════════════════════════════════

/// Parses a `#RRGGBB` / `#RRGGBBAA` hex string into a [Color].
Color colorFromHex(String? hex, {Color fallback = const Color(0xFF7C5CFF)}) {
  final value = hex?.replaceFirst('#', '');
  if (value == null || value.length < 6) return fallback;
  final parsed = int.tryParse(value, radix: 16);
  if (parsed == null) return fallback;
  if (value.length == 6) return Color(0xFF000000 | parsed);
  return Color(parsed);
}

/// A search-history entry. Pinned entries (Sprint 12) sort to the top of
/// the recent-searches row and survive the 20-entry cap.
class SearchHistoryEntry {
  const SearchHistoryEntry({required this.query, this.isPinned = false});

  final String query;
  final bool isPinned;

  Map<String, dynamic> toJson() => {'query': query, 'is_pinned': isPinned};

  factory SearchHistoryEntry.fromJson(Map<String, dynamic> json) =>
      SearchHistoryEntry(
        query: (json['query'] as String?) ?? '',
        isPinned: (json['is_pinned'] as bool?) ?? false,
      );
}

/// A backend-driven browse category (DB `categories` table).
class DiscoverCategory {
  const DiscoverCategory({
    required this.slug,
    required this.name,
    required this.description,
    required this.icon,
    required this.colorHex,
    this.podcastCount = 0,
  });

  final String slug;
  final String name;
  final String description;

  /// Material icon name stored on the backend (e.g. `memory_rounded`).
  final String icon;

  /// Hex color string (e.g. `#6366F1`).
  final String colorHex;

  /// Live count of published podcasts in this category.
  final int podcastCount;

  Color get color => colorFromHex(colorHex);

  Map<String, dynamic> toJson() => {
        'slug': slug,
        'name': name,
        'description': description,
        'icon': icon,
        'color': colorHex,
        'podcast_count': podcastCount,
      };

  factory DiscoverCategory.fromJson(Map<String, dynamic> json) =>
      DiscoverCategory(
        slug: json['slug'] as String? ?? '',
        name: json['name'] as String? ?? '',
        description: json['description'] as String? ?? '',
        icon: json['icon'] as String? ?? 'tag_rounded',
        colorHex: json['color'] as String? ?? '#7C5CFF',
        podcastCount: (json['podcast_count'] as num?)?.toInt() ?? 0,
      );
}

/// A hashtag aggregated from podcast / episode tags (DB `hashtags`).
class DiscoverHashtag {
  const DiscoverHashtag({
    required this.tag,
    this.usageCount = 0,
    this.trendingScore = 0,
  });

  final String tag;
  final int usageCount;
  final double trendingScore;

  Map<String, dynamic> toJson() => {
        'tag': tag,
        'usage_count': usageCount,
        'trending_score': trendingScore,
      };

  factory DiscoverHashtag.fromJson(Map<String, dynamic> json) =>
      DiscoverHashtag(
        tag: json['tag'] as String? ?? '',
        usageCount: (json['usage_count'] as num?)?.toInt() ?? 0,
        trendingScore: (json['trending_score'] as num?)?.toDouble() ?? 0,
      );
}

/// An episode search hit, carrying its podcast for display / playback.
class EpisodeHit {
  const EpisodeHit({
    required this.episodeId,
    required this.title,
    required this.durationSeconds,
    required this.publishedAt,
    required this.plays,
    required this.podcastId,
    required this.podcastTitle,
    this.artworkUrl,
    this.audioUrl,
    this.description,
    this.creatorName = '',
    this.creatorAvatar = '',
    this.creatorId='',this.creatorUsername = '',
  });

  final int episodeId;
  final String title;
  final int durationSeconds;
  final DateTime? publishedAt;
  final int plays;
  final int podcastId;
  final String podcastTitle;
  final String? artworkUrl;
  final String? audioUrl;
  final String? description;
  final String creatorName;
  final String creatorAvatar;
  final String creatorId; final String creatorUsername;

  Map<String, dynamic> toJson() => {
        'episode_id': episodeId,
        'title': title,
        'duration_seconds': durationSeconds,
        'published_at': publishedAt?.toIso8601String(),
        'plays': plays,
        'podcast_id': podcastId,
        'podcast_title': podcastTitle,
        'artwork_url': artworkUrl,
        'audio_url': audioUrl,
        'description': description,
        'creator_name': creatorName,
        'creator_avatar': creatorAvatar,
        'creator_id':creatorId,'creator_username': creatorUsername,
      };

  factory EpisodeHit.fromJson(Map<String, dynamic> json) => EpisodeHit(
        episodeId: ((json['PublicId'] ?? json['episode_id']) as num?)?.toInt() ??
            0,
        title: json['Title'] as String? ?? json['title'] as String? ?? '',
        durationSeconds: json['Duration'] != null
            ? _intervalSeconds(json['Duration'])
            : (json['duration_seconds'] as num?)?.toInt() ?? 0,
        publishedAt: _parseDate(json['PublishedAt'] ?? json['published_at']),
        plays: ((json['PlayCount'] ?? json['plays']) as num?)?.toInt() ?? 0,
        podcastId: ((json['podcast_public_id'] ?? json['podcast_id']) as num?)
                ?.toInt() ??
            0,
        podcastTitle: json['podcast_title'] as String? ?? 'Standalone episode',
        artworkUrl: json['artwork_url'] as String? ??
            json['ThumbnailUrl'] as String?,
        audioUrl: json['audio_url'] as String? ?? json['AudioUrl'] as String?,
        description: json['Description'] as String? ??
            json['description'] as String?,
        creatorName: json['creator_name'] as String? ?? '',
        creatorAvatar: json['creator_avatar'] as String? ?? '',
        creatorId:json['creator_id'] as String? ?? '', creatorUsername: json['creator_username'] as String? ?? '',
      );

  static int _intervalSeconds(Object? value) {
    if (value == null) return 0;
    final s = value.toString().trim();
    if (s.isEmpty) return 0;
    final iso = RegExp(r'PT(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?').firstMatch(s);
    if (iso != null && s.startsWith('PT')) {
      final h = int.tryParse(iso.group(1) ?? '') ?? 0;
      final m = int.tryParse(iso.group(2) ?? '') ?? 0;
      final sec = int.tryParse(iso.group(3) ?? '') ?? 0;
      return h * 3600 + m * 60 + sec;
    }
    final parts = s.split(':');
    if (parts.length >= 3) {
      final h = int.tryParse(parts[parts.length - 3]) ?? 0;
      final m = int.tryParse(parts[parts.length - 2]) ?? 0;
      final sec = int.tryParse(parts[parts.length - 1]) ?? 0;
      return h * 3600 + m * 60 + sec;
    }
    if (parts.length == 2) {
      return (int.tryParse(parts[0]) ?? 0) * 60 + (int.tryParse(parts[1]) ?? 0);
    }
    return int.tryParse(s) ?? 0;
  }

  static DateTime? _parseDate(Object? value) {
    if (value is DateTime) return value;
    if (value is String) return DateTime.tryParse(value);
    return null;
  }
}

/// Grouped results returned by `discover_search`.
class DiscoverSearchResults {
  const DiscoverSearchResults({
    this.podcasts = const [],
    this.episodes = const [],
    this.creators = const [],
    this.liveRooms = const [],
    this.hashtags = const [],
    this.categories = const [],
  });

  final List<Podcast> podcasts;
  final List<EpisodeHit> episodes;
  final List<Creator> creators;

  /// Currently-live rooms matching the query (Sprint 12).
  final List<DiscoverLiveRoom> liveRooms;
  final List<DiscoverHashtag> hashtags;
  final List<DiscoverCategory> categories;

  bool get isEmpty =>
      podcasts.isEmpty &&
      episodes.isEmpty &&
      creators.isEmpty &&
      liveRooms.isEmpty &&
      hashtags.isEmpty &&
      categories.isEmpty;

  /// Serializes the last-committed results for the offline cache.
  Map<String, dynamic> toJson() => {
        'podcasts': [for (final p in podcasts) p.toJson()],
        'episodes': [for (final e in episodes) e.toJson()],
        'creators': [for (final c in creators) c.toJson()],
        'live_rooms': [for (final r in liveRooms) r.toJson()],
        'hashtags': [for (final h in hashtags) h.toJson()],
        'categories': [for (final c in categories) c.toJson()],
      };

  factory DiscoverSearchResults.fromJson(Map<String, dynamic> json) {
    List<T> parse<T>(
      String key,
      T Function(Map<String, dynamic>) fromJson,
    ) =>
        ((json[key] as List?) ?? const [])
            .map((e) => fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
    return DiscoverSearchResults(
      podcasts: parse('podcasts', Podcast.fromJson),
      episodes: parse('episodes', EpisodeHit.fromJson),
      creators: parse('creators', Creator.fromJson),
      liveRooms: parse('live_rooms', DiscoverLiveRoom.fromJson),
      hashtags: parse('hashtags', DiscoverHashtag.fromJson),
      categories: parse('categories', DiscoverCategory.fromJson),
    );
  }
}

/// A live-room hit in search / trending results (DB `live_audio_rooms`).
class DiscoverLiveRoom {
  const DiscoverLiveRoom({
    required this.id,
    required this.title,
    this.hostId='',required this.hostName,
    required this.hostAvatar,
    required this.category,
    required this.listenerCount,
    this.startedAt,
    this.coverUrl,
  });

  final int id;
  final String title;
  final String hostId; final String hostName;
  final String hostAvatar;
  final String category;
  final int listenerCount;
  final DateTime? startedAt;

  /// Room banner (`live_audio_rooms."CoverImageUrl"`) — drives the live
  /// room backdrop when entering from search/trending results.
  final String? coverUrl;

  /// Formats the raw listener count with thousands separators.
  String get listenersLabel => _groupDigits(listenerCount);

  /// Builds a navigable [LiveRoom] for the room-screen route.
  LiveRoom toLiveRoom() => LiveRoom(
        id: id,
        title: title,
        host: Creator(
          id: 0,
          userId:hostId, name: hostName,
          handle: '@host',
          avatar: hostAvatar,
          followers: '',
          category: category,
          verified: false,
          podcasts: 0,
        ),
        category: category,
        listeners: listenersLabel,
        pinnedMessage: '',
        coverUrl: coverUrl,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'host_id':hostId,'host_name': hostName,
        'host_avatar': hostAvatar,
        'category': category,
        'listener_count': listenerCount,
        'started_at': startedAt?.toIso8601String(),
        'cover_url': coverUrl,
      };

  factory DiscoverLiveRoom.fromJson(Map<String, dynamic> json) =>
      DiscoverLiveRoom(
        id: (json['id'] as num?)?.toInt() ??
            (json['public_id'] as num?)?.toInt() ??
            0,
        title: json['title'] as String? ?? '',
        hostId:json['host_id'] as String? ?? '',hostName: json['host_name'] as String? ?? 'Host',
        hostAvatar: json['host_avatar'] as String? ?? '',
        category: json['category'] as String? ?? '',
        listenerCount: (json['listener_count'] as num?)?.toInt() ?? 0,
        startedAt: json['started_at'] is String
            ? DateTime.tryParse(json['started_at'] as String)
            : null,
        coverUrl: json['cover_url'] as String? ??
            json['CoverImageUrl'] as String?,
      );

  static String _groupDigits(int value) {
    final s = value.toString();
    final buffer = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buffer.write(',');
      buffer.write(s[i]);
    }
    return buffer.toString();
  }
}

/// A trending search query with its 24h window count.
class TrendingSearch {
  const TrendingSearch({required this.query, this.searchCount = 0});

  final String query;
  final int searchCount;

  Map<String, dynamic> toJson() =>
      {'query': query, 'search_count': searchCount};

  factory TrendingSearch.fromJson(Map<String, dynamic> json) => TrendingSearch(
        query: json['query'] as String? ?? '',
        searchCount: (json['search_count'] as num?)?.toInt() ?? 0,
      );
}

/// A lightweight podcast suggestion (title + creator) for the type-ahead panel.
class PodcastSuggestion {
  const PodcastSuggestion({
    required this.title,
    required this.creatorName,
    required this.creatorAvatar,
  });

  final String title;
  final String creatorName;
  final String creatorAvatar;

  factory PodcastSuggestion.fromJson(Map<String, dynamic> json) =>
      PodcastSuggestion(
        title: json['title'] as String? ?? '',
        creatorName: json['creator_name'] as String? ?? '',
        creatorAvatar: json['creator_avatar'] as String? ?? '',
      );
}

/// Suggestions shown while typing (recent / trending / prefix matches).
class SearchSuggestionSet {
  const SearchSuggestionSet({
    this.recent = const [],
    this.trending = const [],
    this.podcasts = const [],
    this.creators = const [],
    this.hashtags = const [],
  });

  final List<String> recent;
  final List<TrendingSearch> trending;
  final List<PodcastSuggestion> podcasts;
  final List<Creator> creators;
  final List<DiscoverHashtag> hashtags;

  bool get isEmpty =>
      recent.isEmpty &&
      trending.isEmpty &&
      podcasts.isEmpty &&
      creators.isEmpty &&
      hashtags.isEmpty;

  /// Number of suggestion rows to render.
  int get rowCount => [
        if (recent.isNotEmpty) 1,
        if (trending.isNotEmpty) 1,
        if (podcasts.isNotEmpty) 1,
        if (creators.isNotEmpty) 1,
        if (hashtags.isNotEmpty) 1,
      ].length;

  factory SearchSuggestionSet.fromJson(Map<String, dynamic> json) {
    List<Map<String, dynamic>> list(String key) =>
        ((json[key] as List?) ?? const [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
    return SearchSuggestionSet(
      recent: list('recent')
          .map((e) => e['query'] as String? ?? '')
          .where((q) => q.isNotEmpty)
          .toList(),
      trending: list('trending').map(TrendingSearch.fromJson).toList(),
      podcasts: list('podcasts').map(PodcastSuggestion.fromJson).toList(),
      creators: list('creators').map(_creatorFromSuggestionRow).toList(),
      hashtags: list('hashtags').map(DiscoverHashtag.fromJson).toList(),
    );
  }

  static Creator _creatorFromSuggestionRow(Map<String, dynamic> row) =>
      Creator(
        id: 0,
        name: row['full_name'] as String? ?? 'Creator',
        handle: '@${row['username'] as String? ?? 'creator'}',
        avatar: row['avatar_url'] as String? ?? '',
        followers: (row['followers'] as num?)?.toInt() == null
            ? ''
            : '${(row['followers'] as num).toInt()}',
        category: '',
        verified: row['is_verified'] as bool? ?? false,
        podcasts: 0,
      );
}

/// A saved search (owner-only, DB `saved_searches`).
class SavedSearch {
  const SavedSearch({
    required this.id,
    required this.query,
    required this.title,
    this.createdAt,
  });

  final int id;
  final String query;
  final String title;
  final DateTime? createdAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'query': query,
        'title': title,
        'created_at': createdAt?.toIso8601String(),
      };

  factory SavedSearch.fromJson(Map<String, dynamic> json) => SavedSearch(
        id: (json['id'] as num?)?.toInt() ?? 0,
        query: json['query'] as String? ?? '',
        title: json['title'] as String? ?? json['query'] as String? ?? '',
        createdAt: json['created_at'] is String
            ? DateTime.tryParse(json['created_at'] as String)
            : null,
      );
}

/// Backend-computed trending across every content type (rolling 7-day
/// windows) returned by `get_trending`.
class TrendingResults {
  const TrendingResults({
    this.podcasts = const [],
    this.episodes = const [],
    this.creators = const [],
    this.hashtags = const [],
    this.categories = const [],
    this.liveRooms = const [],
  });

  final List<Podcast> podcasts;
  final List<EpisodeHit> episodes;
  final List<Creator> creators;
  final List<DiscoverHashtag> hashtags;
  final List<DiscoverCategory> categories;
  final List<DiscoverLiveRoom> liveRooms;

  bool get isEmpty =>
      podcasts.isEmpty &&
      episodes.isEmpty &&
      creators.isEmpty &&
      hashtags.isEmpty &&
      categories.isEmpty &&
      liveRooms.isEmpty;
}

/// A backend-configurable featured collection (DB `featured_collections`).
class FeaturedCollection {
  const FeaturedCollection({
    required this.slug,
    required this.title,
    required this.description,
    required this.accentHex,
    this.coverUrl,
    this.collectionType = 'trending_week',
    this.category,
    this.podcasts = const [],
  });

  final String slug;
  final String title;
  final String description;
  final String accentHex;
  final String? coverUrl;

  /// editor_picks | trending_week | new_releases | most_shared | category
  final String collectionType;

  /// For category picks.
  final String? category;

  /// Resolved podcasts (up to 6) from the backend.
  final List<Podcast> podcasts;

  Color get accent => colorFromHex(accentHex);

  Map<String, dynamic> toJson() => {
        'slug': slug,
        'title': title,
        'description': description,
        'accent': accentHex,
        'cover_url': coverUrl,
        'collection_type': collectionType,
        'category': category,
        'podcast_ids': [for (final p in podcasts) p.id],
      };

  factory FeaturedCollection.fromJson(Map<String, dynamic> json) =>
      FeaturedCollection(
        slug: json['slug'] as String? ?? '',
        title: json['title'] as String? ?? '',
        description: json['description'] as String? ?? '',
        accentHex: json['accent'] as String? ?? '#7C5CFF',
        coverUrl: json['cover_url'] as String?,
        collectionType: json['collection_type'] as String? ?? 'trending_week',
        category: json['category'] as String?,
      );
}

/// The five discovery shelves for the grid (newest / trending / popular /
/// editors / recommended).
class DiscoverShelves {
  const DiscoverShelves({
    this.newest = const [],
    this.trending = const [],
    this.popular = const [],
    this.charts = const [],
    this.editors = const [],
    this.recommended = const [],
  });

  final List<Podcast> newest;
  final List<Podcast> trending;
  final List<Podcast> popular;
  final List<Podcast> charts;
  final List<Podcast> editors;
  final List<Podcast> recommended;
}

/// Sort options for the filtered podcast grid.
enum DiscoverSort { popular, newest, oldest }

/// Combinable filters for `get_filtered_podcasts`.
class DiscoverFilters {
  const DiscoverFilters({
    this.category,
    this.language,
    this.creatorName,
    this.hashtag,
    this.minMinutes,
    this.maxMinutes,
    this.from,
    this.to,
    this.sort = DiscoverSort.popular,
  });

  final String? category;
  final String? language;

  /// Creator display name (filter by a specific creator's podcasts).
  final String? creatorName;

  /// Filter to podcasts tagged with this hashtag.
  final String? hashtag;
  final int? minMinutes;
  final int? maxMinutes;
  final DateTime? from;
  final DateTime? to;
  final DiscoverSort sort;

  bool get isActive =>
      category != null ||
      language != null ||
      creatorName != null ||
      hashtag != null ||
      minMinutes != null ||
      maxMinutes != null ||
      from != null ||
      to != null ||
      sort != DiscoverSort.popular;

  int get activeCount => [
        if (category != null) 1,
        if (language != null) 1,
        if (creatorName != null) 1,
        if (hashtag != null) 1,
        if (minMinutes != null || maxMinutes != null) 1,
        if (from != null || to != null) 1,
        if (sort != DiscoverSort.popular) 1,
      ].length;

  DiscoverFilters copyWith({
    String? category,
    bool clearCategory = false,
    String? language,
    bool clearLanguage = false,
    String? creatorName,
    bool clearCreator = false,
    String? hashtag,
    bool clearHashtag = false,
    int? minMinutes,
    bool clearMin = false,
    int? maxMinutes,
    bool clearMax = false,
    DateTime? from,
    bool clearFrom = false,
    DateTime? to,
    bool clearTo = false,
    DiscoverSort? sort,
  }) =>
      DiscoverFilters(
        category: clearCategory ? null : (category ?? this.category),
        language: clearLanguage ? null : (language ?? this.language),
        creatorName: clearCreator ? null : (creatorName ?? this.creatorName),
        hashtag: clearHashtag ? null : (hashtag ?? this.hashtag),
        minMinutes: clearMin ? null : (minMinutes ?? this.minMinutes),
        maxMinutes: clearMax ? null : (maxMinutes ?? this.maxMinutes),
        from: clearFrom ? null : (from ?? this.from),
        to: clearTo ? null : (to ?? this.to),
        sort: sort ?? this.sort,
      );

  Map<String, dynamic> toRpcParams({int limit = 30, int offset = 0}) => {
        'p_category': category,
        'p_language': language,
        'p_creator_name': creatorName,
        'p_hashtag': hashtag,
        'p_min_minutes': minMinutes,
        'p_max_minutes': maxMinutes,
        'p_from': from?.toUtc().toIso8601String(),
        'p_to': to?.toUtc().toIso8601String(),
        'p_sort': switch (sort) {
          DiscoverSort.popular => 'popular',
          DiscoverSort.newest => 'newest',
          DiscoverSort.oldest => 'oldest',
        },
        'p_limit': limit,
        'p_offset': offset,
      };
}
