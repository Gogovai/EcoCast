import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../repositories/podcast_repository.dart';
import '../../repositories/authentication_repository.dart';

// ═══════════════════════════════════════════════════════════════════
// Library downloads state.
//
// The canonical source of truth is the `episode_downloads` table (owner-
// scoped RLS), read through [PodcastRepository.getDownloadedEntries].
// This provider holds the rendered list plus a small per-episode operation
// tracker so UI actions (adding / removing) disable duplicate taps while
// the backend round-trip is in flight.
// ═══════════════════════════════════════════════════════════════════

/// Per-episode operation state while a backend round-trip is in flight.
enum DownloadOp { idle, saving, removing }

class DownloadsState {
  const DownloadsState({
    this.downloads = const [],
    this.ops = const {},
    this.loading = true,
    this.error,
  });

  /// Real downloaded episodes (podcast + episode pairs).
  final List<LibraryDownload> downloads;

  /// In-flight operations keyed by episode public id.
  final Map<int, DownloadOp> ops;

  final bool loading;
  final String? error;

  bool isBusy(int episodeId) => ops[episodeId] != null;

  DownloadsState copyWith({
    List<LibraryDownload>? downloads,
    Map<int, DownloadOp>? ops,
    bool? loading,
    String? Function()? error,
  }) {
    return DownloadsState(
      downloads: downloads ?? this.downloads,
      ops: ops ?? this.ops,
      loading: loading ?? this.loading,
      error: error != null ? error() : this.error,
    );
  }
}

final downloadsProvider = NotifierProvider<DownloadsNotifier, DownloadsState>(
  DownloadsNotifier.new,
);

class DownloadsNotifier extends Notifier<DownloadsState> {
  int _generation = 0;
  int _loadGeneration = 0;
  String? _ownerId;

  bool _isCurrent(int generation) =>
      ref.mounted &&
      generation == _generation &&
      ref.read(currentUserProvider)?.id == _ownerId;
  @override
  DownloadsState build() {
    _ownerId = ref.watch(currentUserProvider.select((user) => user?.id));
    _generation++;
    ref.onDispose(() => _generation++);
    if (_ownerId == null) return const DownloadsState(loading: false);
    _load();
    return const DownloadsState();
  }

  Future<void> _load() async {
    final generation = _generation;
    final loadGeneration = ++_loadGeneration;
    if (!_isCurrent(generation) || _ownerId == null) return;
    final repo = ref.read(podcastRepositoryProvider);
    try {
      final downloads = await repo.getDownloadedEntries();
      if (!_isCurrent(generation) || loadGeneration != _loadGeneration) return;
      state = DownloadsState(downloads: downloads, loading: false);
    } catch (_) {
      if (!_isCurrent(generation) || loadGeneration != _loadGeneration) return;
      state = const DownloadsState(
        loading: false,
        error: 'Could not load your downloads.',
      );
    }
  }

  /// Refreshes from the backend (pull-to-refresh / after a toggle).
  Future<void> refresh() async {
    if (!_isCurrent(_generation) || _ownerId == null || state.loading) return;
    state = state.copyWith(loading: true, error: () => null);
    await _load();
  }

  /// Adds an episode to downloads (creates the `episode_downloads` row).
  Future<bool> download(LibraryDownload entry) async {
    final generation = _generation;
    if (!_isCurrent(generation) || _ownerId == null) return false;
    final episodeId = entry.episode.id;
    if (episodeId == null) return false;
    if (state.isBusy(episodeId)) return false;

    state = state.copyWith(ops: {...state.ops, episodeId: DownloadOp.saving});
    try {
      final repo = ref.read(podcastRepositoryProvider);
      await repo.toggleDownload(episodeId);
      if (!_isCurrent(generation)) return false;
      await _load();
      return _isCurrent(generation);
    } catch (_) {
      if (!_isCurrent(generation)) return false;
      state = state.copyWith(
        ops: {...state.ops}..remove(episodeId),
        error: () => 'Could not download this episode.',
      );
      return false;
    }
  }

  /// Removes a downloaded episode from the device + backend row.
  Future<bool> remove(LibraryDownload entry) async {
    final generation = _generation;
    if (!_isCurrent(generation) || _ownerId == null) return false;
    final episodeId = entry.episode.id;
    if (episodeId == null) return false;
    if (state.isBusy(episodeId)) return false;

    state = state.copyWith(ops: {...state.ops, episodeId: DownloadOp.removing});
    try {
      final repo = ref.read(podcastRepositoryProvider);
      await repo.toggleDownload(episodeId);
      if (!_isCurrent(generation)) return false;
      await _load();
      return _isCurrent(generation);
    } catch (_) {
      if (!_isCurrent(generation)) return false;
      state = state.copyWith(
        ops: {...state.ops}..remove(episodeId),
        error: () => 'Could not remove this download.',
      );
      return false;
    }
  }
}
