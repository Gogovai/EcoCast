import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/services/content_filter.dart';
import '../core/utils/db_parse.dart';
import '../core/widgets/platform_icon.dart';

import '../core/config/supabase_config.dart';
import '../core/theme/app_colors.dart';
import '../features/discover/discover_models.dart';
import '../features/home/home_data.dart';
import '../features/podcast/podcast_data.dart';

/// Extracts an Unsplash photo id from a full `images.unsplash.com` URL so the
/// [Cover] / [Avatar] widgets (which build their own URLs from a photo id)
/// keep rendering seeded artwork. Non-Unsplash URLs (e.g. Supabase Storage
/// object URLs) pass through untouched.
String photoIdFromUrl(String url) {
  const prefix = 'https://images.unsplash.com/photo-';
  if (url.startsWith(prefix)) {
    final rest = url.substring(prefix.length);
    final end = rest.indexOf('?');
    return end == -1 ? rest : rest.substring(0, end);
  }
  return url;
}

/// An in-progress episode with its saved resume position Ã¢â‚¬â€ the Home
/// "Continue Listening" row.
class ContinueEntry {
  const ContinueEntry({
    required this.episode,
    required this.position,
    required this.duration,
    this.podcast,
  });

  final Episode episode;
  final Duration position;
  final Duration duration;

  /// The episode's podcast, when resolvable Ã¢â‚¬â€ lets the Home row resume
  /// playback directly instead of only deep-linking to the detail page.
  final Podcast? podcast;

  /// 0..1 playback fraction for the progress bar.
  double get progress {
    if (duration.inSeconds <= 0) return 0;
    return (position.inSeconds / duration.inSeconds).clamp(0.0, 1.0);
  }
}

/// A new episode and the show or creator it belongs to.
class NewEpisodeEntry {
  const NewEpisodeEntry({required this.episode, required this.podcast});

  final Episode episode;
  final Podcast podcast;
}

/// A single listening-history row with everything the Library needs to
/// render and resume: the episode, its podcast, the saved position and the
/// last-played time.
class LibraryHistoryEntry {
  const LibraryHistoryEntry({
    required this.episode,
    required this.position,
    required this.duration,
    this.podcast,
    this.playedAt,
  });

  final Episode episode;
  final Duration position;
  final Duration duration;

  /// The episode's podcast, when resolvable.
  final Podcast? podcast;

  /// When the entry was last played (drives "2h ago" labels).
  final DateTime? playedAt;

  /// 0..1 playback fraction (1.0 = finished).
  double get progress {
    if (duration.inSeconds <= 0) return 0;
    return (position.inSeconds / duration.inSeconds).clamp(0.0, 1.0);
  }

  /// True when the episode is still in progress (started, not finished).
  bool get inProgress => progress > 0 && progress < 1;
}

/// A downloaded episode with its podcast Ã¢â‚¬â€ the Library "Downloads" section.
class LibraryDownload {
  const LibraryDownload({required this.podcast, required this.episode});

  final Podcast podcast;
  final Episode episode;
}

/// Abstract interface for podcast and episode data.
abstract class PodcastRepository {
  /// All podcasts.
  Future<List<Podcast>> getPodcasts();

  /// All podcasts with age gating.
  Future<List<Podcast>> getPodcastsWithAgeGate(
    AgeVerificationStatus viewerAgeStatus,
  );

  /// Published podcasts owned by [creatorUserId] (public creator profile).
  Future<List<Podcast>> getPodcastsForCreator(String creatorUserId);

  /// A single podcast by id.
  Future<Podcast> getPodcast(int id);

  /// Episodes for a podcast.
  Future<List<Episode>> getEpisodes(int podcastId);

  /// Podcasts matching a category.
  Future<List<Podcast>> getPodcastsByCategory(String category);

  /// Podcasts matching a category with age gating.
  Future<List<Podcast>> getPodcastsByCategoryWithAgeGate(
    String category,
    AgeVerificationStatus viewerAgeStatus,
  );

  /// Trending / featured podcasts (paginated).
  Future<List<Podcast>> getTrendingPodcasts({int limit = 10, int offset = 0});

  /// Trending / featured podcasts (paginated) with age gating.
  Future<List<Podcast>> getTrendingPodcastsWithAgeGate({
    int limit = 10,
    int offset = 0,
    required AgeVerificationStatus viewerAgeStatus,
  });

  /// Hero carousel items.
  Future<List<HeroItem>> getHeroItems();

  /// Hero carousel items with age gating.
  Future<List<HeroItem>> getHeroItemsWithAgeGate(
    AgeVerificationStatus viewerAgeStatus,
  );

  /// Browse categories.
  Future<List<HomeCategory>> getCategories();

  // Ã¢â€â‚¬Ã¢â€â‚¬ Home dashboard Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  /// Creators ranked by followers / plays / likes / activity for the Home
  /// "Popular Creators" section (real ranking, no mock order).
  Future<List<Creator>> getPopularCreators();

  /// Personalized podcast recommendations built from the signed-in user's
  /// listening history + followed podcasts (category affinity), excluding
  /// what they already listened to. Falls back to trending for new users.
  Future<List<Podcast>> getRecommendedPodcasts();

  /// Latest public episodes for the Discover "New Episodes" shelf.
  Future<List<NewEpisodeEntry>> getNewEpisodes({int limit = 10});

  // Ã¢â€â‚¬Ã¢â€â‚¬ Search Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  /// Podcasts matching a free-text query (title / subtitle / description).
  Future<List<Podcast>> searchPodcasts(String query);

  /// Podcasts matching a free-text query with age gating.
  Future<List<Podcast>> searchPodcastsWithAgeGate(
    String query,
    AgeVerificationStatus viewerAgeStatus,
  );

  // Ã¢â€â‚¬Ã¢â€â‚¬ Discover (Sprint 3) Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  /// Grouped, typo-tolerant search across podcasts / episodes / creators /
  /// live rooms / hashtags / categories. Returns up to [limit] per group.
  /// Each section can be paginated independently via its own offset (falls
  /// back to [offset] when null) Ã¢â‚¬â€ lazy loading per section.
  Future<DiscoverSearchResults> discoverSearch(
    String query, {
    int limit = 6,
    int offset = 0,
    int? podcastOffset,
    int? episodeOffset,
    int? creatorOffset,
    int? roomOffset,
    int? hashtagOffset,
    int? categoryOffset,
  });

  /// Backend-driven browse categories with live podcast counts.
  Future<List<DiscoverCategory>> getDiscoverCategories();

  /// Trending hashtags (aggregated from podcast / episode tags).
  Future<List<DiscoverHashtag>> getTrendingHashtags({int limit = 10});

  /// Backend-configurable featured collections (Editor Picks, Trending This
  /// Week, New Releases, Most Shared, category picks) with resolved podcasts.
  Future<List<FeaturedCollection>> getFeaturedCollections();

  /// The five discovery shelves: newest / trending / popular / editors /
  /// recommended.
  Future<DiscoverShelves> getDiscoverShelves();

  /// Combinable filtered podcast query (category, language, creator,
  /// hashtag, duration range, date range, sort) with pagination.
  Future<List<Podcast>> getFilteredPodcasts(
    DiscoverFilters filters, {
    int limit = 30,
    int offset = 0,
  });

  /// Distinct languages among published podcasts (filter options).
  Future<List<String>> getPodcastLanguages();

  // Ã¢â€â‚¬Ã¢â€â‚¬ Search history (persistent, capped at 20, backend-synced) Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  /// The signed-in user's recent searches, pinned first, then recency.
  Future<List<SearchHistoryEntry>> getSearchHistory();

  /// Records a search (dedupes, caps at 20, syncs to the backend).
  Future<void> addSearchHistory(String query);

  /// Removes a single search history entry.
  Future<void> deleteSearchHistory(String query);

  /// Clears all search history.
  Future<void> clearSearchHistory();

  /// Pins or unpins a search-history entry so it survives the cap and
  /// sorts to the top of the recent-searches row.
  Future<void> setSearchPinned(String query, {required bool pinned});

  // Ã¢â€â‚¬Ã¢â€â‚¬ Discover (Sprint 12: trending / suggestions / saved / feed) Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  /// Backend-computed trending across podcasts / episodes / creators /
  /// hashtags / categories / live rooms using rolling 7-day windows.
  Future<TrendingResults> getTrending({int limit = 10});

  /// Type-ahead suggestions while typing: recent + trending searches plus
  /// prefix-matched podcasts / creators / hashtags.
  Future<SearchSuggestionSet> getSearchSuggestions(
    String query, {
    int limit = 5,
  });

  /// Trending searches within a rolling 24h window.
  Future<List<TrendingSearch>> getTrendingSearches({int limit = 12});

  /// The signed-in user's saved searches.
  Future<List<SavedSearch>> getSavedSearches();

  /// Saves a search (upserts by query, case-insensitively deduped).
  Future<void> saveSearch(String query, {String? title});

  /// Removes a saved search by its query.
  Future<void> deleteSavedSearch(String query);

  /// Renames a saved search.
  Future<void> renameSavedSearch(int id, String title);

  /// Personalized feed served from the server-side recommendation cache.
  Future<List<Podcast>> getPersonalFeed({int limit = 12});

  // Ã¢â€â‚¬Ã¢â€â‚¬ Following Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  /// Podcasts the signed-in user follows.
  Future<List<Podcast>> getFollowingPodcasts();

  /// Whether the signed-in user follows the podcast.
  Future<bool> isFollowing(int podcastId);

  /// Toggle follow state for a podcast.
  Future<void> toggleFollow(int podcastId);

  // Ã¢â€â‚¬Ã¢â€â‚¬ Bookmarks Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  /// Podcasts the signed-in user bookmarked.
  Future<List<Podcast>> getBookmarkedPodcasts();

  /// Whether the podcast is bookmarked by the signed-in user.
  Future<bool> isBookmarked(int podcastId);

  /// Toggle bookmark state for a podcast.
  Future<void> toggleBookmark(int podcastId);

  // Ã¢â€â‚¬Ã¢â€â‚¬ Likes Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  /// Podcasts the signed-in user liked.
  Future<List<Podcast>> getLikedPodcasts();

  /// Whether the podcast is liked by the signed-in user.
  Future<bool> isLiked(int podcastId);

  /// Toggle like state for a podcast.
  Future<void> toggleLike(int podcastId);

  // Ã¢â€â‚¬Ã¢â€â‚¬ Play counts / continue listening / history Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  /// Records a play for an episode (bumps counters and updates the
  /// user's listening history / continue-listening position).
  Future<void> recordPlay(
    int episodeId, {
    Duration? position,
    Duration? duration,
  });

  /// Saves the resume position for an episode without touching play
  /// counters (used while paused / seeking so continue-listening resumes
  /// exactly where the listener left off).
  Future<void> savePosition(
    int episodeId, {
    required Duration position,
    Duration? duration,
  });

  /// Episodes still in progress (continue listening).
  Future<List<Episode>> getContinueListening();

  /// Episodes still in progress with their saved resume positions Ã¢â‚¬â€ the
  /// Home "Continue Listening" row. Hidden when empty.
  Future<List<ContinueEntry>> getContinueEntries();

  /// Full listening history (most recently played first).
  Future<List<Episode>> getHistory();

  /// Full listening history with podcast context, resume position and the
  /// last-played timestamp Ã¢â‚¬â€ the Library "History" section.
  Future<List<LibraryHistoryEntry>> getHistoryEntries();

  /// Removes one history entry (best-effort no-op when the episode was
  /// never played).
  Future<void> removeHistoryEntry(int episodeId);

  /// Clears the listener's entire listening history.
  Future<void> clearHistory();

  // Ã¢â€â‚¬Ã¢â€â‚¬ Downloads Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  /// Episodes the signed-in user downloaded.
  Future<List<Episode>> getDownloadedEpisodes();

  /// Downloaded episodes with their podcasts Ã¢â‚¬â€ the Library "Downloads"
  /// section (covers + titles render without extra lookups).
  Future<List<LibraryDownload>> getDownloadedEntries();

  /// Whether the episode is downloaded by the signed-in user.
  Future<bool> isDownloaded(int episodeId);

  /// Toggle download state for an episode.
  Future<void> toggleDownload(int episodeId);

  // Ã¢â€â‚¬Ã¢â€â‚¬ Episode engagement Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  /// Whether the episode is liked by the signed-in user.
  Future<bool> isEpisodeLiked(int episodeId);

  /// Toggle like state for an episode.
  Future<void> toggleEpisodeLike(int episodeId);

  /// Whether the episode is bookmarked by the signed-in user.
  Future<bool> isEpisodeBookmarked(int episodeId);

  /// Toggle bookmark state for an episode.
  Future<void> toggleEpisodeBookmark(int episodeId);

  // Ã¢â€â‚¬Ã¢â€â‚¬ Playback resume / recently played Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  /// Resume position for an episode (`listening_history` position), or
  /// `Duration.zero` when the user never played it.
  Future<Duration> getResumePosition(int episodeId);

  /// Recently played episodes (most recently updated first).
  Future<List<Episode>> getRecentlyPlayed();

  // Ã¢â€â‚¬Ã¢â€â‚¬ Episode statistics Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  /// Aggregated statistics for an episode (plays / likes / comments /
  /// downloads / bookmarks).
  Future<EpisodeStats?> getEpisodeStats(int episodeId);

  // Ã¢â€â‚¬Ã¢â€â‚¬ Waveform metadata Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  /// Waveform amplitude metadata for an episode, or `null` when absent.
  Future<List<double>?> getWaveform(int episodeId);

  /// Persists waveform amplitude metadata for an episode (creator only).
  Future<void> saveWaveform(int episodeId, List<double> waveform);
}

// Ã¢â€â‚¬Ã¢â€â‚¬ Supabase implementation Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

/// Supabase-backed implementation reading from the `podcasts` / `episodes`
/// tables (EF-style, PascalCase columns) and the engagement tables
/// (`podcast_follows`, `bookmarks`, `likes`, `episode_downloads`,
/// `listening_history`). Public catalog reads require no session; the
/// engagement / history / download methods act on `auth.uid()`.
class SupabasePodcastRepository implements PodcastRepository {
  SupabasePodcastRepository({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  String get _userId {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw StateError(
        'PodcastRepository engagement methods require a signed-in user.',
      );
    }
    return user.id;
  }

  static const List<String> _podcastColumns = [
    '"Id"',
    '"PublicId"',
    '"CreatorId"',
    '"Title"',
    '"Description"',
    '"Subtitle"',
    '"Category"',
    '"Language"',
    '"Country"',
    '"CoverImageUrl"',
    '"BannerImageUrl"',
    '"IsPublic"',
    '"IsVerified"',
    '"FollowersCount"',
    '"EpisodeCount"',
    '"TotalPlays"',
    '"Status"',
    '"ScheduledFor"',
    '"PublishedAt"',
    '"Tags"',
    '"IsExplicit"',
    'age_rating',
  ];

  static const List<String> _episodeColumns = [
    '"Id"',
    '"PublicId"',
    '"PodcastId"',
    '"CreatorId"',
    '"Title"',
    '"Description"',
    '"EpisodeNumber"',
    '"Duration"',
    '"AudioUrl"',
    '"ThumbnailUrl"',
    '"PublishedAt"',
    '"PlayCount"',
    '"IsPublished"',
    '"IsPremium"',
  ];

  /// Migration-verified subset of [_episodeColumns] for older environments
  /// that have not applied the standalone-episode schema migration. Losing only
  /// creator attribution beats failing the whole episode listing with a schema error.
  static const List<String> _episodeColumnsPortable = [
    '"Id"',
    '"PublicId"',
    '"PodcastId"',
    '"Title"',
    '"Description"',
    '"EpisodeNumber"',
    '"Duration"',
    '"AudioUrl"',
    '"ThumbnailUrl"',
    '"PublishedAt"',
    '"PlayCount"',
    '"IsPublished"',
    '"IsPremium"',
  ];

  // Ã¢â€â‚¬Ã¢â€â‚¬ Read: podcasts Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  Future<List<Podcast>> _fetchPodcasts({
    String? category,
    String? search,
    bool trending = false,
    int limit = 30,
    int offset = 0,
    AgeVerificationStatus? viewerAgeStatus,
  }) async {
    final ranked = trending && _client.auth.currentUser != null;
    var query = _client
        .from(ranked ? 'catalog_trending' : 'podcasts')
        .select(_podcastColumns.join(','));
    query = query.eq('Status', 'published');
    if (category != null && category != 'All') {
      query = query.eq('Category', category);
    }
    if (search != null && search.trim().isNotEmpty) {
      final q = search.trim();
      query = query.or(
        'Title.ilike.%$q%,Subtitle.ilike.%$q%,Description.ilike.%$q%',
      );
    }
    var ordered = query.order(
      ranked
          ? 'trend_score'
          : trending
          ? 'TotalPlays'
          : 'CreatedAt',
      ascending: false,
    );
    if (trending) ordered = ordered.order('PublicId', ascending: false);
    if (offset > 0) {
      ordered = ordered.range(offset, offset + limit - 1);
    } else {
      ordered = ordered.limit(limit);
    }
    final rows = await ordered;
    var podcasts = await _mapPodcastRows(rows);

    // Apply age gating filter
    if (viewerAgeStatus != null) {
      podcasts = ContentFilter().filterContent(
        allContent: podcasts,
        userStatus: viewerAgeStatus,
        getRating: (p) => p.ageRating ?? AgeRating.general,
        getExplicit: (p) => p.isExplicit,
      );
    }

    return podcasts;
  }

  Future<Map<String, dynamic>?> _podcastRowByPublicId(int publicId) async {
    final row = await _client
        .from('podcasts')
        .select(_podcastColumns.join(','))
        .eq('PublicId', publicId)
        .maybeSingle();
    return row;
  }

  /// Maps DB rows onto the UI [Podcast] model, resolving creator names /
  /// avatars from the `users` table and latest-episode durations in batched
  /// queries (no N+1).
  Future<List<Podcast>> _mapPodcastRows(List<Map<String, dynamic>> rows) async {
    if (rows.isEmpty) return const [];

    // Creator names + avatars for all rows in one query.
    final creatorIds = rows
        .map((r) => r['CreatorId'] as String)
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList();
    final creators = <String, Map<String, dynamic>>{};
    if (creatorIds.isNotEmpty) {
      // Public creator identity lives on `profiles` (public RLS); `users`
      // is owner-only, so cross-user lookups there would return nothing.
      final userRows = await _client
          .from('profiles')
          .select('id,display_name,username,avatar_url')
          .inFilter('id', creatorIds);
      for (final u in userRows) {
        creators[u['id'] as String] = u;
      }
    }

    // Latest episode duration per podcast (one query).
    final podcastIds = rows.map((r) => r['Id'] as String).toList();
    final durations = <String, int>{};
    final episodeRows = await _client
        .from('episodes')
        .select('"PodcastId","Duration","PublishedAt"')
        .inFilter('PodcastId', podcastIds)
        .order('PublishedAt', ascending: false);
    for (final e in episodeRows) {
      final pid = e['PodcastId'] as String?;
      if (pid == null || durations.containsKey(pid)) continue;
      durations[pid] = _intervalMinutes(e['Duration']);
    }

    return rows.map((row) {
      final creator = creators[row['CreatorId'] as String? ?? ''];
      final pid = row['Id'] as String;
      return Podcast(
        id: (row['PublicId'] as num).toInt(),
        title: row['Title'] as String? ?? '',
        creator: creator?['display_name'] as String? ?? 'EcoCast Creator',
        creatorAvatar: photoIdFromUrl(creator?['avatar_url'] as String? ?? ''),
        cover: photoIdFromUrl(row['CoverImageUrl'] as String? ?? ''),
        duration: _formatMinutes(durations[pid] ?? 0),
        category: row['Category'] as String? ?? '',
        plays: _formatCount((row['TotalPlays'] as num?)?.toInt() ?? 0),
        isLive: false,
        episodes: (row['EpisodeCount'] as num?)?.toInt() ?? 0,
        description: row['Description'] as String? ?? '',
        creatorId: row['CreatorId'] as String? ?? '',
        creatorUsername: creator?['username'] as String? ?? '',
        ageRating: AgeRating.values.firstWhere(
          (rating) =>
              rating.name == (row['age_rating'] as String?)?.toLowerCase(),
          orElse: () => AgeRating.general,
        ),
        isExplicit: row['IsExplicit'] as bool? ?? false,
      );
    }).toList();
  }

  // Ã¢â€â‚¬Ã¢â€â‚¬ Read: episodes Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  Future<String?> _podcastUuidByPublicId(int publicId) async {
    final row = await _client
        .from('podcasts')
        .select('"Id"')
        .eq('PublicId', publicId)
        .maybeSingle();
    return row?['Id'] as String?;
  }

  Future<String?> _episodeUuidByPublicId(int publicId) async {
    final row = await _client
        .from('episodes')
        .select('"Id"')
        .eq('PublicId', publicId)
        .maybeSingle();
    return row?['Id'] as String?;
  }

  Future<List<Episode>> _fetchEpisodes({
    String? podcastUuid,
    List<String>? episodeUuids,
  }) async {
    if (podcastUuid == null && (episodeUuids == null || episodeUuids.isEmpty)) {
      return const [];
    }
    Future<List<Map<String, dynamic>>> run(List<String> columns) async {
      var query = _client.from('episodes').select(columns.join(','));
      if (podcastUuid != null) {
        query = query
            .eq('PodcastId', podcastUuid)
            .eq('IsPublished', true)
            .eq('Status', 'published')
            .not('AudioUrl', 'is', null);
      } else {
        query = query.inFilter('Id', episodeUuids!);
      }
      final rows = await query.order('EpisodeNumber', ascending: false);
      return rows.map((row) => Map<String, dynamic>.from(row)).toList();
    }

    List<Map<String, dynamic>> rows;
    try {
      rows = await run(_episodeColumns);
    } on PostgrestException catch (e) {
      debugPrint(
        '[podcast_repository] episode select fell back to portable columns: ${e.message}',
      );
      rows = await run(_episodeColumnsPortable);
    }
    return rows.map(_episodeFromRow).toList();
  }

  Episode _episodeFromRow(Map<String, dynamic> row) => Episode(
    id: (row['PublicId'] as num?)?.toInt(),
    number: (row['EpisodeNumber'] as num?)?.toInt() ?? 0,
    title: row['Title'] as String? ?? '',
    duration: _formatMinutes(_intervalMinutes(row['Duration'])),
    date: _formatDate(dbDateTime(row['PublishedAt'])),
    plays: _formatCount((row['PlayCount'] as num?)?.toInt() ?? 0),
    audioUrl: row['AudioUrl'] as String?,
    durationSeconds: _intervalSeconds(row['Duration']),
    isPremium: row['IsPremium'] as bool? ?? false,
    description: row['Description'] as String?,
    artworkUrl: row['ThumbnailUrl'] as String?,
  );

  Podcast _standalonePodcast(Episode episode) => Podcast(
    id: 0,
    title: 'Standalone episode',
    creator: 'Creator',
    creatorAvatar: '',
    cover: episode.artworkUrl ?? '',
    duration: episode.duration,
    category: 'Episode',
    plays: episode.plays,
    isLive: false,
    episodes: 1,
    description: episode.description ?? '',
  );

  // Ã¢â€â‚¬Ã¢â€â‚¬ Interface: read Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  @override
  Future<List<Podcast>> getPodcasts() => _fetchPodcasts();

  @override
  Future<List<Podcast>> getPodcastsWithAgeGate(
    AgeVerificationStatus viewerAgeStatus,
  ) => _fetchPodcasts(viewerAgeStatus: viewerAgeStatus);

  @override
  Future<List<Podcast>> getPodcastsForCreator(String creatorUserId) async {
    final rows = await _client
        .from('podcasts')
        .select(_podcastColumns.join(','))
        .eq('CreatorId', creatorUserId)
        .eq('Status', 'published')
        .order('TotalPlays', ascending: false);
    return _mapPodcastRows(rows);
  }

  @override
  Future<Podcast> getPodcast(int id) async {
    final row = await _podcastRowByPublicId(id);
    if (row == null) {
      throw StateError('Podcast $id not found.');
    }
    final list = await _mapPodcastRows([row]);
    return list.first;
  }

  @override
  Future<List<Episode>> getEpisodes(int podcastId) async {
    final uuid = await _podcastUuidByPublicId(podcastId);
    return _fetchEpisodes(podcastUuid: uuid);
  }

  @override
  Future<List<Podcast>> getPodcastsByCategory(String category) =>
      _fetchPodcasts(category: category);

  @override
  Future<List<Podcast>> getPodcastsByCategoryWithAgeGate(
    String category,
    AgeVerificationStatus viewerAgeStatus,
  ) => _fetchPodcasts(category: category, viewerAgeStatus: viewerAgeStatus);

  @override
  Future<List<Podcast>> getTrendingPodcasts({int limit = 10, int offset = 0}) =>
      _fetchPodcasts(trending: true, limit: limit, offset: offset);

  @override
  Future<List<Podcast>> getTrendingPodcastsWithAgeGate({
    int limit = 10,
    int offset = 0,
    required AgeVerificationStatus viewerAgeStatus,
  }) => _fetchPodcasts(
    trending: true,
    limit: limit,
    offset: offset,
    viewerAgeStatus: viewerAgeStatus,
  );

  @override
  Future<List<HeroItem>> getHeroItems() async {
    final top = await _fetchPodcasts(trending: true, limit: 4);
    if (top.isEmpty) return const [];
    const badges = ['Trending', 'LIVE', 'Featured', 'LIVE'];
    const badgeColors = [
      AppColors.indigo,
      AppColors.coral,
      AppColors.eco,
      AppColors.coral,
    ];
    const gradients = [
      (AppColors.indigo, Color(0xFF140A3C)),
      (AppColors.eco, Color(0xFF1A1208)),
      (AppColors.coral, Color(0xFF280A00)),
      (AppColors.purple, Color(0xFF140A2E)),
    ];
    return List.generate(top.length, (i) {
      final p = top[i];
      final g = gradients[i % gradients.length];
      return HeroItem(
        id: p.id,
        title: p.title,
        creatorId: p.creatorId,
        subtitle: p.creator,
        cover: p.cover,
        badge: badges[i % badges.length],
        badgeColor: badgeColors[i % badgeColors.length],
        gradientFrom: g.$1,
        gradientTo: g.$2,
      );
    });
  }

  @override
  Future<List<HeroItem>> getHeroItemsWithAgeGate(
    AgeVerificationStatus viewerAgeStatus,
  ) async {
    final top = await _fetchPodcasts(
      trending: true,
      limit: 4,
      viewerAgeStatus: viewerAgeStatus,
    );
    if (top.isEmpty) return const [];
    const badges = ['Trending', 'LIVE', 'Featured', 'LIVE'];
    const badgeColors = [
      AppColors.indigo,
      AppColors.coral,
      AppColors.eco,
      AppColors.coral,
    ];
    const gradients = [
      (AppColors.indigo, Color(0xFF140A3C)),
      (AppColors.eco, Color(0xFF1A1208)),
      (AppColors.coral, Color(0xFF280A00)),
      (AppColors.purple, Color(0xFF140A2E)),
    ];
    return List.generate(top.length, (i) {
      final p = top[i];
      final g = gradients[i % gradients.length];
      return HeroItem(
        id: p.id,
        title: p.title,
        creatorId: p.creatorId,
        subtitle: p.creator,
        cover: p.cover,
        badge: badges[i % badges.length],
        badgeColor: badgeColors[i % badgeColors.length],
        gradientFrom: g.$1,
        gradientTo: g.$2,
      );
    });
  }

  @override
  Future<List<HomeCategory>> getCategories() async => const [
    HomeCategory(
      label: 'Technology',
      icon: AppIcon(Icons.laptop_mac_rounded),
      color: AppColors.indigo,
    ),
    HomeCategory(
      label: 'Health',
      icon: AppIcon(Icons.self_improvement_rounded),
      color: AppColors.eco,
    ),
    HomeCategory(
      label: 'Business',
      icon: AppIcon(Icons.show_chart_rounded),
      color: AppColors.amber,
    ),
    HomeCategory(
      label: 'Comedy',
      icon: AppIcon(Icons.sentiment_very_satisfied_rounded),
      color: AppColors.coral,
    ),
    HomeCategory(
      label: 'Science',
      icon: AppIcon(Icons.science_rounded),
      color: AppColors.purple,
    ),
    HomeCategory(
      label: 'Finance',
      icon: AppIcon(Icons.attach_money_rounded),
      color: AppColors.emerald,
    ),
  ];

  // Ã¢â€â‚¬Ã¢â€â‚¬ Interface: home dashboard Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  @override
  Future<List<Creator>> getPopularCreators() async {
    try {
      final rows = await _client.rpc(
        'get_popular_creators',
        params: {'p_limit': 12},
      );
      if (rows is List && rows.isNotEmpty) {
        return rows.map((r) {
          final row = Map<String, dynamic>.from(r as Map);
          return Creator(
            userId: row['user_id'] as String? ?? '',
            id: 0,
            name: row['full_name'] as String? ?? 'Creator',
            handle: '@${row['username'] as String? ?? 'creator'}',
            avatar: photoIdFromUrl(row['avatar_url'] as String? ?? ''),
            followers: _formatCount((row['followers'] as num?)?.toInt() ?? 0),
            category: '',
            verified: row['is_verified'] as bool? ?? false,
            podcasts: (row['podcast_count'] as num?)?.toInt() ?? 0,
          );
        }).toList();
      }
    } catch (_) {
      // RPC not applied yet Ã¢â‚¬â€ fall back to the client-side ranking below.
    }
    return _popularCreatorsFallback();
  }

  /// Client-side ranking used when the `get_popular_creators` RPC is not
  /// deployed yet: aggregates published podcasts per creator (plays +
  /// followers), then orders by followers then plays.
  Future<List<Creator>> _popularCreatorsFallback() async {
    final rows = await _client
        .from('podcasts')
        .select('"CreatorId","TotalPlays"')
        .eq('Status', 'published');
    if (rows.isEmpty) return const [];

    final playsByCreator = <String, int>{};
    for (final row in rows) {
      final creatorId = row['CreatorId'] as String?;
      if (creatorId == null) continue;
      playsByCreator.update(
        creatorId,
        (value) => value + ((row['TotalPlays'] as num?)?.toInt() ?? 0),
        ifAbsent: () => (row['TotalPlays'] as num?)?.toInt() ?? 0,
      );
    }
    if (playsByCreator.isEmpty) return const [];

    final candidateIds = playsByCreator.keys.take(100).toList();
    final profileRows = await _client
        .from('profiles')
        .select('id,display_name,username,avatar_url')
        .inFilter('id', candidateIds);
    final byId = {
      for (final profile in profileRows) profile['id'] as String: profile,
    };

    // The canonical account follow graph is user_follows. Podcast FollowersCount
    // is a legacy content metric and must never be shown as creator followers.
    final followRows = await _client
        .from('user_follows')
        .select('following_id')
        .inFilter('following_id', candidateIds);
    final followersByCreator = <String, int>{};
    for (final follow in followRows) {
      final creatorId = follow['following_id'] as String?;
      if (creatorId != null) {
        followersByCreator.update(
          creatorId,
          (count) => count + 1,
          ifAbsent: () => 1,
        );
      }
    }

    final rankedIds = byId.keys.toList()
      ..sort((a, b) {
        final followerOrder = (followersByCreator[b] ?? 0).compareTo(
          followersByCreator[a] ?? 0,
        );
        if (followerOrder != 0) return followerOrder;
        return (playsByCreator[b] ?? 0).compareTo(playsByCreator[a] ?? 0);
      });

    return [
      for (final id in rankedIds.take(12))
        Creator(
          userId: id,
          id: 0,
          name: byId[id]!['display_name'] as String? ?? 'Creator',
          handle: '@${byId[id]!['username'] as String? ?? 'creator'}',
          avatar: photoIdFromUrl(byId[id]!['avatar_url'] as String? ?? ''),
          followers: _formatCount(followersByCreator[id] ?? 0),
          category: '',
          verified: false,
          podcasts: 0,
        ),
    ];
  }

  @override
  Future<List<Podcast>> getRecommendedPodcasts() async {
    try {
      final rows = await _client.rpc(
        'get_recommendations',
        params: {'p_limit': 12},
      );
      if (rows is List && rows.isNotEmpty) {
        return await _mapPodcastRows(rows.cast<Map<String, dynamic>>());
      }
    } catch (_) {
      // RPC not applied yet Ã¢â‚¬â€ fall back to trending below.
    }
    // New listener / RPC missing: trending is the sensible default feed.
    return await getTrendingPodcasts(limit: 12);
  }

  /// Fetch one published episode for Creator Studio's play button. Unlike a
  /// latest-N feed, this works even when the creator's episode is older than
  /// the most recent public Discover shelf.
  Future<NewEpisodeEntry?> getPublishedEpisodeForPlayback(int publicId) async {
    final row = await _client
        .from('episodes')
        .select(_episodeColumns.join(','))
        .eq('PublicId', publicId)
        .eq('IsPublished', true)
        .eq('Status', 'published')
        .maybeSingle();
    if (row == null) return null;

    final episode = _episodeFromRow(row);
    if (episode.audioUrl == null || episode.audioUrl!.isEmpty) return null;
    final podcastUuid = row['PodcastId'] as String?;

    if (podcastUuid != null) {
      final podcastRow = await _client
          .from('podcasts')
          .select(_podcastColumns.join(','))
          .eq('Id', podcastUuid)
          .maybeSingle();
      if (podcastRow == null) return null;
      final podcasts = await _mapPodcastRows([podcastRow]);
      if (podcasts.isEmpty) return null;
      return NewEpisodeEntry(episode: episode, podcast: podcasts.first);
    }

    Map<String, dynamic>? creator;
    final creatorId = row['CreatorId'] as String?;
    if (creatorId != null) {
      try {
        creator = await _client
            .from('profiles')
            .select('id,display_name,username,avatar_url')
            .eq('id', creatorId)
            .maybeSingle();
      } catch (_) {
        // Public audio is playable even if profile metadata is unavailable.
      }
    }
    return NewEpisodeEntry(
      episode: episode,
      podcast: Podcast(
        id: 0,
        title: 'Standalone episode',
        creator: creator?['display_name'] as String? ?? 'EcoCast Creator',
        creatorAvatar: photoIdFromUrl(creator?['avatar_url'] as String? ?? ''),
        cover: episode.artworkUrl ?? '',
        duration: episode.duration,
        category: 'Episode',
        plays: episode.plays,
        isLive: false,
        episodes: 1,
        description: episode.description ?? '',
        creatorId: row['CreatorId'] as String? ?? '',
        creatorUsername: creator?['username'] as String? ?? '',
      ),
    );
  }

  @override
  Future<List<NewEpisodeEntry>> getNewEpisodes({int limit = 10}) async {
    if (limit <= 0) return const [];

    final entries = <({Map<String, dynamic> row, Podcast podcast})>[];

    // Discover's New Episodes shelf is a public discovery feed, not a
    // followed-only feed. Join public shows at query time so new recordings
    // surface even when the listener does not follow their show.
    final linkedRows = await _client
        .from('episodes')
        .select(
          '${_episodeColumns.join(',')},'
          'podcasts!inner(${_podcastColumns.join(',')})',
        )
        .eq('IsPublished', true)
        .eq('Status', 'published')
        .eq('IsPremium', false)
        .not('AudioUrl', 'is', null)
        .eq('podcasts.Status', 'published')
        .eq('podcasts.IsPublic', true)
        .order('PublishedAt', ascending: false)
        .limit(limit);

    final normalizedLinkedRows = linkedRows
        .map((row) => Map<String, dynamic>.from(row))
        .toList();
    final nestedPodcastRows = normalizedLinkedRows
        .map((row) => row['podcasts'])
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList();
    final mappedPodcasts = await _mapPodcastRows(nestedPodcastRows);
    final podcastsByUuid = <String, Podcast>{};
    for (
      var i = 0;
      i < nestedPodcastRows.length && i < mappedPodcasts.length;
      i++
    ) {
      final id = nestedPodcastRows[i]['Id'] as String?;
      if (id != null) podcastsByUuid[id] = mappedPodcasts[i];
    }

    for (final rawRow in normalizedLinkedRows) {
      final row = Map<String, dynamic>.from(rawRow);
      final nested = row['podcasts'];
      if (nested is! Map) continue;
      final podcastId = nested['Id'] as String?;
      if (podcastId == null) continue;
      final podcast = podcastsByUuid[podcastId];
      if (podcast == null) continue;
      row.remove('podcasts');
      entries.add((row: row, podcast: podcast));
    }

    // Standalone episodes have no parent podcast, but are still public
    // discoverable audio and must appear in the same latest-episodes shelf.
    final standaloneRows = await _client
        .from('episodes')
        .select(_episodeColumns.join(','))
        .isFilter('PodcastId', null)
        .eq('IsPublished', true)
        .eq('Status', 'published')
        .eq('IsPremium', false)
        .not('AudioUrl', 'is', null)
        .order('PublishedAt', ascending: false)
        .limit(limit);
    final creatorIds = standaloneRows
        .map((row) => row['CreatorId'] as String?)
        .whereType<String>()
        .toSet()
        .toList();
    final creators = <String, Map<String, dynamic>>{};
    if (creatorIds.isNotEmpty) {
      try {
        final creatorRows = await _client
            .from('profiles')
            .select('id,display_name,username,avatar_url')
            .inFilter('id', creatorIds);
        for (final row in creatorRows) {
          creators[row['id'] as String] = row;
        }
      } catch (_) {
        // Profile metadata is optional. Anonymous users can browse published
        // standalone audio even when profiles are not publicly selectable.
      }
    }

    for (final row in standaloneRows) {
      final episode = _episodeFromRow(Map<String, dynamic>.from(row));
      final creator = creators[row['CreatorId'] as String? ?? ''];
      entries.add((
        row: Map<String, dynamic>.from(row),
        podcast: Podcast(
          id: 0,
          title: 'Standalone episode',
          creator: creator?['display_name'] as String? ?? 'EcoCast Creator',
          creatorAvatar: photoIdFromUrl(
            creator?['avatar_url'] as String? ?? '',
          ),
          cover: episode.artworkUrl ?? '',
          duration: episode.duration,
          category: 'Episode',
          plays: episode.plays,
          isLive: false,
          episodes: 1,
          description: episode.description ?? '',
          creatorId: row['CreatorId'] as String? ?? '',
          creatorUsername: creator?['username'] as String? ?? '',
        ),
      ));
    }

    DateTime publishedAt(Map<String, dynamic> row) {
      final value = row['PublishedAt'];
      if (value is DateTime) return value;
      return DateTime.tryParse(value as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0);
    }

    entries.sort((a, b) => publishedAt(b.row).compareTo(publishedAt(a.row)));
    return entries
        .take(limit)
        .map(
          (entry) => NewEpisodeEntry(
            episode: _episodeFromRow(entry.row),
            podcast: entry.podcast,
          ),
        )
        .toList();
  }

  @override
  Future<List<ContinueEntry>> getContinueEntries() async {
    final uid = _userId;
    final rows = await _client
        .from('listening_history')
        .select('episode_id,position_seconds,duration_seconds')
        .eq('user_id', uid)
        .gt('progress', 0)
        .lt('progress', 1)
        .order('updated_at', ascending: false)
        .limit(20);
    if (rows.isEmpty) return const [];

    final episodeIds = rows
        .map((r) => r['episode_id'] as String?)
        .whereType<String>()
        .toList();
    if (episodeIds.isEmpty) return const [];
    final episodeRows = await _client
        .from('episodes')
        .select(_episodeColumns.join(','))
        .inFilter('Id', episodeIds);
    final byUuid = {for (final r in episodeRows) r['Id'] as String: r};

    // Resolve each episode's podcast in one batched query so the Home row
    // can resume playback directly.
    final podcastUuids = episodeRows
        .map((r) => r['PodcastId'] as String?)
        .whereType<String>()
        .toSet()
        .toList();
    final podcastsByUuid = <String, Podcast>{};
    if (podcastUuids.isNotEmpty) {
      final podcastRows = await _client
          .from('podcasts')
          .select(_podcastColumns.join(','))
          .inFilter('Id', podcastUuids);
      final mapped = await _mapPodcastRows(podcastRows);
      for (var i = 0; i < podcastRows.length && i < mapped.length; i++) {
        podcastsByUuid[podcastRows[i]['Id'] as String] = mapped[i];
      }
    }

    final result = <ContinueEntry>[];
    for (final row in rows) {
      final eid = row['episode_id'] as String?;
      final episodeRow = eid == null ? null : byUuid[eid];
      if (episodeRow == null) continue;
      final episode = _episodeFromRow(episodeRow);
      if (episode.id == null) continue;
      final podcastUuid = episodeRow['PodcastId'] as String?;
      result.add(
        ContinueEntry(
          episode: episode,
          position: Duration(
            seconds: (row['position_seconds'] as num?)?.toInt() ?? 0,
          ),
          duration: Duration(
            seconds: (row['duration_seconds'] as num?)?.toInt() ?? 0,
          ),
          podcast: podcastUuid == null
              ? _standalonePodcast(episode)
              : podcastsByUuid[podcastUuid],
        ),
      );
    }
    return result;
  }

  // Ã¢â€â‚¬Ã¢â€â‚¬ Interface: search Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  @override
  Future<List<Podcast>> searchPodcasts(String query) =>
      _fetchPodcasts(search: query);

  @override
  Future<List<Podcast>> searchPodcastsWithAgeGate(
    String query,
    AgeVerificationStatus viewerAgeStatus,
  ) => _fetchPodcasts(search: query, viewerAgeStatus: viewerAgeStatus);

  // Ã¢â€â‚¬Ã¢â€â‚¬ Interface: discover (Sprint 3) Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  /// Maps a creator search row (`discover_search` / `get_popular_creators`)
  /// onto the UI [Creator] model.
  Creator _creatorFromRow(Map<String, dynamic> row) => Creator(
    userId: row['user_id'] as String? ?? '',
    id: 0,
    name: row['full_name'] as String? ?? 'Creator',
    handle: '@${row['username'] as String? ?? 'creator'}',
    avatar: photoIdFromUrl(row['avatar_url'] as String? ?? ''),
    followers: _formatCount((row['followers'] as num?)?.toInt() ?? 0),
    category: '',
    verified: row['is_verified'] as bool? ?? false,
    podcasts: 0,
  );

  @override
  Future<DiscoverSearchResults> discoverSearch(
    String query, {
    int limit = 6,
    int offset = 0,
    int? podcastOffset,
    int? episodeOffset,
    int? creatorOffset,
    int? roomOffset,
    int? hashtagOffset,
    int? categoryOffset,
  }) async {
    final result = await _client.rpc(
      'discover_search',
      params: {
        'p_query': query,
        'p_limit': limit,
        'p_offset': offset,
        'p_podcast_offset': podcastOffset,
        'p_episode_offset': episodeOffset,
        'p_creator_offset': creatorOffset,
        'p_room_offset': roomOffset,
        'p_hashtag_offset': hashtagOffset,
        'p_category_offset': categoryOffset,
      },
    );
    final map = result is Map
        ? Map<String, dynamic>.from(result)
        : <String, dynamic>{};
    if (map.isEmpty) return const DiscoverSearchResults();

    List<Map<String, dynamic>> list(String key) =>
        ((map[key] as List?) ?? const [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();

    final podcasts = await _mapPodcastRows(list('podcasts'));
    final creators = list('creators').map(_creatorFromRow).toList();
    final hashtags = list('hashtags').map(DiscoverHashtag.fromJson).toList();
    final categories = list('categories')
        .map(DiscoverCategory.fromJson)
        .toList();
    final episodes = list('episodes').map(EpisodeHit.fromJson).toList();
    final standaloneResult = await _client.rpc(
      'get_standalone_episodes',
      params: {
        'p_query': query,
        'p_limit': limit,
        'p_offset': episodeOffset ?? offset,
      },
    );
    if (standaloneResult is List) {
      episodes.addAll(
        standaloneResult.whereType<Map>().map(
          (row) => EpisodeHit.fromJson(Map<String, dynamic>.from(row)),
        ),
      );
    }
    final liveRooms = list('live_rooms')
        .map(DiscoverLiveRoom.fromJson)
        .toList();
    // Resolve authors from published content in batches. Never match on a display name.
    Future<void> enrich(
      String table,
      String owner,
      List<int> ids,
      void Function(Map<int, String>) apply,
    ) async {
      if (ids.isEmpty) return;
      try {
        final rows = await _client
            .from(table)
            .select('PublicId,$owner')
            .inFilter('PublicId', ids);
        apply({
          for (final row in rows)
            row['PublicId'] as int: row[owner] as String? ?? '',
        });
      } catch (_) {
        /* Keep search usable without badges when a lookup fails. */
      }
    }

    await Future.wait([
      enrich(
        'live_audio_rooms',
        'HostCreatorId',
        liveRooms.map((r) => r.id).toList(),
        (owners) {
          for (var i = 0; i < liveRooms.length; i++) {
            final r = liveRooms[i];
            liveRooms[i] = DiscoverLiveRoom.fromJson({
              ...r.toJson(),
              'host_id': owners[r.id],
            });
          }
        },
      ),
      enrich(
        'episodes',
        'CreatorId',
        episodes
            .where((e) => e.podcastId == 0)
            .map((e) => e.episodeId)
            .toList(),
        (owners) {
          for (var i = 0; i < episodes.length; i++) {
            final e = episodes[i];
            if (e.podcastId == 0)
              episodes[i] = EpisodeHit.fromJson({
                ...e.toJson(),
                'creator_id': owners[e.episodeId],
              });
          }
        },
      ),
    ]);

    return DiscoverSearchResults(
      podcasts: podcasts,
      episodes: episodes,
      creators: creators,
      liveRooms: liveRooms,
      hashtags: hashtags,
      categories: categories,
    );
  }

  @override
  Future<List<DiscoverCategory>> getDiscoverCategories() async {
    final result = await _client.rpc('get_categories_with_counts');
    if (result is! List) return const [];
    return result
        .map(
          (e) => DiscoverCategory.fromJson(Map<String, dynamic>.from(e as Map)),
        )
        .toList();
  }

  @override
  Future<List<DiscoverHashtag>> getTrendingHashtags({int limit = 10}) async {
    final result = await _client.rpc(
      'get_trending_hashtags',
      params: {'p_limit': limit},
    );
    if (result is! List) return const [];
    return result
        .map(
          (e) => DiscoverHashtag.fromJson(Map<String, dynamic>.from(e as Map)),
        )
        .toList();
  }

  @override
  Future<List<FeaturedCollection>> getFeaturedCollections() async {
    final result = await _client.rpc('get_featured_collections');
    if (result is! List) return const [];
    final collections = <FeaturedCollection>[];
    for (final raw in result) {
      final map = Map<String, dynamic>.from(raw as Map);
      final collection = FeaturedCollection.fromJson(map);
      final rows = ((map['podcasts'] as List?) ?? const [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      collections.add(
        FeaturedCollection(
          slug: collection.slug,
          title: collection.title,
          description: collection.description,
          accentHex: collection.accentHex,
          coverUrl: collection.coverUrl,
          collectionType: collection.collectionType,
          category: collection.category,
          podcasts: await _mapPodcastRows(rows),
        ),
      );
    }
    return collections;
  }

  @override
  Future<DiscoverShelves> getDiscoverShelves() async {
    final result = await _client.rpc('get_discover_shelves');
    if (result is! Map) return const DiscoverShelves();
    final map = Map<String, dynamic>.from(result);
    Future<List<Podcast>> shelf(String key) async {
      final rows = ((map[key] as List?) ?? const [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      return _mapPodcastRows(rows);
    }

    return DiscoverShelves(
      newest: await shelf('newest'),
      trending: await shelf('trending'),
      popular: await shelf('popular'),
      charts: await shelf('charts'),
      editors: await shelf('editors'),
      recommended: await shelf('recommended'),
    );
  }

  @override
  Future<List<Podcast>> getFilteredPodcasts(
    DiscoverFilters filters, {
    int limit = 30,
    int offset = 0,
  }) async {
    final result = await _client.rpc(
      'get_filtered_podcasts',
      params: filters.toRpcParams(limit: limit, offset: offset),
    );
    if (result is! List) return const [];
    return _mapPodcastRows(
      result.map((e) => Map<String, dynamic>.from(e as Map)).toList(),
    );
  }

  @override
  Future<List<String>> getPodcastLanguages() async {
    final result = await _client.rpc('get_podcast_languages');
    if (result is! List) return const [];
    return result
        .map((e) => (e as Map)['language'] as String? ?? '')
        .where((l) => l.isNotEmpty)
        .toList();
  }

  // Ã¢â€â‚¬Ã¢â€â‚¬ Interface: search history Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  @override
  Future<List<SearchHistoryEntry>> getSearchHistory() async {
    final result = await _client.rpc('get_search_history');
    if (result is! List) return const [];
    return result
        .map((e) => SearchHistoryEntry.fromJson(e as Map<String, dynamic>))
        .where((entry) => entry.query.isNotEmpty)
        .toList();
  }

  @override
  Future<void> setSearchPinned(String query, {required bool pinned}) async {
    await _client.rpc(
      'set_search_pinned',
      params: {'p_query': query, 'p_pinned': pinned},
    );
  }

  @override
  Future<void> addSearchHistory(String query) async {
    // record_search also bumps the rolling search_trends window.
    await _client.rpc('record_search', params: {'p_query': query});
  }

  @override
  Future<void> deleteSearchHistory(String query) async {
    await _client.rpc('delete_search_history', params: {'p_query': query});
  }

  @override
  Future<void> clearSearchHistory() async {
    await _client.rpc('clear_search_history');
  }

  // Ã¢â€â‚¬Ã¢â€â‚¬ Interface: discover (Sprint 12) Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  @override
  Future<TrendingResults> getTrending({int limit = 10}) async {
    final result = await _client.rpc(
      'get_trending',
      params: {'p_limit': limit},
    );
    final map = result is Map
        ? Map<String, dynamic>.from(result)
        : <String, dynamic>{};
    if (map.isEmpty) return const TrendingResults();

    List<Map<String, dynamic>> list(String key) =>
        ((map[key] as List?) ?? const [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();

    final episodes = list('episodes').map(EpisodeHit.fromJson).toList();
    final standaloneResult = await _client.rpc(
      'get_standalone_episodes',
      params: {'p_query': null, 'p_limit': limit, 'p_offset': 0},
    );
    if (standaloneResult is List) {
      episodes.addAll(
        standaloneResult.whereType<Map>().map(
          (row) => EpisodeHit.fromJson(Map<String, dynamic>.from(row)),
        ),
      );
    }

    return TrendingResults(
      podcasts: await _mapPodcastRows(list('podcasts')),
      episodes: episodes,
      creators: list('creators').map(_creatorFromRow).toList(),
      hashtags: list('hashtags').map(DiscoverHashtag.fromJson).toList(),
      categories: list('categories')
          .map(
            (e) => DiscoverCategory.fromJson(<String, dynamic>{
              ...e,
              'podcast_count': e['plays_7d'],
            }),
          )
          .toList(),
      liveRooms: list('live_rooms').map(DiscoverLiveRoom.fromJson).toList(),
    );
  }

  @override
  Future<SearchSuggestionSet> getSearchSuggestions(
    String query, {
    int limit = 5,
  }) async {
    final result = await _client.rpc(
      'get_search_suggestions',
      params: {'p_query': query, 'p_limit': limit},
    );
    if (result is! Map) return const SearchSuggestionSet();
    return SearchSuggestionSet.fromJson(Map<String, dynamic>.from(result));
  }

  @override
  Future<List<TrendingSearch>> getTrendingSearches({int limit = 12}) async {
    final result = await _client.rpc(
      'get_trending_searches',
      params: {'p_limit': limit},
    );
    if (result is! List) return const [];
    return result
        .map(
          (e) => TrendingSearch.fromJson(Map<String, dynamic>.from(e as Map)),
        )
        .toList();
  }

  @override
  Future<List<SavedSearch>> getSavedSearches() async {
    final result = await _client.rpc('get_saved_searches');
    if (result is! List) return const [];
    return result
        .map((e) => SavedSearch.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  @override
  Future<void> saveSearch(String query, {String? title}) async {
    await _client.rpc(
      'save_search',
      params: {'p_query': query, 'p_title': title},
    );
  }

  @override
  Future<void> deleteSavedSearch(String query) async {
    await _client.rpc('delete_saved_search', params: {'p_query': query});
  }

  @override
  Future<void> renameSavedSearch(int id, String title) async {
    await _client.rpc(
      'rename_saved_search',
      params: {'p_id': id, 'p_title': title},
    );
  }

  @override
  Future<List<Podcast>> getPersonalFeed({int limit = 12}) async {
    final result = await _client.rpc(
      'get_personal_feed',
      params: {'p_limit': limit, 'p_force': false},
    );
    if (result is! List) return const [];
    return _mapPodcastRows(
      result.map((e) => Map<String, dynamic>.from(e as Map)).toList(),
    );
  }

  // Ã¢â€â‚¬Ã¢â€â‚¬ Interface: following Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  @override
  Future<List<Podcast>> getFollowingPodcasts() =>
      _podcastsForEngagement('podcast_follows');

  @override
  Future<bool> isFollowing(int podcastId) =>
      _engagementExists('podcast_follows', podcastId);

  @override
  Future<void> toggleFollow(int podcastId) =>
      _toggleEngagement('podcast_follows', podcastId);

  // Ã¢â€â‚¬Ã¢â€â‚¬ Interface: bookmarks Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  @override
  Future<List<Podcast>> getBookmarkedPodcasts() =>
      _podcastsForEngagement('bookmarks', contentType: 'podcast');

  @override
  Future<bool> isBookmarked(int podcastId) =>
      _engagementExists('bookmarks', podcastId, contentType: 'podcast');

  @override
  Future<void> toggleBookmark(int podcastId) =>
      _toggleEngagement('bookmarks', podcastId, contentType: 'podcast');

  // Ã¢â€â‚¬Ã¢â€â‚¬ Interface: likes Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  @override
  Future<List<Podcast>> getLikedPodcasts() =>
      _podcastsForEngagement('likes', contentType: 'podcast');

  @override
  Future<bool> isLiked(int podcastId) =>
      _engagementExists('likes', podcastId, contentType: 'podcast');

  @override
  Future<void> toggleLike(int podcastId) =>
      _toggleEngagement('likes', podcastId, contentType: 'podcast');

  // Ã¢â€â‚¬Ã¢â€â‚¬ Engagement helpers Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  Future<List<Podcast>> _podcastsForEngagement(
    String table, {
    String? contentType,
  }) async {
    final uid = _userId;
    // podcast_follows stores `podcast_id`; bookmarks/likes store
    // `content_id` Ã¢â‚¬â€ select only the column that exists on the table.
    final column = contentType == null ? 'podcast_id' : 'content_id';
    var query = _client.from(table).select(column).eq('user_id', uid);
    if (contentType != null) {
      query = query.eq('content_type', contentType);
    }
    final rows = await query;
    final podcastIds = rows
        .map((r) => r[column] as String?)
        .whereType<String>()
        .toList();
    if (podcastIds.isEmpty) return const [];
    final podcastRows = await _client
        .from('podcasts')
        .select(_podcastColumns.join(','))
        .inFilter('Id', podcastIds);
    return _mapPodcastRows(podcastRows);
  }

  Future<bool> _engagementExists(
    String table,
    int podcastId, {
    String? contentType,
  }) async {
    final uuid = await _podcastUuidByPublicId(podcastId);
    if (uuid == null) return false;
    final uid = _userId;
    // podcast_follows has a composite PK (no `id`); bookmarks/likes have `id`.
    final column = contentType == null ? 'podcast_id' : 'id';
    var query = _client.from(table).select(column).eq('user_id', uid);
    if (contentType != null) {
      query = query.eq('content_type', contentType).eq('content_id', uuid);
    } else {
      query = query.eq('podcast_id', uuid);
    }
    final res = await query.limit(1);
    return res.isNotEmpty;
  }

  Future<void> _toggleEngagement(
    String table,
    int podcastId, {
    String? contentType,
  }) async {
    final uuid = await _podcastUuidByPublicId(podcastId);
    if (uuid == null) return;
    final uid = _userId;

    if (contentType == null) {
      // podcast_follows: composite PK (user_id, podcast_id).
      final existing = await _client
          .from(table)
          .select('podcast_id')
          .eq('user_id', uid)
          .eq('podcast_id', uuid)
          .maybeSingle();
      if (existing != null) {
        await _client
            .from(table)
            .delete()
            .eq('user_id', uid)
            .eq('podcast_id', uuid);
      } else {
        await _client.from(table).insert({'user_id': uid, 'podcast_id': uuid});
      }
      return;
    }

    // bookmarks / likes: unique (user_id, content_type, content_id).
    final existing = await _client
        .from(table)
        .select('id')
        .eq('user_id', uid)
        .eq('content_type', contentType)
        .eq('content_id', uuid)
        .maybeSingle();
    if (existing != null) {
      await _client
          .from(table)
          .delete()
          .eq('user_id', uid)
          .eq('content_type', contentType)
          .eq('content_id', uuid);
    } else {
      await _client.from(table).insert({
        'user_id': uid,
        'content_type': contentType,
        'content_id': uuid,
      });
    }
  }

  // Ã¢â€â‚¬Ã¢â€â‚¬ Interface: play counts / continue listening / history Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  @override
  Future<void> recordPlay(
    int episodeId, {
    Duration? position,
    Duration? duration,
  }) async {
    final uuid = await _episodeUuidByPublicId(episodeId);
    if (uuid == null) return;
    await _client.rpc(
      'record_play',
      params: {
        'p_episode_id': uuid,
        'p_position_seconds': position?.inSeconds ?? 0,
        'p_duration_seconds': duration?.inSeconds ?? 0,
      },
    );
  }

  @override
  Future<void> savePosition(
    int episodeId, {
    required Duration position,
    Duration? duration,
  }) async {
    final episodeUuid = await _episodeUuidByPublicId(episodeId);
    if (episodeUuid == null) return;
    final row = await _client
        .from('episodes')
        .select('"PodcastId"')
        .eq('Id', episodeUuid)
        .maybeSingle();
    final podcastUuid = row?['PodcastId'] as String?;
    final durationSeconds = duration?.inSeconds ?? 0;
    await _client.from('listening_history').upsert({
      'user_id': _userId,
      'episode_id': episodeUuid,
      'podcast_id': podcastUuid,
      'position_seconds': position.inSeconds,
      'duration_seconds': durationSeconds,
      'progress': durationSeconds > 0
          ? (position.inSeconds / durationSeconds).clamp(0.0, 1.0)
          : 0,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }, onConflict: 'user_id,episode_id');
  }

  @override
  Future<List<Episode>> getContinueListening() =>
      _historyEpisodes(inProgressOnly: true);

  @override
  Future<List<Episode>> getHistory() => _historyEpisodes();

  Future<List<Episode>> _historyEpisodes({bool inProgressOnly = false}) async {
    final uid = _userId;
    var query = _client
        .from('listening_history')
        .select('episode_id')
        .eq('user_id', uid);
    if (inProgressOnly) {
      query = query.gt('progress', 0).lt('progress', 1);
    }
    final rows = await query.order('updated_at', ascending: false);
    final episodeIds = rows
        .map((r) => r['episode_id'] as String?)
        .whereType<String>()
        .toList();
    return _fetchEpisodes(episodeUuids: episodeIds);
  }

  @override
  Future<List<LibraryHistoryEntry>> getHistoryEntries() async {
    final uid = _userId;
    final rows = await _client
        .from('listening_history')
        .select(
          'episode_id,podcast_id,position_seconds,duration_seconds,updated_at',
        )
        .eq('user_id', uid)
        .order('updated_at', ascending: false)
        .limit(100);
    if (rows.isEmpty) return const [];

    final episodeIds = rows
        .map((r) => r['episode_id'] as String?)
        .whereType<String>()
        .toList();
    final episodeRows = await _client
        .from('episodes')
        .select(_episodeColumns.join(','))
        .inFilter('Id', episodeIds);
    final byUuid = {for (final r in episodeRows) r['Id'] as String: r};

    // Resolve podcasts in one batched query.
    final podcastUuids = episodeRows
        .map((r) => r['PodcastId'] as String?)
        .whereType<String>()
        .toSet()
        .toList();
    final podcastsByUuid = <String, Podcast>{};
    if (podcastUuids.isNotEmpty) {
      final podcastRows = await _client
          .from('podcasts')
          .select(_podcastColumns.join(','))
          .inFilter('Id', podcastUuids);
      final mapped = await _mapPodcastRows(podcastRows);
      for (var i = 0; i < podcastRows.length && i < mapped.length; i++) {
        podcastsByUuid[podcastRows[i]['Id'] as String] = mapped[i];
      }
    }

    final result = <LibraryHistoryEntry>[];
    for (final row in rows) {
      final eid = row['episode_id'] as String?;
      final episodeRow = eid == null ? null : byUuid[eid];
      if (episodeRow == null) continue;
      final episode = _episodeFromRow(episodeRow);
      if (episode.id == null) continue;
      final podcastUuid = episodeRow['PodcastId'] as String?;
      result.add(
        LibraryHistoryEntry(
          episode: episode,
          podcast: podcastUuid == null
              ? _standalonePodcast(episode)
              : podcastsByUuid[podcastUuid],
          position: Duration(
            seconds: (row['position_seconds'] as num?)?.toInt() ?? 0,
          ),
          duration: Duration(
            seconds: (row['duration_seconds'] as num?)?.toInt() ?? 0,
          ),
          playedAt: dbDateTime(row['updated_at']),
        ),
      );
    }
    return result;
  }

  @override
  Future<void> removeHistoryEntry(int episodeId) async {
    await _client.rpc(
      'delete_listening_history_entry',
      params: {'p_episode_public_id': episodeId},
    );
  }

  @override
  Future<void> clearHistory() async {
    await _client.rpc('clear_listening_history');
  }

  // Ã¢â€â‚¬Ã¢â€â‚¬ Interface: downloads Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  @override
  Future<List<Episode>> getDownloadedEpisodes() async {
    final uid = _userId;
    final rows = await _client
        .from('episode_downloads')
        .select('episode_id')
        .eq('user_id', uid);
    final episodeIds = rows
        .map((r) => r['episode_id'] as String?)
        .whereType<String>()
        .toList();
    return _fetchEpisodes(episodeUuids: episodeIds);
  }

  @override
  Future<List<LibraryDownload>> getDownloadedEntries() async {
    final uid = _userId;
    final rows = await _client
        .from('episode_downloads')
        .select('episode_id')
        .eq('user_id', uid)
        .order('downloaded_at', ascending: false)
        .limit(100);
    if (rows.isEmpty) return const [];
    final episodeIds = rows
        .map((r) => r['episode_id'] as String?)
        .whereType<String>()
        .toList();
    final episodeRows = await _client
        .from('episodes')
        .select(_episodeColumns.join(','))
        .inFilter('Id', episodeIds);
    final byUuid = {for (final r in episodeRows) r['Id'] as String: r};

    final podcastUuids = episodeRows
        .map((r) => r['PodcastId'] as String?)
        .whereType<String>()
        .toSet()
        .toList();
    final podcastsByUuid = <String, Podcast>{};
    if (podcastUuids.isNotEmpty) {
      final podcastRows = await _client
          .from('podcasts')
          .select(_podcastColumns.join(','))
          .inFilter('Id', podcastUuids);
      final mapped = await _mapPodcastRows(podcastRows);
      for (var i = 0; i < podcastRows.length && i < mapped.length; i++) {
        podcastsByUuid[podcastRows[i]['Id'] as String] = mapped[i];
      }
    }

    final result = <LibraryDownload>[];
    for (final row in rows) {
      final eid = row['episode_id'] as String?;
      final episodeRow = eid == null ? null : byUuid[eid];
      if (episodeRow == null) continue;
      final episode = _episodeFromRow(episodeRow);
      if (episode.id == null) continue;
      final podcastUuid = episodeRow['PodcastId'] as String?;
      final podcast = podcastUuid == null
          ? _standalonePodcast(episode)
          : podcastsByUuid[podcastUuid];
      if (podcast == null) continue;
      result.add(LibraryDownload(podcast: podcast, episode: episode));
    }
    return result;
  }

  @override
  Future<bool> isDownloaded(int episodeId) async {
    final uuid = await _episodeUuidByPublicId(episodeId);
    if (uuid == null) return false;
    final res = await _client
        .from('episode_downloads')
        .select('episode_id')
        .eq('user_id', _userId)
        .eq('episode_id', uuid)
        .limit(1);
    return res.isNotEmpty;
  }

  @override
  Future<void> toggleDownload(int episodeId) async {
    final uuid = await _episodeUuidByPublicId(episodeId);
    if (uuid == null) return;
    final uid = _userId;
    final existing = await _client
        .from('episode_downloads')
        .select('episode_id')
        .eq('user_id', uid)
        .eq('episode_id', uuid)
        .limit(1)
        .maybeSingle();
    if (existing != null) {
      await _client
          .from('episode_downloads')
          .delete()
          .eq('user_id', uid)
          .eq('episode_id', uuid);
    } else {
      await _client.from('episode_downloads').insert({
        'user_id': uid,
        'episode_id': uuid,
      });
    }
  }

  // Ã¢â€â‚¬Ã¢â€â‚¬ Episode engagement Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  /// Generic exists-check for episode content engagement rows
  /// (`content_type = 'episode'`).
  Future<bool> _episodeEngagementExists(String table, int episodeId) async {
    final uuid = await _episodeUuidByPublicId(episodeId);
    if (uuid == null) return false;
    final rows = await _client
        .from(table)
        .select('id')
        .eq('user_id', _userId)
        .eq('content_type', 'episode')
        .eq('content_id', uuid)
        .limit(1);
    return rows.isNotEmpty;
  }

  /// Generic toggle for episode content engagement rows.
  Future<void> _toggleEpisodeEngagement(String table, int episodeId) async {
    final uuid = await _episodeUuidByPublicId(episodeId);
    if (uuid == null) return;
    final uid = _userId;
    final existing = await _client
        .from(table)
        .select('id')
        .eq('user_id', uid)
        .eq('content_type', 'episode')
        .eq('content_id', uuid)
        .limit(1)
        .maybeSingle();
    if (existing != null) {
      await _client
          .from(table)
          .delete()
          .eq('user_id', uid)
          .eq('content_type', 'episode')
          .eq('content_id', uuid);
    } else {
      await _client.from(table).insert({
        'user_id': uid,
        'content_type': 'episode',
        'content_id': uuid,
      });
    }
  }

  @override
  Future<bool> isEpisodeLiked(int episodeId) =>
      _episodeEngagementExists('likes', episodeId);

  @override
  Future<void> toggleEpisodeLike(int episodeId) =>
      _toggleEpisodeEngagement('likes', episodeId);

  @override
  Future<bool> isEpisodeBookmarked(int episodeId) =>
      _episodeEngagementExists('bookmarks', episodeId);

  @override
  Future<void> toggleEpisodeBookmark(int episodeId) =>
      _toggleEpisodeEngagement('bookmarks', episodeId);

  // Ã¢â€â‚¬Ã¢â€â‚¬ Playback resume / recently played Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  @override
  Future<Duration> getResumePosition(int episodeId) async {
    final uuid = await _episodeUuidByPublicId(episodeId);
    if (uuid == null) return Duration.zero;
    final row = await _client
        .from('listening_history')
        .select('position_seconds')
        .eq('user_id', _userId)
        .eq('episode_id', uuid)
        .maybeSingle();
    return Duration(seconds: (row?['position_seconds'] as num?)?.toInt() ?? 0);
  }

  @override
  Future<List<Episode>> getRecentlyPlayed() async {
    final uid = _userId;
    final rows = await _client
        .from('listening_history')
        .select('episode_id')
        .eq('user_id', uid)
        .order('updated_at', ascending: false)
        .limit(20);
    final episodeIds = rows
        .map((r) => r['episode_id'] as String?)
        .whereType<String>()
        .toList();
    return _fetchEpisodes(episodeUuids: episodeIds);
  }

  // Ã¢â€â‚¬Ã¢â€â‚¬ Episode statistics Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  @override
  Future<EpisodeStats?> getEpisodeStats(int episodeId) async {
    final uuid = await _episodeUuidByPublicId(episodeId);
    if (uuid == null) return null;
    final result = await _client.rpc(
      'get_episode_stats',
      params: {'p_episode_id': uuid},
    );
    if (result == null || result is! Map) return null;
    final map = Map<String, dynamic>.from(result);

    return EpisodeStats(
      episodeId: (map['public_id'] as num?)?.toInt() ?? episodeId,
      plays: (map['plays'] as num?)?.toInt() ?? 0,
      likes: (map['likes'] as num?)?.toInt() ?? 0,
      comments: (map['comments'] as num?)?.toInt() ?? 0,
      downloads: (map['downloads'] as num?)?.toInt() ?? 0,
      bookmarks: (map['bookmarks'] as num?)?.toInt() ?? 0,
      duration: Duration(
        seconds: (map['duration_seconds'] as num?)?.toInt() ?? 0,
      ),
      // jsonb serializes timestamps as ISO-8601 strings.
      publishedAt: DateTime.tryParse(map['published_at'] as String? ?? ''),
      status: map['status'] as String?,
    );
  }

  // Ã¢â€â‚¬Ã¢â€â‚¬ Waveform metadata Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  @override
  Future<List<double>?> getWaveform(int episodeId) async {
    final uuid = await _episodeUuidByPublicId(episodeId);
    if (uuid == null) return null;
    final row = await _client
        .from('episodes')
        .select('"WaveformData"')
        .eq('Id', uuid)
        .maybeSingle();
    final raw = row?['WaveformData'];
    if (raw == null) return null;
    return (raw as List).map((e) => (e as num).toDouble()).toList();
  }

  @override
  Future<void> saveWaveform(int episodeId, List<double> waveform) async {
    final uuid = await _episodeUuidByPublicId(episodeId);
    if (uuid == null) return;
    await _client
        .from('episodes')
        .update({'WaveformData': waveform})
        .eq('"Id"', uuid);
  }
}

// Ã¢â€â‚¬Ã¢â€â‚¬ Formatting helpers Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

/// Parses a PostgREST interval (e.g. `"00:42:00"`, `"42:00"` or `"PT42M"`)
/// into whole minutes.
int _intervalMinutes(Object? value) => _intervalSeconds(value) ~/ 60;

/// Parses a PostgREST interval (e.g. `"00:42:00"`, `"42:00"` or `"PT42M"`)
/// into whole seconds.
int _intervalSeconds(Object? value) {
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
    return int.tryParse(parts[0])! * 60 + (int.tryParse(parts[1]) ?? 0);
  }
  return int.tryParse(s) ?? 0;
}

/// Formats whole minutes as `"42 min"` / `"1h 5m"` / `"Ã¢â‚¬â€"`.
String _formatMinutes(int minutes) {
  if (minutes <= 0) return '—';
  if (minutes >= 60) {
    final h = minutes ~/ 60;
    final m = minutes % 60;
    return m == 0 ? '${h}h' : '${h}h ${m}m';
  }
  return '$minutes min';
}

/// Formats a count like the mock data: `2.4M`, `980K`, `124K`, `42`.
String _formatCount(int value) {
  if (value >= 1000000) {
    final m = value / 1000000;
    return '${m >= 10 ? m.round() : (m * 10).round() / 10}M';
  }
  if (value >= 1000) {
    final k = value / 1000;
    return '${k >= 100 ? k.round() : (k * 10).round() / 10}K';
  }
  return '$value';
}

/// Formats a timestamp like the mock data: `Aug 1, 2026`.
String _formatDate(DateTime? date) {
  if (date == null) return '';
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${months[date.month - 1]} ${date.day}, ${date.year}';
}

// Ã¢â€â‚¬Ã¢â€â‚¬ Riverpod providers Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

final podcastRepositoryProvider = Provider<PodcastRepository>((ref) {
  final client = SupabaseConfig.tryResolveClient();
  if (client != null) {
    return SupabasePodcastRepository(client: client);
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
