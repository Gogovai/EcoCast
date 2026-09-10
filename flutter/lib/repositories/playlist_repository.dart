import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/utils/db_parse.dart';

import '../core/config/supabase_config.dart';
import 'podcast_repository.dart' show photoIdFromUrl;
import '../core/theme/app_colors.dart';
import '../features/library/playlist_data.dart';
import '../features/podcast/podcast_data.dart';
import '../features/home/home_data.dart';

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

// ── Mock implementation (demo mode / widget tests) ──────────────────────

/// In-memory implementation seeded from the demo fixtures so the Library
/// works end-to-end before Supabase is connected.
class MockPlaylistRepository implements PlaylistRepository {
  MockPlaylistRepository() {
    _seed();
  }

  final List<Playlist> _playlists = [];
  final Map<int, List<PlaylistItem>> _items = {};
  final Set<int> _following = {};
  int _nextId = 4;

  void _seed() {
    const seeds = [
      ('Morning Focus', 'Podcasts to start the day right', AppColors.amber),
      ('Deep Work', 'Long-form focus sessions', AppColors.indigo),
      ('Night Wind-Down', 'Calm episodes before bed', AppColors.eco),
    ];
    for (var i = 0; i < seeds.length; i++) {
      final id = i + 1;
      final (name, description, color) = seeds[i];
      _playlists.add(
        Playlist(
          id: id,
          name: name,
          description: description,
          isPublic: true,
          isCollaborative: false,
          episodeCount: 3 + i,
          color: color,
          createdAt: DateTime.now().subtract(Duration(days: i)),
        ),
      );
      _items[id] = [
        for (var e = 0; e < 3 + i; e++)
          PlaylistItem(
            episodeId: mockEpisodes[e % mockEpisodes.length].number,
            podcastId: mockPodcasts.first.id,
            title: mockEpisodes[e % mockEpisodes.length].title,
            duration: mockEpisodes[e % mockEpisodes.length].duration,
            number: mockEpisodes[e % mockEpisodes.length].number,
            podcastTitle: mockPodcasts.first.title,
            coverPhotoId: mockPodcasts.first.cover,
            position: e,
          ),
      ];
    }
  }

  @override
  Future<List<Playlist>> getMyPlaylists() async {
    await Future.delayed(const Duration(milliseconds: 30));
    return [..._playlists];
  }

  @override
  Future<List<Playlist>> getFollowedPlaylists() async {
    await Future.delayed(const Duration(milliseconds: 20));
    return _playlists.where((p) => _following.contains(p.id)).toList();
  }

  @override
  Future<Playlist?> getPlaylist(int id) async {
    await Future.delayed(const Duration(milliseconds: 20));
    for (final p in _playlists) {
      if (p.id == id) return p;
    }
    return null;
  }

  @override
  Future<List<PlaylistItem>> getPlaylistItems(int id) async {
    await Future.delayed(const Duration(milliseconds: 20));
    return [...?_items[id]];
  }

  @override
  Future<Playlist> createPlaylist({
    required String name,
    String? description,
    bool isPublic = true,
    bool isCollaborative = false,
    String? colorHex,
  }) async {
    await Future.delayed(const Duration(milliseconds: 50));
    final playlist = Playlist(
      id: _nextId++,
      name: name,
      description: description,
      isPublic: isPublic,
      isCollaborative: isCollaborative,
      episodeCount: 0,
      color: playlistColorFor(_nextId, colorHex),
      createdAt: DateTime.now(),
    );
    _playlists.add(playlist);
    _items[playlist.id] = [];
    return playlist;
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
    await Future.delayed(const Duration(milliseconds: 40));
    final index = _playlists.indexWhere((p) => p.id == id);
    if (index < 0) return;
    final current = _playlists[index];
    _playlists[index] = current.copyWith(
      name: name,
      description: description,
      isPublic: isPublic,
      isCollaborative: isCollaborative,
      color: colorHex != null ? playlistColorFor(id, colorHex) : null,
    );
  }

  @override
  Future<void> deletePlaylist(int id) async {
    await Future.delayed(const Duration(milliseconds: 40));
    _playlists.removeWhere((p) => p.id == id);
    _items.remove(id);
    _following.remove(id);
  }

  @override
  Future<Playlist> duplicatePlaylist(int id) async {
    await Future.delayed(const Duration(milliseconds: 50));
    final index = _playlists.indexWhere((p) => p.id == id);
    if (index < 0) {
      throw StateError('duplicate_playlist: playlist not found');
    }
    final source = _playlists[index];
    final copy = Playlist(
      id: _nextId++,
      name: '${source.name} (copy)',
      description: source.description,
      isPublic: source.isPublic,
      isCollaborative: source.isCollaborative,
      episodeCount: source.episodeCount,
      color: playlistColorFor(_nextId, null),
      createdAt: DateTime.now(),
    );
    _playlists.add(copy);
    _items[copy.id] = [...?_items[id]];
    return copy;
  }

  @override
  Future<void> addEpisode(int playlistId, int episodePublicId) async {
    await Future.delayed(const Duration(milliseconds: 30));
    final items = _items.putIfAbsent(playlistId, () => []);
    if (items.any((i) => i.episodeId == episodePublicId)) return;
    final episode = mockEpisodes.firstWhere(
      (e) => e.number == episodePublicId,
      orElse: () => mockEpisodes.first,
    );
    items.add(
      PlaylistItem(
        episodeId: episode.number,
        podcastId: mockPodcasts.first.id,
        title: episode.title,
        duration: episode.duration,
        number: episode.number,
        podcastTitle: mockPodcasts.first.title,
        coverPhotoId: mockPodcasts.first.cover,
        position: items.length,
      ),
    );
    final index = _playlists.indexWhere((p) => p.id == playlistId);
    if (index >= 0) {
      _playlists[index] =
          _playlists[index].copyWith(episodeCount: items.length);
    }
  }

  @override
  Future<void> removeEpisode(int playlistId, int episodePublicId) async {
    await Future.delayed(const Duration(milliseconds: 30));
    final items = _items[playlistId];
    if (items == null) return;
    items.removeWhere((i) => i.episodeId == episodePublicId);
    for (var i = 0; i < items.length; i++) {
      items[i] = PlaylistItem(
        episodeId: items[i].episodeId,
        podcastId: items[i].podcastId,
        title: items[i].title,
        duration: items[i].duration,
        number: items[i].number,
        podcastTitle: items[i].podcastTitle,
        coverPhotoId: items[i].coverPhotoId,
        position: i,
      );
    }
    final index = _playlists.indexWhere((p) => p.id == playlistId);
    if (index >= 0) {
      _playlists[index] =
          _playlists[index].copyWith(episodeCount: items.length);
    }
  }

  @override
  Future<void> reorder(int playlistId, List<int> episodePublicIds) async {
    await Future.delayed(const Duration(milliseconds: 30));
    final items = _items[playlistId];
    if (items == null) return;
    final byId = {for (final i in items) i.episodeId: i};
    final reordered = <PlaylistItem>[];
    for (final id in episodePublicIds) {
      final item = byId[id];
      if (item != null) {
        reordered.add(
          PlaylistItem(
            episodeId: item.episodeId,
            podcastId: item.podcastId,
            title: item.title,
            duration: item.duration,
            number: item.number,
            podcastTitle: item.podcastTitle,
            coverPhotoId: item.coverPhotoId,
            position: reordered.length,
          ),
        );
      }
    }
    _items[playlistId] = reordered;
  }

  @override
  Future<bool> toggleFollow(int playlistId) async {
    await Future.delayed(const Duration(milliseconds: 20));
    if (_following.contains(playlistId)) {
      _following.remove(playlistId);
      return false;
    }
    _following.add(playlistId);
    return true;
  }

  @override
  Future<bool> isFollowing(int playlistId) async {
    await Future.delayed(const Duration(milliseconds: 10));
    return _following.contains(playlistId);
  }
}

// ── Supabase implementation ─────────────────────────────────────────────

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
        .select('"Id"')
        .eq('PublicId', id)
        .maybeSingle();
    if (playlistRow == null) return const [];
    final rows = await _client
        .from('playlist_items')
        .select(
          'position, '
          'episodes("PublicId","EpisodeNumber","Title","Duration","AudioUrl",'
          '"PodcastId", podcasts("PublicId","Title","CoverImageUrl"))',
        )
        .eq('playlist_id', playlistRow['Id'])
        .order('position');
    return rows.map((row) {
      final episode = row['episodes'] as Map<String, dynamic>? ?? {};
      final podcast = episode['podcasts'] as Map<String, dynamic>? ?? {};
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
        .select('"Id"')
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
        .eq('playlist_id', playlistRow['Id'])
        .order('position', ascending: false)
        .limit(1)
        .maybeSingle();
    final next = ((last?['position'] as num?)?.toInt() ?? -1) + 1;

    await _client.from('playlist_items').upsert(
      {
        'playlist_id': playlistRow['Id'],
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
        .select('"Id"')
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
        .eq('playlist_id', playlistRow['Id'])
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
        .select('"Id"')
        .eq('PublicId', playlistId)
        .maybeSingle();
    if (playlistRow == null) return false;
    final existing = await _client
        .from('playlist_followers')
        .select('playlist_id')
        .eq('playlist_id', playlistRow['Id'])
        .eq('user_id', _userId)
        .maybeSingle();
    if (existing != null) {
      await _client
          .from('playlist_followers')
          .delete()
          .eq('playlist_id', playlistRow['Id'])
          .eq('user_id', _userId);
      return false;
    }
    await _client.from('playlist_followers').insert({
      'playlist_id': playlistRow['Id'],
      'user_id': _userId,
    });
    return true;
  }

  @override
  Future<bool> isFollowing(int playlistId) async {
    final playlistRow = await _client
        .from('playlists')
        .select('"Id"')
        .eq('PublicId', playlistId)
        .maybeSingle();
    if (playlistRow == null) return false;
    final row = await _client
        .from('playlist_followers')
        .select('playlist_id')
        .eq('playlist_id', playlistRow['Id'])
        .eq('user_id', _userId)
        .maybeSingle();
    return row != null;
  }

  // ── Helpers ─────────────────────────────────────────────────────────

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

// ── Riverpod provider ───────────────────────────────────────────────────

final playlistRepositoryProvider = Provider<PlaylistRepository>((ref) {
  final client = SupabaseConfig.tryResolveClient();
  if (client != null) {
    return SupabasePlaylistRepository(client: client);
  }
  if (!SupabaseConfig.isConfigured) {
    return MockPlaylistRepository();
  }
  throw StateError(
    'Supabase is configured but the client could not be resolved. '
    'Ensure Supabase.init() completed successfully.',
  );
});
