// ═══════════════════════════════════════════════════════════════════
// Podcast detail data models.
//
// Production data comes from Supabase.
// ═══════════════════════════════════════════════════════════════════

class Episode {
  const Episode({
    this.id,
    required this.number,
    required this.title,
    required this.duration,
    required this.date,
    required this.plays,
    this.audioUrl,
    this.durationSeconds,
    this.description,
    this.isPremium = false,
    this.artworkUrl,
  });

  /// App-facing public id (DB `PublicId`). Null for mock episodes.
  final int? id;
  final int number;
  final String title;
  final String duration;
  final String date;
  final String plays;

  /// Streaming URL for the episode audio (DB `AudioUrl`). Null for mock
  /// episodes / before an upload is linked.
  final String? audioUrl;

  /// Exact duration in seconds (DB `Duration` interval), when known.
  final int? durationSeconds;

  /// Episode description / show notes (DB `Description`).
  final String? description;

  /// Premium (subscriber-only) episode — DB `IsPremium`. Hidden behind the
  /// paywall for non-subscribers; excluded from the public RSS feed.
  final bool isPremium;

  /// Episode-specific artwork (DB `ThumbnailUrl`), when present.
  final String? artworkUrl;
}

/// Episode statistics from the `get_episode_stats` RPC.
class EpisodeStats {
  const EpisodeStats({
    required this.episodeId,
    required this.plays,
    required this.likes,
    required this.comments,
    required this.downloads,
    required this.bookmarks,
    this.duration,
    this.publishedAt,
    this.status,
  });

  /// App-facing episode id (DB `PublicId`).
  final int episodeId;
  final int plays;
  final int likes;
  final int comments;
  final int downloads;
  final int bookmarks;
  final Duration? duration;
  final DateTime? publishedAt;
  final String? status;
}
