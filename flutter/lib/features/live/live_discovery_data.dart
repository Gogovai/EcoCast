import '../home/home_data.dart';
import 'live_data.dart';

// ═══════════════════════════════════════════════════════════════════
// Live Discovery data models.
//
// Provides discovery section structure with curated room lists, each room
// carrying host info, verified status, live duration, listener count,
// and category — driving the premium glass card grid.
// Sections are built dynamically from the live repository at runtime.
// ═══════════════════════════════════════════════════════════════════

/// A discovery section with a title, icon, and curated room list.
class LiveDiscoverySection {
  const LiveDiscoverySection({
    required this.id,
    required this.title,
    required this.icon,
    required this.rooms,
    this.layout = LiveSectionLayout.horizontal,
  });

  final String id;
  final String title;
  final String icon; // emoji or icon code point
  final List<DiscoveryRoom> rooms;
  final LiveSectionLayout layout;
}

/// Layout mode for a discovery section.
enum LiveSectionLayout {
  /// Horizontal scrollable row of cards.
  horizontal,

  /// Responsive 2-column grid.
  grid,
}

/// A live room in the discovery view — enriched with metadata for cards.
class DiscoveryRoom {
  const DiscoveryRoom({
    required this.id,
    required this.title,
    this.description = '',
    required this.host,
    required this.category,
    required this.listeners,
    required this.duration,
    required this.isVerified,
    this.coverUrl,
    this.isTrending = false,
    this.isFollowing = false,
    this.gradient,
  });

  final int id;
  final String title;
  final String description;
  final Creator host;
  final String category;
  final int listeners;
  final String duration; // e.g. "42m", "1h 12m"
  final bool isVerified;
  final String? coverUrl;
  final bool isTrending;
  final bool isFollowing;

  /// Optional gradient for the card background.
  final List<LiveCardGradient>? gradient;

  /// Convert to a LiveRoom for navigation.
  LiveRoom toLiveRoom() => LiveRoom(
        id: id,
        title: title,
        description: description,
        host: host,
        category: category,
        listeners: listeners.toString(),
        pinnedMessage: '',
        coverUrl: coverUrl,
      );
}

/// Gradient pair for card backgrounds.
class LiveCardGradient {
  const LiveCardGradient({required this.start, required this.end});

  final int start; // ARGB int
  final int end;

  List<List<int>> get colors => [
        [start >> 16 & 0xFF, start >> 8 & 0xFF, start & 0xFF],
        [end >> 16 & 0xFF, end >> 8 & 0xFF, end & 0xFF],
      ];
}
