import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'comment_models.dart';

/// Service that enforces chat mode rules before a comment is sent.
///
/// Checks:
/// - Is the user blocked?
/// - Is the user muted?
/// - Is the chat in slow mode? (requires a cooldown)
/// - Is the chat followers-only? (requires following)
/// - Is the chat fan-club-only? (requires fan club membership)
/// - Is the chat muted? (no one can send)
///
/// In mock mode, all checks return allowed except for blocked users and
/// muted chat. The real implementation will check against Supabase or a
/// moderation API.
class CommentModerationService {
  const CommentModerationService();

  /// Result of a moderation check.
  ///
  /// [allowed] is true if the comment can be sent.
  /// [reason] provides a user-facing message when not allowed.
  /// [needsApproval] is true when slow mode requires moderator approval.
  (bool allowed, String? reason, bool needsApproval) check({
    required ChatMode mode,
    required bool isBlocked,
    required bool isMuted,
    required bool isFollowing,
    required bool isSubscribed,
    required bool isHost,
    required bool isModerator,
    required DateTime? lastCommentTime,
  }) {
    // Hosts and moderators bypass all restrictions.
    if (isHost || isModerator) {
      return (true, null, false);
    }

    // Blocked users cannot send anything.
    if (isBlocked) {
      return (false, 'You have been blocked from this chat', false);
    }

    // Muted users cannot send anything.
    if (isMuted) {
      return (false, 'You have been muted in this chat', false);
    }

    switch (mode) {
      case ChatMode.muted:
        return (false, 'Chat is muted by the host', false);

      case ChatMode.followersOnly:
        if (!isFollowing) {
          return (false, 'Only followers can chat in this room', false);
        }
        return (true, null, false);

      case ChatMode.subscribersOnly:
        if (!isSubscribed) {
          return (false, 'Only fan club members can chat in this room', false);
        }
        return (true, null, false);

      case ChatMode.slow:
        // Slow mode: 10-second cooldown between messages.
        if (lastCommentTime != null) {
          final elapsed = DateTime.now().difference(lastCommentTime).inSeconds;
          if (elapsed < 10) {
            return (
              false,
              'Slow mode — wait ${10 - elapsed} seconds',
              false,
            );
          }
        }
        return (true, null, true);

      case ChatMode.normal:
        return (true, null, false);
    }
  }
}

final commentModerationServiceProvider = Provider<CommentModerationService>((ref) {
  return CommentModerationService();
});