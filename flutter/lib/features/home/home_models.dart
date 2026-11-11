/// Models owned by the Home dashboard that bridge between shared repository
/// types ([Podcast], [Creator]) and data only Home needs (the signed-in
/// user's dashboard identity and a lightweight live-room row).
library;

import 'home_data.dart';

/// The signed-in user's Home-dashboard identity, fetched from the database
/// (`users` + `profiles` + `creator_profiles`) — never hard-coded.
class HomeUserInfo {
  const HomeUserInfo({
    required this.displayName,
    required this.username,
    required this.avatarUrl,
    required this.isCreator,
    required this.isVerified,
  });

  final String displayName;
  final String username;
  final String avatarUrl;
  final bool isCreator;
  final bool isVerified;

  HomeUserInfo copyWith({
    String? displayName,
    String? username,
    String? avatarUrl,
    bool? isCreator,
    bool? isVerified,
  }) {
    return HomeUserInfo(
      displayName: displayName ?? this.displayName,
      username: username ?? this.username,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      isCreator: isCreator ?? this.isCreator,
      isVerified: isVerified ?? this.isVerified,
    );
  }
}

/// A lightweight live room row for the Home \"Live Now\" section (realtime
/// driven). Kept separate from the Live module's [LiveRoom] so the Home
/// section can order rooms by follows without touching the Live module.
class HomeLiveRoom {
  const HomeLiveRoom({
    required this.id,
    required this.title,
    required this.hostId,
    required this.hostName,
    required this.hostAvatar,
    required this.category,
    required this.listeners,
    this.coverUrl,
    this.description = '',
  });

  final int id;
  final String title;
  /// Creator-provided live-room summary, used on Discover cards.
  final String description;
  final String hostId;
  final String hostName;
  final String hostAvatar;
  final String category;
  final int listeners;

  /// Room banner (`live_audio_rooms."CoverImageUrl"`) — drives the live
  /// room backdrop when entering from Home.
  final String? coverUrl;

  /// Stable identity across realtime refreshes.
  String get cacheKey => 'room-$id';
}

/// Creator card shown in \"Popular Creators\" — [Creator] with the raw
/// numeric metrics the backend ranking returns (kept on the model so the UI
/// can show real counts instead of formatting them away).
class PopularCreator {
  const PopularCreator({
    required this.creator,
    required this.followers,
    required this.plays,
  });

  final Creator creator;
  final int followers;
  final int plays;
}
