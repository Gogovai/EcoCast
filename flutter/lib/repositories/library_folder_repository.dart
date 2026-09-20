import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config/supabase_config.dart';
import '../core/utils/db_parse.dart';
import '../features/podcast/podcast_data.dart';

// ═══════════════════════════════════════════════════════════════════
// Library folder models & repository.
//
// Folders let users organise saved episodes (Podbean parity).
// The Supabase tables live in `20260920000000_add_library_folders.sql`.
// ═══════════════════════════════════════════════════════════════════

/// A user-created folder for organising episodes.
class LibraryFolder {
  const LibraryFolder({
    required this.id,
    required this.userId,
    required this.name,
    this.icon = 'folder',
    this.colorHex,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String userId;
  final String name;
  final String icon;
  final String? colorHex;
  final DateTime createdAt;
  final DateTime updatedAt;

  LibraryFolder copyWith({
    String? name,
    String? icon,
    String? colorHex,
  }) {
    return LibraryFolder(
      id: id,
      userId: userId,
      name: name ?? this.name,
      icon: icon ?? this.icon,
      colorHex: colorHex ?? this.colorHex,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }
}

/// Abstract interface for the library folder system.
abstract class LibraryFolderRepository {
  /// Lists all folders owned by the signed-in user.
  Future<List<LibraryFolder>> getFolders();

  /// Creates a folder and returns it.
  Future<LibraryFolder> createFolder(
    String name, {
    String? icon,
    String? colorHex,
  });

  /// Renames an existing folder.
  Future<void> renameFolder(String folderId, String newName);

  /// Deletes a folder (cascades to items).
  Future<void> deleteFolder(String folderId);

  /// Returns episodes inside the given folder.
  Future<List<Episode>> getFolderEpisodes(String folderId);

  /// Adds an episode to a folder.
  Future<void> addEpisodeToFolder(String folderId, String episodeId);

  /// Removes an episode from a folder.
  Future<void> removeEpisodeFromFolder(String folderId, String episodeId);
}

// ── Supabase implementation ─────────────────────────────────────────────

/// Supabase-backed implementation over `library_folders` /
/// `library_folder_items` (see `20260920000000_add_library_folders.sql`).
class SupabaseLibraryFolderRepository implements LibraryFolderRepository {
  SupabaseLibraryFolderRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  String get _userId {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw StateError('LibraryFolderRepository requires a signed-in user.');
    }
    return user.id;
  }

  LibraryFolder _folderFromRow(Map<String, dynamic> row) {
    return LibraryFolder(
      id: row['id'] as String,
      userId: row['user_id'] as String,
      name: row['name'] as String? ?? 'Untitled',
      icon: row['icon'] as String? ?? 'folder',
      colorHex: row['color_hex'] as String?,
      createdAt: dbDateTime(row['created_at']) ?? DateTime.now(),
      updatedAt: dbDateTime(row['updated_at']) ?? DateTime.now(),
    );
  }

  @override
  Future<List<LibraryFolder>> getFolders() async {
    final rows = await _client
        .from('library_folders')
        .select()
        .eq('user_id', _userId)
        .order('created_at', ascending: false);
    return rows.map(_folderFromRow).toList();
  }

  @override
  Future<LibraryFolder> createFolder(
    String name, {
    String? icon,
    String? colorHex,
  }) async {
    final row = await _client
        .from('library_folders')
        .insert({
          'user_id': _userId,
          'name': name.trim(),
          'icon': ?icon,
          'color_hex': ?colorHex,
        })
        .select()
        .single();
    return _folderFromRow(row);
  }

  @override
  Future<void> renameFolder(String folderId, String newName) async {
    await _client
        .from('library_folders')
        .update({
          'name': newName.trim(),
          'updated_at': DateTime.now().toUtc(),
        })
        .eq('id', folderId);
  }

  @override
  Future<void> deleteFolder(String folderId) async {
    await _client.from('library_folders').delete().eq('id', folderId);
  }

  @override
  Future<List<Episode>> getFolderEpisodes(String folderId) async {
    final rows = await _client
        .from('library_folder_items')
        .select(
          'episodes('
              '"PublicId","EpisodeNumber","Title","Duration","AudioUrl",'
              '"DurationSeconds","Description","IsPremium",'
              'podcasts("PublicId","Title","CoverImageUrl")'
              ')',
        )
        .eq('folder_id', folderId)
        .order('added_at');
    return rows.map((row) {
      final ep = row['episodes'] as Map<String, dynamic>? ?? {};
      return Episode(
        id: (ep['PublicId'] as num?)?.toInt(),
        number: (ep['EpisodeNumber'] as num?)?.toInt() ?? 0,
        title: ep['Title'] as String? ?? 'Unknown episode',
        duration: _formatInterval(ep['Duration']),
        date: '',
        plays: '',
        audioUrl: ep['AudioUrl'] as String?,
        durationSeconds: (ep['DurationSeconds'] as num?)?.toInt(),
        description: ep['Description'] as String?,
        isPremium: ep['IsPremium'] as bool? ?? false,
      );
    }).toList();
  }

  @override
  Future<void> addEpisodeToFolder(String folderId, String episodeId) async {
    await _client.from('library_folder_items').upsert(
      {
        'folder_id': folderId,
        'episode_id': episodeId,
      },
      onConflict: 'folder_id,episode_id',
    );
  }

  @override
  Future<void> removeEpisodeFromFolder(
    String folderId,
    String episodeId,
  ) async {
    await _client
        .from('library_folder_items')
        .delete()
        .eq('folder_id', folderId)
        .eq('episode_id', episodeId);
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

final libraryFolderRepositoryProvider =
    Provider<LibraryFolderRepository>((ref) {
  final client = SupabaseConfig.tryResolveClient();
  if (client != null) {
    return SupabaseLibraryFolderRepository(client: client);
  }
  throw StateError(
    'Supabase is configured but the client could not be resolved. '
    'Ensure Supabase.init() completed successfully.',
  );
});
