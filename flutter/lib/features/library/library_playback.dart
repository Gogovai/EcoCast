import '../../features/home/home_data.dart';
import '../../repositories/podcast_repository.dart';

String libraryEpisodeTitle(LibraryHistoryEntry entry) {
  final title = entry.episode.title.trim();
  if (title.isNotEmpty) return title;
  return entry.podcast?.title ?? 'Episode';
}

/// Standalone episodes have no PodcastId, but they are still playable.
/// The player requires a Podcast object for its artwork/creator controls.
/// Provide a non-public, ephemeral display model rather than ignoring taps.
Podcast podcastForLibraryEntry(LibraryHistoryEntry entry) {
  final linked = entry.podcast;
  if (linked != null) return linked;

  final episode = entry.episode;
  return Podcast(
    id: 0,
    title: libraryEpisodeTitle(entry),
    creator: 'EcoCast Creator',
    creatorAvatar: '',
    cover: episode.artworkUrl ?? '',
    duration: episode.duration,
    category: 'Episode',
    plays: episode.plays,
    isLive: false,
    episodes: 1,
    description: episode.description ?? '',
  );
}
