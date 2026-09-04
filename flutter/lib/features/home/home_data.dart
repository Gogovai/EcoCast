import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/platform_icon.dart';

// ═══════════════════════════════════════════════════════════════════
// Temporary mock data for the Home screen.
//
// Mirrors the React source of truth (`src/App.tsx` — PODCASTS, CREATORS,
// HERO_ITEMS, home category tiles). No APIs are connected yet; these
// constants are replaced by real repositories when data lands.
// ═══════════════════════════════════════════════════════════════════

class Podcast {
  const Podcast({
    required this.id,
    required this.title,
    required this.creator,
    required this.creatorAvatar,
    required this.cover,
    required this.duration,
    required this.category,
    required this.plays,
    required this.isLive,
    required this.episodes,
    required this.description,
    this.creatorUsername = '',
  });

  final int id;
  final String title;
  final String creator;
  final String creatorAvatar;
  final String cover;
  final String duration;
  final String category;
  final String plays;
  final bool isLive;
  final int episodes;
  final String description;

  /// Username of the podcast's creator (no `@`) — used to open the creator's
  /// public profile instead of the signed-in user's own profile.
  final String creatorUsername;

  /// Serializes for the offline cache (search results / trending shelves).
  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'creator': creator,
        'creator_avatar': creatorAvatar,
        'cover': cover,
        'duration': duration,
        'category': category,
        'plays': plays,
        'is_live': isLive,
        'episodes': episodes,
        'description': description,
        'creator_username': creatorUsername,
      };

  factory Podcast.fromJson(Map<String, dynamic> json) => Podcast(
        id: (json['id'] as num?)?.toInt() ?? 0,
        title: json['title'] as String? ?? '',
        creator: json['creator'] as String? ?? '',
        creatorAvatar: json['creator_avatar'] as String? ?? '',
        cover: json['cover'] as String? ?? '',
        duration: json['duration'] as String? ?? '',
        category: json['category'] as String? ?? '',
        plays: json['plays'] as String? ?? '',
        isLive: json['is_live'] as bool? ?? false,
        episodes: (json['episodes'] as num?)?.toInt() ?? 0,
        description: json['description'] as String? ?? '',
        creatorUsername: json['creator_username'] as String? ?? '',
      );
}

class Creator {
  const Creator({
    required this.id,
    required this.name,
    required this.handle,
    required this.avatar,
    required this.followers,
    required this.category,
    required this.verified,
    required this.podcasts,
  });

  final int id;
  final String name;
  final String handle;
  final String avatar;
  final String followers;
  final String category;
  final bool verified;
  final int podcasts;

  /// Serializes for the offline cache (search results / trending shelves).
  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'handle': handle,
        'avatar': avatar,
        'followers': followers,
        'category': category,
        'verified': verified,
        'podcasts': podcasts,
      };

  factory Creator.fromJson(Map<String, dynamic> json) => Creator(
        id: (json['id'] as num?)?.toInt() ?? 0,
        name: json['name'] as String? ?? '',
        handle: json['handle'] as String? ?? '',
        avatar: json['avatar'] as String? ?? '',
        followers: json['followers'] as String? ?? '',
        category: json['category'] as String? ?? '',
        verified: json['verified'] as bool? ?? false,
        podcasts: (json['podcasts'] as num?)?.toInt() ?? 0,
      );
}

class HeroItem {
  const HeroItem({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.cover,
    required this.badge,
    required this.badgeColor,
    required this.gradientFrom,
    required this.gradientTo,
  });

  final int id;
  final String title;
  final String subtitle;
  final String cover;
  final String badge;
  final Color badgeColor;
  final Color gradientFrom;
  final Color gradientTo;
}

class HomeCategory {
  const HomeCategory({
    required this.label,
    required this.icon,
    required this.color,
  });

  final String label;
  final AppIcon icon;
  final Color color;
}

/// React `PODCASTS`.
const List<Podcast> mockPodcasts = [
  Podcast(
    id: 1,
    title: 'The Future of AI',
    creator: 'Sarah Chen',
    creatorAvatar: '1494790108377-be9c29b29330',
    cover: '1724185773486-0b39642e607e',
    duration: '42 min',
    category: 'Technology',
    plays: '2.4M',
    isLive: false,
    episodes: 84,
    description:
        'Exploring the cutting edge of artificial intelligence, machine learning, and what it means for our future.',
  ),
  Podcast(
    id: 2,
    title: 'Mindful Mornings',
    creator: 'James Wilson',
    creatorAvatar: '1507003211169-0a1dd7228f2d',
    cover: '1736176421274-546a4eaf57d6',
    duration: '28 min',
    category: 'Health',
    plays: '1.8M',
    isLive: false,
    episodes: 136,
    description:
        'Start every day with intention, clarity, and a calm mind. Meditations and conversations for modern wellness.',
  ),
  Podcast(
    id: 3,
    title: 'Startup Stories',
    creator: 'Priya Nair',
    creatorAvatar: '1438761681033-6461ffad8d80',
    cover: '1687618084591-8523977ae737',
    duration: '55 min',
    category: 'Business',
    plays: '3.1M',
    isLive: true,
    episodes: 52,
    description:
        'Raw, unfiltered stories from founders who built something from nothing—and lived to tell the tale.',
  ),
  Podcast(
    id: 4,
    title: 'Deep Space Lore',
    creator: 'Marcus Reed',
    creatorAvatar: '1500648767791-00dcc994a43e',
    cover: '1668018193167-570b148406ba',
    duration: '38 min',
    category: 'Science',
    plays: '980K',
    isLive: false,
    episodes: 29,
    description:
        'Journeying to the edges of the known universe through storytelling, science, and imagination.',
  ),
  Podcast(
    id: 5,
    title: 'Stand-Up Hour',
    creator: 'Kenji Tanaka',
    creatorAvatar: '1472099645785-5658abf4ff4e',
    cover: '1780723131317-d758e61afd26',
    duration: '60 min',
    category: 'Comedy',
    plays: '4.2M',
    isLive: true,
    episodes: 220,
    description:
        'The best comedians on the planet, live and unscripted. Laugh until it hurts.',
  ),
  Podcast(
    id: 6,
    title: 'Finance Unlocked',
    creator: 'Amara Osei',
    creatorAvatar: '1619895862022-09114b41f16f',
    cover: '1668018193167-570b148406ba',
    duration: '45 min',
    category: 'Finance',
    plays: '1.3M',
    isLive: false,
    episodes: 67,
    description:
        'Breaking down complex financial concepts into actionable advice for every income level.',
  ),
];

/// React `CREATORS`.
const List<Creator> mockCreators = [
  Creator(
    id: 1,
    name: 'Sarah Chen',
    handle: '@sarahchen',
    avatar: '1494790108377-be9c29b29330',
    followers: '48.2K',
    category: 'Technology',
    verified: true,
    podcasts: 3,
  ),
  Creator(
    id: 2,
    name: 'James Wilson',
    handle: '@jameswilson',
    avatar: '1507003211169-0a1dd7228f2d',
    followers: '32.7K',
    category: 'Health',
    verified: true,
    podcasts: 2,
  ),
  Creator(
    id: 3,
    name: 'Priya Nair',
    handle: '@priyanair',
    avatar: '1438761681033-6461ffad8d80',
    followers: '61.4K',
    category: 'Business',
    verified: false,
    podcasts: 5,
  ),
  Creator(
    id: 4,
    name: 'Marcus Reed',
    handle: '@marcusreed',
    avatar: '1500648767791-00dcc994a43e',
    followers: '28.9K',
    category: 'Science',
    verified: true,
    podcasts: 1,
  ),
  Creator(
    id: 5,
    name: 'Kenji Tanaka',
    handle: '@kenjit',
    avatar: '1472099645785-5658abf4ff4e',
    followers: '91.3K',
    category: 'Comedy',
    verified: true,
    podcasts: 4,
  ),
];

/// React `HERO_ITEMS`.
const List<HeroItem> mockHeroItems = [
  HeroItem(
    id: 1,
    title: 'The AI Revolution',
    subtitle: 'Sarah Chen · Technology',
    cover: '1724185773486-0b39642e607e',
    badge: 'Trending',
    badgeColor: AppColors.indigo,
    gradientFrom: Color(0x001A1A1A),
    gradientTo: Color(0xEB141414),
  ),
  HeroItem(
    id: 2,
    title: 'Tech Founders Live',
    subtitle: 'Priya Nair · 1,247 listening',
    cover: '1687618084591-8523977ae737',
    badge: 'LIVE',
    badgeColor: AppColors.coral,
    gradientFrom: Color(0x001A1A1A),
    gradientTo: Color(0xEB16100C),
  ),
  HeroItem(
    id: 3,
    title: 'Mindful Mornings',
    subtitle: 'James Wilson · Health',
    cover: '1736176421274-546a4eaf57d6',
    badge: 'Featured',
    badgeColor: AppColors.eco,
    gradientFrom: Color(0x001A1A1A),
    gradientTo: Color(0xEB16140F),
  ),
  HeroItem(
    id: 4,
    title: 'Comedy After Dark',
    subtitle: 'Kenji Tanaka · 892 listening',
    cover: '1780723131317-d758e61afd26',
    badge: 'LIVE',
    badgeColor: AppColors.coral,
    gradientFrom: Color(0x001A1A1A),
    gradientTo: Color(0xEB16100C),
  ),
];

/// Home "Browse Categories" tiles (React inline array).
const List<HomeCategory> mockHomeCategories = [
  HomeCategory(
    label: 'Technology',
    icon: AppIcon(Icons.laptop_mac_rounded, cupertino: CupertinoIcons.desktopcomputer),
    color: AppColors.indigo,
  ),
  HomeCategory(
    label: 'Health',
    icon: AppIcon(Icons.self_improvement_rounded),
    color: AppColors.eco,
  ),
  HomeCategory(
    label: 'Business',
    icon: AppIcon(Icons.show_chart_rounded, cupertino: CupertinoIcons.chart_bar_alt_fill),
    color: AppColors.amber,
  ),
  HomeCategory(
    label: 'Comedy',
    icon: AppIcon(Icons.sentiment_very_satisfied_rounded, cupertino: CupertinoIcons.smiley),
    color: AppColors.coral,
  ),
  HomeCategory(
    label: 'Science',
    icon: AppIcon(Icons.science_rounded),
    color: AppColors.purple,
  ),
  HomeCategory(
    label: 'Finance',
    icon: AppIcon(Icons.attach_money_rounded, cupertino: CupertinoIcons.money_dollar),
    color: AppColors.emerald,
  ),
];
