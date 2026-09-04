// ═══════════════════════════════════════════════════════════════════
// Library models.
//
// Since Sprint 6 every Library section reads real repository data — there
// are no local fixtures left here. The display models live with their
// repositories:
//
//   • Recently played / History → `LibraryHistoryEntry` (podcast_repository)
//   • Continue listening        → `ContinueEntry`      (podcast_repository)
//   • Downloads                 → `LibraryDownload`    (podcast_repository)
//   • Saved podcasts            → `Podcast`            (bookmarks, repo)
//   • Following                 → `Creator`            (follow_repository)
//   • Playlists                 → `Playlist`           (playlist_repository)
// ═══════════════════════════════════════════════════════════════════

/// How the library rows are ordered.
enum LibrarySort { recent, alpha, popular }
