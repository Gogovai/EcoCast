import '../home/home_data.dart';
import 'live_data.dart';

// ═══════════════════════════════════════════════════════════════════
// Live Discovery data models.
//
// Provides rich discovery sections with curated room lists, each room
// carrying host info, verified status, live duration, listener count,
// and category — driving the premium glass card grid.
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

// ═══════════════════════════════════════════════════════════════════
// Mock discovery data — 12 sections, 40+ rooms.
// ═══════════════════════════════════════════════════════════════════

/// Featured Live section.
LiveDiscoverySection get featuredLive => LiveDiscoverySection(
      id: 'featured',
      title: 'Featured Live',
      icon: '🔥',
      layout: LiveSectionLayout.horizontal,
      rooms: [
        DiscoveryRoom(
          id: 1,
          title: 'Tech Founders Live',
          host: mockCreators[2],
          category: 'Business',
          listeners: 1247,
          duration: '42m',
          isVerified: true,
          isTrending: true,
        ),
        DiscoveryRoom(
          id: 2,
          title: 'AI in 2026: Live Q&A',
          host: mockCreators[0],
          category: 'Technology',
          listeners: 892,
          duration: '1h 12m',
          isVerified: true,
        ),
        DiscoveryRoom(
          id: 4,
          title: 'Comedy After Dark',
          host: mockCreators[4],
          category: 'Entertainment',
          listeners: 2384,
          duration: '28m',
          isVerified: false,
          isTrending: true,
        ),
        DiscoveryRoom(
          id: 7,
          title: 'Worship Night Live',
          host: mockCreators[3],
          category: 'Christian',
          listeners: 3120,
          duration: '1h 5m',
          isVerified: true,
        ),
      ],
    );

/// Trending section.
LiveDiscoverySection get trending => LiveDiscoverySection(
      id: 'trending',
      title: 'Trending',
      icon: '📈',
      layout: LiveSectionLayout.horizontal,
      rooms: [
        DiscoveryRoom(
          id: 4,
          title: 'Comedy After Dark',
          host: mockCreators[4],
          category: 'Entertainment',
          listeners: 2384,
          duration: '28m',
          isVerified: false,
          isTrending: true,
        ),
        DiscoveryRoom(
          id: 7,
          title: 'Worship Night Live',
          host: mockCreators[3],
          category: 'Christian',
          listeners: 3120,
          duration: '1h 5m',
          isVerified: true,
          isTrending: true,
        ),
        DiscoveryRoom(
          id: 10,
          title: 'NBA Finals Watch Party',
          host: mockCreators[1],
          category: 'Sports',
          listeners: 4521,
          duration: '55m',
          isVerified: true,
          isTrending: true,
        ),
      ],
    );

/// Music section.
LiveDiscoverySection get music => LiveDiscoverySection(
      id: 'music',
      title: 'Music',
      icon: '🎵',
      layout: LiveSectionLayout.grid,
      rooms: [
        DiscoveryRoom(
          id: 11,
          title: 'Acoustic Session',
          host: mockCreators[3],
          category: 'Music',
          listeners: 876,
          duration: '35m',
          isVerified: true,
        ),
        DiscoveryRoom(
          id: 12,
          title: 'Beat Making Live',
          host: mockCreators[0],
          category: 'Music',
          listeners: 543,
          duration: '1h 20m',
          isVerified: false,
        ),
        DiscoveryRoom(
          id: 13,
          title: 'Jazz Lounge',
          host: mockCreators[2],
          category: 'Music',
          listeners: 1205,
          duration: '48m',
          isVerified: true,
        ),
        DiscoveryRoom(
          id: 14,
          title: 'EDM Production',
          host: mockCreators[4],
          category: 'Music',
          listeners: 678,
          duration: '22m',
          isVerified: false,
        ),
      ],
    );

/// Christian section.
LiveDiscoverySection get christian => LiveDiscoverySection(
      id: 'christian',
      title: 'Christian',
      icon: '✝️',
      layout: LiveSectionLayout.horizontal,
      rooms: [
        DiscoveryRoom(
          id: 7,
          title: 'Worship Night Live',
          host: mockCreators[3],
          category: 'Christian',
          listeners: 3120,
          duration: '1h 5m',
          isVerified: true,
        ),
        DiscoveryRoom(
          id: 15,
          title: 'Bible Study Hour',
          host: mockCreators[1],
          category: 'Christian',
          listeners: 1890,
          duration: '1h 30m',
          isVerified: true,
        ),
        DiscoveryRoom(
          id: 16,
          title: 'Prayer & Devotion',
          host: mockCreators[3],
          category: 'Christian',
          listeners: 2340,
          duration: '45m',
          isVerified: false,
        ),
      ],
    );

/// Business section.
LiveDiscoverySection get business => LiveDiscoverySection(
      id: 'business',
      title: 'Business',
      icon: '💼',
      layout: LiveSectionLayout.horizontal,
      rooms: [
        DiscoveryRoom(
          id: 1,
          title: 'Tech Founders Live',
          host: mockCreators[2],
          category: 'Business',
          listeners: 1247,
          duration: '42m',
          isVerified: true,
          isTrending: true,
        ),
        DiscoveryRoom(
          id: 6,
          title: 'Finance Hour',
          host: mockCreators[2],
          category: 'Finance',
          listeners: 1320,
          duration: '1h 15m',
          isVerified: true,
        ),
        DiscoveryRoom(
          id: 17,
          title: 'Startup Pitch Practice',
          host: mockCreators[0],
          category: 'Business',
          listeners: 567,
          duration: '30m',
          isVerified: false,
        ),
      ],
    );

/// Technology section.
LiveDiscoverySection get technology => LiveDiscoverySection(
      id: 'technology',
      title: 'Technology',
      icon: '💻',
      layout: LiveSectionLayout.grid,
      rooms: [
        DiscoveryRoom(
          id: 2,
          title: 'AI in 2026: Live Q&A',
          host: mockCreators[0],
          category: 'Technology',
          listeners: 892,
          duration: '1h 12m',
          isVerified: true,
        ),
        DiscoveryRoom(
          id: 5,
          title: 'Deep Space Live',
          host: mockCreators[3],
          category: 'Science',
          listeners: 764,
          duration: '55m',
          isVerified: true,
        ),
        DiscoveryRoom(
          id: 18,
          title: 'Code Review Session',
          host: mockCreators[1],
          category: 'Technology',
          listeners: 423,
          duration: '1h 40m',
          isVerified: false,
        ),
        DiscoveryRoom(
          id: 19,
          title: 'Cybersecurity Talk',
          host: mockCreators[4],
          category: 'Technology',
          listeners: 891,
          duration: '38m',
          isVerified: true,
        ),
      ],
    );

/// Education section.
LiveDiscoverySection get education => LiveDiscoverySection(
      id: 'education',
      title: 'Education',
      icon: '📚',
      layout: LiveSectionLayout.horizontal,
      rooms: [
        DiscoveryRoom(
          id: 20,
          title: 'Physics Made Easy',
          host: mockCreators[1],
          category: 'Education',
          listeners: 1567,
          duration: '1h 5m',
          isVerified: true,
        ),
        DiscoveryRoom(
          id: 21,
          title: 'Language Learning',
          host: mockCreators[4],
          category: 'Education',
          listeners: 987,
          duration: '42m',
          isVerified: false,
        ),
        DiscoveryRoom(
          id: 22,
          title: 'History Deep Dive',
          host: mockCreators[3],
          category: 'Education',
          listeners: 1234,
          duration: '1h 20m',
          isVerified: true,
        ),
      ],
    );

/// Sports section.
LiveDiscoverySection get sports => LiveDiscoverySection(
      id: 'sports',
      title: 'Sports',
      icon: '⚽',
      layout: LiveSectionLayout.grid,
      rooms: [
        DiscoveryRoom(
          id: 10,
          title: 'NBA Finals Watch Party',
          host: mockCreators[1],
          category: 'Sports',
          listeners: 4521,
          duration: '55m',
          isVerified: true,
          isTrending: true,
        ),
        DiscoveryRoom(
          id: 23,
          title: 'Soccer Analysis',
          host: mockCreators[4],
          category: 'Sports',
          listeners: 2345,
          duration: '1h 10m',
          isVerified: false,
        ),
        DiscoveryRoom(
          id: 24,
          title: 'Fitness Challenge',
          host: mockCreators[2],
          category: 'Sports',
          listeners: 1890,
          duration: '35m',
          isVerified: true,
        ),
        DiscoveryRoom(
          id: 25,
          title: 'Tennis Grand Slam',
          host: mockCreators[0],
          category: 'Sports',
          listeners: 3456,
          duration: '2h 15m',
          isVerified: true,
        ),
      ],
    );

/// Entertainment section.
LiveDiscoverySection get entertainment => LiveDiscoverySection(
      id: 'entertainment',
      title: 'Entertainment',
      icon: '🎬',
      layout: LiveSectionLayout.horizontal,
      rooms: [
        DiscoveryRoom(
          id: 4,
          title: 'Comedy After Dark',
          host: mockCreators[4],
          category: 'Entertainment',
          listeners: 2384,
          duration: '28m',
          isVerified: false,
          isTrending: true,
        ),
        DiscoveryRoom(
          id: 26,
          title: 'Movie Review Night',
          host: mockCreators[3],
          category: 'Entertainment',
          listeners: 1567,
          duration: '1h 30m',
          isVerified: true,
        ),
        DiscoveryRoom(
          id: 27,
          title: 'Stand-Up Showcase',
          host: mockCreators[1],
          category: 'Entertainment',
          listeners: 2890,
          duration: '45m',
          isVerified: false,
        ),
      ],
    );

/// Following section.
LiveDiscoverySection get following => LiveDiscoverySection(
      id: 'following',
      title: 'Following',
      icon: '👥',
      layout: LiveSectionLayout.horizontal,
      rooms: [
        DiscoveryRoom(
          id: 1,
          title: 'Tech Founders Live',
          host: mockCreators[2],
          category: 'Business',
          listeners: 1247,
          duration: '42m',
          isVerified: true,
          isFollowing: true,
        ),
        DiscoveryRoom(
          id: 2,
          title: 'AI in 2026: Live Q&A',
          host: mockCreators[0],
          category: 'Technology',
          listeners: 892,
          duration: '1h 12m',
          isVerified: true,
          isFollowing: true,
        ),
      ],
    );

/// Nearby section.
LiveDiscoverySection get nearby => LiveDiscoverySection(
      id: 'nearby',
      title: 'Nearby',
      icon: '📍',
      layout: LiveSectionLayout.horizontal,
      rooms: [
        DiscoveryRoom(
          id: 3,
          title: 'Mindful Mornings Live',
          host: mockCreators[1],
          category: 'Health',
          listeners: 1051,
          duration: '1h 8m',
          isVerified: true,
        ),
        DiscoveryRoom(
          id: 28,
          title: 'Local Music Jam',
          host: mockCreators[4],
          category: 'Music',
          listeners: 234,
          duration: '25m',
          isVerified: false,
        ),
      ],
    );

/// Recommended section.
LiveDiscoverySection get recommended => LiveDiscoverySection(
      id: 'recommended',
      title: 'Recommended',
      icon: '✨',
      layout: LiveSectionLayout.grid,
      rooms: [
        DiscoveryRoom(
          id: 5,
          title: 'Deep Space Live',
          host: mockCreators[3],
          category: 'Science',
          listeners: 764,
          duration: '55m',
          isVerified: true,
        ),
        DiscoveryRoom(
          id: 13,
          title: 'Jazz Lounge',
          host: mockCreators[2],
          category: 'Music',
          listeners: 1205,
          duration: '48m',
          isVerified: true,
        ),
        DiscoveryRoom(
          id: 20,
          title: 'Physics Made Easy',
          host: mockCreators[1],
          category: 'Education',
          listeners: 1567,
          duration: '1h 5m',
          isVerified: true,
        ),
        DiscoveryRoom(
          id: 26,
          title: 'Movie Review Night',
          host: mockCreators[3],
          category: 'Entertainment',
          listeners: 1567,
          duration: '1h 30m',
          isVerified: true,
        ),
      ],
    );

/// All discovery sections in display order.
List<LiveDiscoverySection> get allDiscoverySections => [
      featuredLive,
      trending,
      music,
      christian,
      business,
      technology,
      education,
      sports,
      entertainment,
      following,
      nearby,
      recommended,
    ];
