import 'package:flutter/material.dart';

/// Wraps an animation [duration] so it respects the user's
/// "Reduce motion" accessibility setting.
///
/// When the system prefers reduced motion, animations are clamped to
/// [minDuration] (default 1 ms, effectively instant) so the UI still
/// transitions but without the full animation.
Duration reduceMotion(BuildContext context, Duration duration, {
  Duration minDuration = const Duration(milliseconds: 1),
}) {
  if (MediaQuery.of(context).disableAnimations) return minDuration;
  return duration;
}

/// Semantic label for a typical icon-only button, derived from the icon
/// (e.g., Icons.arrow_back_rounded → "Back").
///
/// Falls back to [fallback] if the icon is not in the known list.
String iconSemantics(IconData icon, {String fallback = 'Button'}) {
  // Common icon → label mappings used across the app.
  // Note: IconData overrides ==, so this must be a non-const map.
  final map = <IconData, String>{
    Icons.arrow_back_rounded: 'Back',
    Icons.close_rounded: 'Close',
    Icons.search_rounded: 'Search',
    Icons.notifications_none_rounded: 'Notifications',
    Icons.account_balance_wallet_outlined: 'Wallet',
    Icons.settings_rounded: 'Settings',
    Icons.ios_share_rounded: 'Share',
    Icons.bookmark_border_rounded: 'Bookmark',
    Icons.bookmark_rounded: 'Bookmarked',
    Icons.favorite_border_rounded: 'Like',
    Icons.favorite_rounded: 'Liked',
    Icons.download_rounded: 'Download',
    Icons.download_done_rounded: 'Downloaded',
    Icons.play_arrow_rounded: 'Play',
    Icons.pause_rounded: 'Pause',
    Icons.skip_previous_rounded: 'Skip back',
    Icons.skip_next_rounded: 'Skip forward',
    Icons.shuffle_rounded: 'Shuffle',
    Icons.repeat_rounded: 'Repeat',
    Icons.more_horiz_rounded: 'More',
    Icons.person_outline_rounded: 'Profile',
    Icons.edit_rounded: 'Edit',
    Icons.delete_outline_rounded: 'Delete',
    Icons.add_rounded: 'Add',
    Icons.mic_rounded: 'Microphone',
    Icons.mic_none_rounded: 'Microphone',
    Icons.queue_music_rounded: 'Queue',
    Icons.nightlight_round: 'Sleep timer',
    Icons.speed_rounded: 'Playback speed',
    Icons.tune_rounded: 'Sort',
  };
  return map[icon] ?? fallback;
}