/// Bridge utilities that let the new EcoCast UI render data coming from the
/// shared Supabase data layer (repositories / providers).
///
/// The repositories return artwork as bare Unsplash photo ids (the legacy UI
/// built URLs from ids); the new UI's [ArtworkImage] takes full URLs, so this
/// helper expands ids and passes real URLs through untouched.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/router/app_routes.dart';
import '../features/home/home_data.dart';
import '../features/player/player_provider.dart';
import '../screens/player_screen.dart' show PlayerRouteArgs;
import '../features/podcast/podcast_data.dart';

/// Expands a bare Unsplash photo id into a displayable URL. Full
/// `http(s)://` URLs (Supabase Storage objects, pravatar, …) pass through.
String artworkUrl(String idOrUrl, {int width = 400}) {
  final v = idOrUrl.trim();
  if (v.isEmpty) return '';
  if (v.startsWith('http://') || v.startsWith('https://')) return v;
  return 'https://images.unsplash.com/photo-$v?q=80&w=$width&auto=format&fit=crop';
}

/// Avatar variant of [artworkUrl].
String avatarUrl(String idOrUrl, {int width = 100}) =>
    artworkUrl(idOrUrl, width: width);

/// Formats an integer count compactly — `1200` → `1.2k`.
String compactCount(int count) {
  if (count >= 1000000) return '${(count / 1000000).toStringAsFixed(1)}M';
  if (count >= 1000) return '${(count / 1000).toStringAsFixed(1)}k';
  return '$count';
}

/// `0:00` / `12:34` / `1:02:03` clock label for a duration in seconds.
String clockLabel(int seconds) {
  final s = seconds < 0 ? 0 : seconds;
  final h = s ~/ 3600;
  final m = (s % 3600) ~/ 60;
  final sec = s % 60;
  String two(int n) => n.toString().padLeft(2, '0');
  return h > 0 ? '$h:${two(m)}:${two(sec)}' : '$m:${two(sec)}';
}

/// Relative time label ("2h ago", "Yesterday", …) from the notification
/// repositories' pre-formatted string or a raw [DateTime].
String relativeTime(DateTime? date, String fallback) {
  if (date == null) return fallback;
  final diff = DateTime.now().difference(date);
  if (diff.inMinutes < 1) return 'just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  if (diff.inDays == 1) return 'Yesterday';
  if (diff.inDays < 7) return '${diff.inDays}d ago';
  if (diff.inDays < 30) return '${(diff.inDays / 7).round()}w ago';
  return '${(diff.inDays / 30).round()}mo ago';
}

/// Starts playback of [episode] (from [podcast]) through the shared player
/// provider. Playback happens in place — the persistent mini player appears
/// (tapping it opens the full player). No navigation is performed.
Future<void> playEpisode(
  BuildContext context,
  WidgetRef ref,
  Podcast podcast,
  Episode episode,
) async {
  await ref.read(playerProvider.notifier).start(podcast, episode);
}

/// Starts playback and opens the full player screen. Use only when the user
/// explicitly asked to open the player (e.g. tapping the mini player); plain
/// play actions should call [playEpisode] to keep the user on screen.
Future<void> playEpisodeAndOpen(
  BuildContext context,
  WidgetRef ref,
  Podcast podcast,
  Episode episode,
) async {
  await playEpisode(context, ref, podcast, episode);
  if (context.mounted) {
    context.push(AppRoutes.player, extra: PlayerRouteArgs(
      podcast: podcast,
      episode: episode,
    ));
  }
}
