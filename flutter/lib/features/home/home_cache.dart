import 'dart:convert';

import '../../repositories/offline_cache_repository.dart';
import '../../repositories/podcast_repository.dart';
import '../podcast/podcast_data.dart';
import 'home_data.dart';
import 'home_models.dart';

// ═══════════════════════════════════════════════════════════════════
// Home dashboard offline cache (Hive via OfflineCacheRepository).
//
// Serializes the Home payload to plain JSON so the dashboard keeps working
// offline and loads instantly from cache on relaunch (\"cached loading\").
// Every access is best-effort: cache failures (Hive not initialized, corrupt
// entries) degrade silently to a network-only load.
// ═══════════════════════════════════════════════════════════════════

/// Everything the Home dashboard persists offline.
class HomeCachePayload {
  const HomeCachePayload({
    this.user,
    this.trending = const [],
    this.continueEntries = const [],
    this.creators = const [],
    this.recommendations = const [],
    this.cachedAt,
  });

  final HomeUserInfo? user;
  final List<Podcast> trending;
  final List<ContinueEntry> continueEntries;
  final List<Creator> creators;
  final List<Podcast> recommendations;
  final DateTime? cachedAt;

  bool get isEmpty =>
      user == null &&
      trending.isEmpty &&
      continueEntries.isEmpty &&
      creators.isEmpty &&
      recommendations.isEmpty;

  /// Whether the payload is fresh enough to serve without a network round
  /// trip (stale-while-revalidate window).
  bool isFresh({Duration maxAge = const Duration(minutes: 10)}) {
    if (cachedAt == null) return false;
    return DateTime.now().difference(cachedAt!) <= maxAge;
  }

  Map<String, dynamic> toJson() => {
        if (user != null) 'user': _userToJson(user!),
        'trending': [for (final p in trending) _podcastToJson(p)],
        'continue': [
          for (final e in continueEntries)
            {
              ..._episodeToJson(e.episode),
              'position_s': e.position.inSeconds,
              'duration_s': e.duration.inSeconds,
              if (e.podcast != null) 'podcast': _podcastToJson(e.podcast!),
            },
        ],
        'creators': [for (final c in creators) _creatorToJson(c)],
        'recommendations': [
          for (final p in recommendations) _podcastToJson(p),
        ],
        'cached_at': cachedAt?.toIso8601String(),
      };

  factory HomeCachePayload.fromJson(Map<String, dynamic> json) {
    return HomeCachePayload(
      user: json['user'] is Map ? _userFromJson(json['user'] as Map) : null,
      trending: [
        for (final m in (json['trending'] as List? ?? const []))
          if (m is Map) _podcastFromJson(m),
      ],
      continueEntries: [
        for (final m in (json['continue'] as List? ?? const []))
          if (m is Map) _entryFromJson(m),
      ],
      creators: [
        for (final m in (json['creators'] as List? ?? const []))
          if (m is Map) _creatorFromJson(m),
      ],
      recommendations: [
        for (final m in (json['recommendations'] as List? ?? const []))
          if (m is Map) _podcastFromJson(m),
      ],
      cachedAt: DateTime.tryParse(json['cached_at'] as String? ?? ''),
    );
  }
}

/// Reads the cached Home payload. `null` when absent or unreadable.
Future<HomeCachePayload?> loadHomeCache(OfflineCacheRepository cache) async {
  try {
    final raw = await cache.readData<Map<String, dynamic>>(
      CacheArea.home,
      CacheArea.singleKey,
    );
    if (raw == null) return null;
    return HomeCachePayload.fromJson(raw);
  } catch (_) {
    return null;
  }
}

/// Writes the Home payload to the offline cache. Never throws.
Future<void> saveHomeCache(
  OfflineCacheRepository cache,
  HomeCachePayload payload,
) async {
  try {
    await cache.write<Map<String, dynamic>>(
      CacheArea.home,
      CacheArea.singleKey,
      payload.toJson(),
      ttl: const Duration(hours: 24),
    );
  } catch (_) {
    // Best-effort; offline cache is a nicety, never a dependency.
  }
}

// ── Serialization (home-only field sets, so shared models stay untouched) ──

Map<String, dynamic> _userToJson(HomeUserInfo u) => {
      'display_name': u.displayName,
      'username': u.username,
      'avatar_url': u.avatarUrl,
      'is_creator': u.isCreator,
      'is_verified': u.isVerified,
    };

HomeUserInfo _userFromJson(Map json) => HomeUserInfo(
      displayName: json['display_name'] as String? ?? '',
      username: json['username'] as String? ?? '',
      avatarUrl: json['avatar_url'] as String? ?? '',
      isCreator: json['is_creator'] as bool? ?? false,
      isVerified: json['is_verified'] as bool? ?? false,
    );

Map<String, dynamic> _podcastToJson(Podcast p) => {
      'id': p.id,
      'title': p.title,
      'creator': p.creator,
      'creator_avatar': p.creatorAvatar,
      'cover': p.cover,
      'duration': p.duration,
      'category': p.category,
      'plays': p.plays,
      'is_live': p.isLive,
      'episodes': p.episodes,
      'description': p.description,
    };

Podcast _podcastFromJson(Map json) => Podcast(
      id: (json['id'] as num).toInt(),
      title: json['title'] as String? ?? '',
      creator: json['creator'] as String? ?? '',
      creatorAvatar: json['creator_avatar'] as String? ?? '',
      cover: json['cover'] as String? ?? '',
      duration: json['duration'] as String? ?? '',
      category: json['category'] as String? ?? '',
      plays: json['plays'] as String? ?? '',
      isLive: json['is_live'] as bool? ?? false,
      episodes: (json['episodes'] as num?)?.toInt() ?? 0,
      description: json['description'] as String? ?? '',
    );

Map<String, dynamic> _episodeToJson(Episode e) => {
      'id': e.id,
      'number': e.number,
      'title': e.title,
      'duration': e.duration,
      'date': e.date,
      'plays': e.plays,
      'audio_url': e.audioUrl,
      'duration_s': e.durationSeconds,
      'description': e.description,
    };

ContinueEntry _entryFromJson(Map json) {
  final episode = Episode(
    id: (json['id'] as num?)?.toInt(),
    number: (json['number'] as num?)?.toInt() ?? 0,
    title: json['title'] as String? ?? '',
    duration: json['duration'] as String? ?? '',
    date: json['date'] as String? ?? '',
    plays: json['plays'] as String? ?? '',
    audioUrl: json['audio_url'] as String?,
    durationSeconds: (json['duration_s'] as num?)?.toInt(),
    description: json['description'] as String?,
  );
  return ContinueEntry(
    episode: episode,
    position: Duration(seconds: (json['position_s'] as num?)?.toInt() ?? 0),
    duration: Duration(seconds: (json['duration_s'] as num?)?.toInt() ?? 0),
    podcast: json['podcast'] is Map
        ? _podcastFromJson(json['podcast'] as Map)
        : null,
  );
}

Map<String, dynamic> _creatorToJson(Creator c) => {
      'id': c.id,
      'name': c.name,
      'handle': c.handle,
      'avatar': c.avatar,
      'followers': c.followers,
      'category': c.category,
      'verified': c.verified,
      'podcasts': c.podcasts,
    };

Creator _creatorFromJson(Map json) => Creator(
      id: (json['id'] as num).toInt(),
      name: json['name'] as String? ?? '',
      handle: json['handle'] as String? ?? '',
      avatar: json['avatar'] as String? ?? '',
      followers: json['followers'] as String? ?? '',
      category: json['category'] as String? ?? '',
      verified: json['verified'] as bool? ?? false,
      podcasts: (json['podcasts'] as num?)?.toInt() ?? 0,
    );

/// Compact JSON text — handy for cache debugging / tests.
String homeCacheToDebugJson(HomeCachePayload payload) =>
    const JsonEncoder.withIndent('  ').convert(payload.toJson());
