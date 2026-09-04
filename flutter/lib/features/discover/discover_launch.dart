import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A one-shot instruction for opening the Discover tab in a specific state,
/// set by the Home dashboard (\"See All\" actions, category tiles, search)
/// and consumed + cleared by [DiscoverPage].
class DiscoverLaunch {
  const DiscoverLaunch({
    this.category,
    this.query,
    this.trending = false,
    this.creators = false,
  });

  /// Category chip to select (e.g. 'Technology'). Clears the search.
  final String? category;

  /// Search query to prefill and run (backend search).
  final String? query;

  /// True → the grid shows the trending feed instead of the full catalog.
  final bool trending;

  /// True → scroll straight to the Popular Creators section.
  final bool creators;

  bool get isEmpty =>
      category == null &&
      trending == false &&
      creators == false &&
      (query == null || query!.trim().isEmpty);
}

/// Mutable holder for the one-shot launch state (Riverpod 3 — no
/// StateProvider). Home sets it before navigating; DiscoverPage consumes it
/// once and clears it.
class DiscoverLaunchNotifier extends Notifier<DiscoverLaunch?> {
  @override
  DiscoverLaunch? build() => null;

  void launch(DiscoverLaunch value) => state = value;

  void clear() => state = null;
}

/// One-shot launch state for the Discover tab.
final discoverLaunchProvider =
    NotifierProvider<DiscoverLaunchNotifier, DiscoverLaunch?>(
  DiscoverLaunchNotifier.new,
);
