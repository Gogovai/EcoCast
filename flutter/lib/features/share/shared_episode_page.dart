import '../../core/widgets/skeleton.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/ecocast.dart' show artworkUrl;
import '../../core/router/app_routes.dart';
import '../player/player_provider.dart';
import '../../repositories/podcast_repository.dart';

/// Resolves the stable public episode ID in links such as
/// https://ecocast.vercel.app/episode/49. Shared URLs must not depend on an
/// in-memory PlayerRouteArgs value that disappears after a cold start.
final sharedEpisodeProvider = FutureProvider.family<NewEpisodeEntry?, int>(
  (ref, publicId) async {
    if (publicId <= 0) return null;
    final repository = ref.watch(podcastRepositoryProvider);
    if (repository is SupabasePodcastRepository) {
      return repository.getPublishedEpisodeForPlayback(publicId);
    }
    // Compatible with the repository abstraction in demo and widget tests.
    final recent = await repository.getNewEpisodes(limit: 100);
    for (final entry in recent) {
      if (entry.episode.id == publicId) return entry;
    }
    return null;
  },
);

class SharedEpisodePage extends ConsumerWidget {
  const SharedEpisodePage({
    super.key,
    required this.publicId,
    this.initialPositionSeconds = 0,
  });

  final int publicId;
  final int initialPositionSeconds;

  Future<void> _openPlayback(BuildContext context, WidgetRef ref, NewEpisodeEntry entry) async {
    if (initialPositionSeconds > 0) {
      await ref.read(playerProvider.notifier).resumeFrom(
        entry.podcast,
        entry.episode,
        Duration(seconds: initialPositionSeconds.clamp(0, 86400).toInt()),
      );
    } else {
      await ref.read(playerProvider.notifier).start(entry.podcast, entry.episode);
    }
    if (context.mounted) context.push(AppRoutes.player);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final episode = ref.watch(sharedEpisodeProvider(publicId));
    return Scaffold(
      appBar: AppBar(title: const Text('EcoCast episode')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: episode.when(
            loading: () => const SkeletonBusy(),
            error: (_, _) => _Message(
              message: 'Could not load this episode. Check your connection.',
              onRetry: () => ref.invalidate(sharedEpisodeProvider(publicId)),
            ),
            data: (entry) {
              if (entry == null) {
                return _Message(
                  message: 'This episode is unavailable or is not published.',
                  onRetry: () => ref.invalidate(sharedEpisodeProvider(publicId)),
                );
              }
              final cover = entry.episode.artworkUrl ?? entry.podcast.cover;
              return SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (cover.isNotEmpty)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: AspectRatio(
                          aspectRatio: 1,
                          child: Image.network(
                            artworkUrl(cover, width: 520),
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) =>
                                const Center(child: Icon(Icons.podcasts, size: 64)),
                          ),
                        ),
                      ),
                    const SizedBox(height: 24),
                    Text(
                      entry.episode.title,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      entry.podcast.id == 0
                          ? entry.podcast.creator
                          : entry.podcast.title,
                      textAlign: TextAlign.center,
                    ),
                    if ((entry.episode.description ?? '').isNotEmpty) ...[
                      const SizedBox(height: 16),
                      Text(
                        entry.episode.description!,
                        textAlign: TextAlign.center,
                      ),
                    ],
                    const SizedBox(height: 24),
                    FilledButton.icon(
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: const Text('Play episode'),
                      onPressed: () => _openPlayback(context, ref, entry),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(24),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(message, textAlign: TextAlign.center),
        const SizedBox(height: 16),
        TextButton.icon(
          onPressed: onRetry,
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('Retry'),
        ),
      ],
    ),
  );
}
