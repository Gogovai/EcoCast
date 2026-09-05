import '../home/home_data.dart';

// ═══════════════════════════════════════════════════════════════════
// Temporary mock data for the Podcast Detail screen.
//
// Mirrors the React source of truth (`src/App.tsx` — EPISODES) plus the
// detail-only fields (followers, verified) derived from `mockCreators`.
// No APIs are connected yet; these constants are replaced by real
// repositories when data lands.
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
    this.isPremium = false,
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

  /// Premium (subscriber-only) episode — DB `IsPremium`. Hidden behind the
  /// paywall for non-subscribers; excluded from the public RSS feed.
  final bool isPremium;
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

/// React `EPISODES` (shared across podcasts for now, exactly like React).
const List<Episode> mockEpisodes = [
  Episode(
    id: 1,
    number: 84,
    title: 'GPT-5 and What Comes Next',
    duration: '42 min',
    date: 'Aug 1, 2026',
    plays: '124K',
  ),
  Episode(
    id: 2,
    number: 83,
    title: 'The Ethics of Autonomous Systems',
    duration: '58 min',
    date: 'Jul 25, 2026',
    plays: '98K',
  ),
  Episode(
    id: 3,
    number: 82,
    title: 'Building AI Products in 2026',
    duration: '36 min',
    date: 'Jul 18, 2026',
    plays: '211K',
  ),
  Episode(
    id: 4,
    number: 81,
    title: 'When Machines Dream',
    duration: '49 min',
    date: 'Jul 10, 2026',
    plays: '87K',
  ),
];

/// Temporary followers per podcast id. Taken from `mockCreators.followers`
/// where the creator matches; a stable placeholder for the ones without an
/// entry (e.g. Amara Osei).
const Map<int, String> mockFollowersById = {
  1: '48.2K',
  2: '32.7K',
  3: '61.4K',
  4: '28.9K',
  5: '91.3K',
  6: '12.4K',
};

String mockFollowersFor(Podcast podcast) =>
    mockFollowersById[podcast.id] ?? '10.2K';

/// Verified state derived from the matching `mockCreators` entry.
bool mockCreatorVerified(Podcast podcast) {
  for (final creator in mockCreators) {
    if (creator.name == podcast.creator) return creator.verified;
  }
  return false;
}
