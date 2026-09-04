import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

// ═══════════════════════════════════════════════════════════════════
// Playlist models shared by the Library screen, the playlist detail
// page, and the playlist repository.
//
// Playlists are stored in the `playlists` / `playlist_items` tables;
// the app-facing `Playlist.id` is the DB `PublicId` (integer), and
// `PlaylistItem.episodeId` / `.podcastId` are the episodes/podcasts
// `PublicId`s so the player and detail screens can address them.
// ═══════════════════════════════════════════════════════════════════

/// A user-created episode collection.
class Playlist {
  const Playlist({
    required this.id,
    required this.name,
    required this.isPublic,
    required this.isCollaborative,
    required this.episodeCount,
    this.description,
    this.artworkUrl,
    this.color = AppColors.eco,
    this.createdAt,
  });

  /// App-facing playlist id (DB `PublicId`).
  final int id;
  final String name;
  final String? description;
  final bool isPublic;
  final bool isCollaborative;
  final int episodeCount;

  /// Optional custom artwork URL (DB `artwork_url`).
  final String? artworkUrl;

  /// Accent color derived from `color_hex` (falls back to a stable palette
  /// derived from the playlist id).
  final Color color;
  final DateTime? createdAt;

  Playlist copyWith({
    String? name,
    String? description,
    bool? isPublic,
    bool? isCollaborative,
    int? episodeCount,
    String? artworkUrl,
    Color? color,
  }) {
    return Playlist(
      id: id,
      name: name ?? this.name,
      description: description ?? this.description,
      isPublic: isPublic ?? this.isPublic,
      isCollaborative: isCollaborative ?? this.isCollaborative,
      episodeCount: episodeCount ?? this.episodeCount,
      artworkUrl: artworkUrl ?? this.artworkUrl,
      color: color ?? this.color,
      createdAt: createdAt,
    );
  }
}

/// A single episode inside a playlist, with enough display + playback
/// metadata to render rows and start playback without extra lookups.
class PlaylistItem {
  const PlaylistItem({
    required this.episodeId,
    required this.podcastId,
    required this.title,
    required this.duration,
    required this.number,
    required this.podcastTitle,
    required this.coverPhotoId,
    this.audioUrl,
    this.position = 0,
  });

  /// App-facing episode id (DB episodes `PublicId`).
  final int episodeId;

  /// App-facing podcast id (DB podcasts `PublicId`) — used to open the
  /// full episode for playback.
  final int podcastId;
  final String title;
  final String duration;
  final int number;
  final String podcastTitle;
  final String coverPhotoId;
  final String? audioUrl;
  final int position;
}

/// Stable accent palette for playlists without a custom color.
const List<Color> _playlistPalette = [
  AppColors.eco,
  AppColors.indigo,
  AppColors.coral,
  AppColors.gold,
  AppColors.sky,
  AppColors.amber,
];

/// Resolves a playlist accent color from a stored hex value, falling back
/// to a stable palette entry derived from the playlist id.
Color playlistColorFor(int id, String? colorHex) {
  if (colorHex != null && colorHex.isNotEmpty) {
    final value = int.tryParse(colorHex.replaceFirst('#', ''), radix: 16);
    if (value != null) return Color(0xFF000000 | value);
  }
  return _playlistPalette[id % _playlistPalette.length];
}
