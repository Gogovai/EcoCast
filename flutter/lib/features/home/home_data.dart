import 'package:flutter/material.dart';

import '../../core/services/content_filter.dart' show AgeRating;
import '../../core/widgets/platform_icon.dart';

// ═══════════════════════════════════════════════════════════════════
// Home data models.
//
// Model classes only — no mock data constants. Production data comes
// from Supabase repositories.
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
    this.creatorId = '',
    this.creatorUsername = '',
    this.ageRating = AgeRating.general,
    this.isExplicit = false,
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
  final String creatorId;
  final String creatorUsername;
  final AgeRating ageRating;
  final bool isExplicit;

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
    'creator_id': creatorId,
    'creator_username': creatorUsername,
    'age_rating': ageRating.name,
    'is_explicit': isExplicit,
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
    creatorId: json['creator_id'] as String? ?? '',
    creatorUsername: json['creator_username'] as String? ?? '',
    ageRating: AgeRating.values.firstWhere(
      (rating) => rating.name == json['age_rating'],
      orElse: () => AgeRating.general,
    ),
    isExplicit: json['is_explicit'] as bool? ?? false,
  );
}

class Creator {
  const Creator({
    this.userId = '',
    required this.id,
    required this.name,
    required this.handle,
    required this.avatar,
    required this.followers,
    required this.category,
    required this.verified,
    required this.podcasts,
  });

  final String userId;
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
    'user_id': userId,
    'handle': handle,
    'avatar': avatar,
    'followers': followers,
    'category': category,
    'verified': verified,
    'podcasts': podcasts,
  };

  factory Creator.fromJson(Map<String, dynamic> json) => Creator(
    userId: json['user_id'] as String? ?? '',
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
    this.creatorId = '',
    required this.subtitle,
    required this.cover,
    required this.badge,
    required this.badgeColor,
    required this.gradientFrom,
    required this.gradientTo,
  });

  final int id;
  final String title;
  final String creatorId;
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
