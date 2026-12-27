import '../core/share/content_key.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/utils/db_parse.dart';

import '../core/config/supabase_config.dart';
import 'podcast_repository.dart' show photoIdFromUrl;
import '../features/library/playlist_data.dart';

/// Abstract interface for the playlist system (CRUD + ordering + follows).
abstract class PlaylistRepository {
  /// Playlists owned by the signed-in user.
  Future<List<Playlist>> getMyPlaylists();

  /// Playlists the signed-in user follows (not owned).
  Future<List<Playlist>> getFollowedPlaylists();

  /// A single playlist by its app-facing id, or null.
  Future<Playlist?> getPlaylist(int id);

  /// Ordered episodes inside a playlist.
  Future<List<PlaylistItem>> getPlaylistItems(int id);

  /// Creates a playlist and returns it with its assigned id.
  Future<Playlist> createPlaylist({
    required String name,
    String? description,
    bool isPublic = true,
    bool isCollaborative = false,
    String? colorHex,
  });

  /// Updates name / description / visibility / collaboration.
  Future<void> updatePlaylist(
    int id, {
    String? name,
    String? description,
    bool? isPublic,
    bool? isCollaborative,
    String? colorHex,
  });

  /// Deletes a playlist (cascades to items + follows).
  Future<void> deletePlaylist(int id);

  /// Duplicates a playlist (deep copy: items + visibility preserved) and
  /// returns the new playlist.
  Future<Playlist> duplicatePlaylist(int id);

  /// Adds an episode (by app-facing id) to the end of the playlist.
  Future<void> addEpisode(int playlistId, int episodePublicId);

  /// Removes an episode from the playlist.
  Future<void> removeEpisode(int playlistId, int episodePublicId);

  /// Atomically reorders the playlist to the given episode id order.
  Future<void> reorder(int playlistId, List<int> episodePublicIds);

  /// Follows / unfollows a playlist; returns the new following state.
  Future<bool> toggleFollow(int playlistId);

  /// Whether the signed-in user follows the playlist.
  Future<bool> isFollowing(int playlistId);
}

// Ã¢â€â‚¬Ã¢â€â‚¬ Mock implementation (demo mode / widget tests) Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

/// In-memory implementation seeded from the demo fixtures so the Library
/// works end-to-end before Supabase is connected.

// Ã¢â€â‚¬Ã¢â€â‚¬ Supabase implementation Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

/// Supabase-backed implementation over `playlists` / `playlist_items` /
/// `playlist_followers` (see `20260805010000_add_playlists.sql`).
class SupabasePlaylistRepository implements PlaylistRepository {
  SupabasePlaylistRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  String get _userId {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw StateError('PlaylistRepository requires a signed-in user.');
    }
    return user.id;
  }

  Playlist _playlistFromRow(Map<String, dynamic> row) {
    final count = (row['playlist_items'] as List?)?.isEmpty ?? true
        ? 0
        : ((row['playlist_items'] as List).first['count'] as num?)?.toInt() ??
            0;
    if (row['is_public'] == true) {
      ContentKey.remember('playlist', row['PublicId'], row['id']);
    }
    return Playlist(
      id: (row['PublicId'] as num).toInt(),
      name: row['name'] as String? ?? 'Untitled',
      description: row['description'] as String?,
      isPublic: row['is_public'] as bool? ?? true,
      isCollaborative: row['is_collaborative'] as bool? ?? false,
      episodeCount: count,
      artworkUrl: row['artwork_url'] as String?,
      color: playlistColorFor(
        (row['PublicId'] as num).toInt(),
        row['color_hex'] as String?,
      ),
      createdAt: dbDateTime(row['created_at']),
    );
  }

  @override
  Future<List<Playlist>> getMyPlaylists() async {
    final rows = await _client
        .from('playlists')
        .select('*, playlist_items(count)')
        .eq('user_id', _userId)
        .order('created_at', ascending: false);
    return rows.map(_playlistFromRow).toList();
  }

  @override
  Future<List<Playlist>> getFollowedPlaylists() async {
    final rows = await _client
        .from('playlists')
        .select('*, playlist_items(count), playlist_followers!inner(user_id)')
        .eq('playlist_followers.user_id', _userId)
        .order('created_at', ascending: false);
    return rows.map(_playlistFromRow).toList();
  }

  @override
  Future<Playlist?> getPlaylist(int id) async {
    final row = await _client
        .from('playlists')
        .select('*, playlist_items(count)')
        .eq('PublicId', id)
        .maybeSingle();
    if (row == null) return null;
    return _playlistFromRow(row);
  }

  @override
  Future<List<PlaylistItem>> getPlaylistItems(int id) async {
    final playlistRow = await _client
        .from('playlists')
        .select('id')
        .eq('PublicId', id)
        .maybeSingle();
    if (playlistRow == null) return const [];
    final rows = await _client
        .from('playlist_items')
        .select(
          'position, '
          'episodes("Id","PublicId","EpisodeNumber","Title","Duration","AudioUrl",'
          '"PodcastId", podcasts("Id","PublicId","Title","CoverImageUrl"))',
        )
        .eq('playlist_id', playlistRow['id'])
        .order('position');
    return rows.map((row) {
      final episode = row['episodes'] as Map<String, dynamic>? ?? {};
      final podcast = episode['podcasts'] as Map<String, dynamic>? ?? {};
      ContentKey.remember('episode', episode['PublicId'], episode['Id']);
      ContentKey.remember('podcast', podcast['PublicId'], podcast['Id']);
      return PlaylistItem(
        episodeId: (episode['PublicId'] as num?)?.toInt() ?? 0,
        podcastId: (podcast['PublicId'] as num?)?.toInt() ?? 0,
        title: episode['Title'] as String? ?? 'Unknown episode',
        duration: _formatInterval(episode['Duration']),
        number: (episode['EpisodeNumber'] as num?)?.toInt() ?? 0,
        podcastTitle: podcast['Title'] as String? ?? 'Podcast',
        coverPhotoId: photoIdFromUrl(podcast['CoverImageUrl'] as String? ?? ''),
        audioUrl: episode['AudioUrl'] as String?,
        position: (row['position'] as num?)?.toInt() ?? 0,
      );
    }).toList();
  }

  @override
  Future<Playlist> createPlaylist({
    required String name,
    String? description,
    bool isPublic = true,
    bool isCollaborative = false,
    String? colorHex,
  }) async {
    final row = await _client
        .from('playlists')
        .insert({
          'user_id': _userId,
          'name': name.trim(),
          'description': description?.trim().isEmpty ?? true
              ? null
              : description!.trim(),
          'is_public': isPublic,
          'is_collaborative': isCollaborative,
          'color_hex': colorHex,
        })
        .select('*, playlist_items(count)')
        .single();
    return _playlistFromRow(row);
  }

  @override
  Future<void> updatePlaylist(
    int id, {
    String? name,
    String? description,
    bool? isPublic,
    bool? isCollaborative,
    String? colorHex,
  }) async {
    final patch = <String, Object?>{'updated_at': DateTime.now().toUtc()};
    if (name != null) patch['name'] = name.trim();
    if (description != null) {
      patch['description'] =
          description.trim().isEmpty ? null : description.trim();
    }
    if (isPublic != null) patch['is_public'] = isPublic;
    if (isCollaborative != null) patch['is_collaborative'] = isCollaborative;
    if (colorHex != null) patch['color_hex'] = colorHex;
    await _client.from('playlists').update(patch).eq('PublicId', id);
  }

  @override
  Future<void> deletePlaylist(int id) async {
    await _client.from('playlists').delete().eq('PublicId', id);
  }

  @override
  Future<Playlist> duplicatePlaylist(int id) async {
    final result = await _client.rpc(
      'duplicate_playlist',
      params: {'p_playlist_public_id': id},
    );
    if (result is! Map) {
      throw StateError('duplicate_playlist returned an unexpected payload');
    }
    if (result['ok'] != true) {
      throw StateError('duplicate_playlist failed: ${result['reason']}');
    }
    final newId = (result['playlist_id'] as num?)?.toInt();
    if (newId == null) {
      throw StateError('duplicate_playlist returned no playlist id');
    }
    final copy = await getPlaylist(newId);
    if (copy == null) throw StateError('duplicated playlist not found');
    return copy;
  }

  @override
  Future<void> addEpisode(int playlistId, int episodePublicId) async {
    final playlistRow = await _client
        .from('playlists')
        .select('id')
        .eq('PublicId', playlistId)
        .maybeSingle();
    final episodeRow = await _client
        .from('episodes')
        .select('"Id"')
        .eq('PublicId', episodePublicId)
        .maybeSingle();
    if (playlistRow == null || episodeRow == null) return;

    final last = await _client
        .from('playlist_items')
        .select('position')
        .eq('playlist_id', playlistRow['id'])
        .order('position', ascending: false)
        .limit(1)
        .maybeSingle();
    final next = ((last?['position'] as num?)?.toInt() ?? -1) + 1;

    await _client.from('playlist_items').upsert(
      {
        'playlist_id': playlistRow['id'],
        'episode_id': episodeRow['Id'],
        'position': next,
      },
      onConflict: 'playlist_id,episode_id',
    );
  }

  @override
  Future<void> removeEpisode(int playlistId, int episodePublicId) async {
    final playlistRow = await _client
        .from('playlists')
        .select('id')
        .eq('PublicId', playlistId)
        .maybeSingle();
    final episodeRow = await _client
        .from('episodes')
        .select('"Id"')
        .eq('PublicId', episodePublicId)
        .maybeSingle();
    if (playlistRow == null || episodeRow == null) return;
    await _client
        .from('playlist_items')
        .delete()
        .eq('playlist_id', playlistRow['id'])
        .eq('episode_id', episodeRow['Id']);
  }

  @override
  Future<void> reorder(int playlistId, List<int> episodePublicIds) async {
    await _client.rpc(
      'reorder_playlist_items',
      params: {
        'p_playlist_public_id': playlistId,
        'p_episode_public_ids': episodePublicIds,
      },
    );
  }

  @override
  Future<bool> toggleFollow(int playlistId) async {
    final playlistRow = await _client
        .from('playlists')
        .select('id')
        .eq('PublicId', playlistId)
        .maybeSingle();
    if (playlistRow == null) return false;
    final existing = await _client
        .from('playlist_followers')
        .select('playlist_id')
        .eq('playlist_id', playlistRow['id'])
        .eq('user_id', _userId)
        .maybeSingle();
    if (existing != null) {
      await _client
          .from('playlist_followers')
          .delete()
          .eq('playlist_id', playlistRow['id'])
          .eq('user_id', _userId);
      return false;
    }
    await _client.from('playlist_followers').insert({
      'playlist_id': playlistRow['id'],
      'user_id': _userId,
    });
    return true;
  }

  @override
  Future<bool> isFollowing(int playlistId) async {
    final playlistRow = await _client
        .from('playlists')
        .select('id')
        .eq('PublicId', playlistId)
        .maybeSingle();
    if (playlistRow == null) return false;
    final row = await _client
        .from('playlist_followers')
        .select('playlist_id')
        .eq('playlist_id', playlistRow['id'])
        .eq('user_id', _userId)
        .maybeSingle();
    return row != null;
  }

  // Ã¢â€â‚¬Ã¢â€â‚¬ Helpers Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  /// Formats a Postgres `interval` value (string or seconds) as "N min".
  String _formatInterval(Object? value) {
    if (value == null) return '';
    if (value is num) {
      final minutes = (value / 60).round();
      return minutes > 0 ? '$minutes min' : '';
    }
    final text = value.toString();
    final match = RegExp(r'(?:(\d+):)?(\d+):(\d+)').firstMatch(text);
    if (match != null) {
      final hours = int.parse(match.group(1) ?? '0');
      final minutes = int.parse(match.group(2)!);
      final total = hours * 60 + minutes;
      return total > 0 ? '$total min' : '';
    }
    return text;
  }
}

// Ã¢â€â‚¬Ã¢â€â‚¬ Riverpod provider Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

final playlistRepositoryProvider = Provider<PlaylistRepository>((ref) {
  final client = SupabaseConfig.tryResolveClient();
  if (client != null) {
    return SupabasePlaylistRepository(client: client);
  }
  if (!SupabaseConfig.isConfigured) {
    throw StateError('Supabase is not configured. Build with production credentials.');
  }
  throw StateError(
    'Supabase is configured but the client could not be resolved. '
    'Ensure Supabase.init() completed successfully.',
  );
});
