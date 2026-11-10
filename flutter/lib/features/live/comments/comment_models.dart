import 'package:flutter/material.dart';

/// Who sent the comment.
enum CommentAuthorRole { viewer, speaker, host, moderator, system }

/// Current chat mode for the room.
enum ChatMode { normal, slow, followersOnly, subscribersOnly, muted }

/// A single live comment in a room.
class LiveComment {
  const LiveComment({
    required this.id,
    required this.roomId,
    required this.authorId,
    required this.authorName,
    required this.authorAvatar,
    required this.authorRole,
    required this.text,
    required this.timestamp,
    this.isPinned = false,
    this.isHighlighted = false,
    this.isGift = false,
    this.isJoin = false,
    this.isLeave = false,
    this.isSystem = false,
    this.giftIcon,
    this.giftLabel,
    this.replyToId,
    this.replyToName,
    this.clientRef,
    this.mentionedUserIds = const [],
  });

  final String id;
  final int roomId;
  final String authorId;
  final String authorName;
  final String authorAvatar;
  final CommentAuthorRole authorRole;
  final String text;
  final DateTime timestamp;

  // ── Flags ──────────────────────────────────────────────────────────
  final bool isPinned;
  final bool isHighlighted;
  final bool isGift;
  final bool isJoin;
  final bool isLeave;
  final bool isSystem;

  // ── Gift metadata ──────────────────────────────────────────────────
  final IconData? giftIcon;
  final String? giftLabel;

  // ── Reply chain ────────────────────────────────────────────────────
  final String? replyToId;
  final String? replyToName;

  /// Local placeholder id of the optimistic send this comment confirms.
  ///
  /// A sent message is rendered immediately with a local id; when the
  /// realtime echo arrives the notifier copies that local id here. The feed
  /// keys rows on [feedKey] so the confirmed message keeps its slot instead
  /// of being rendered a second time.
  final String? clientRef;

  /// Stable key for feed rows: the placeholder id while a send is
  /// unconfirmed, the server id once it is.
  String get feedKey => clientRef ?? id;

  /// User IDs mentioned with @.
  final List<String> mentionedUserIds;

  /// Whether this comment is recent enough to show the new-tag.
  bool get isRecent => DateTime.now().difference(timestamp).inSeconds < 10;

  LiveComment copyWith({
    String? id,
    bool? isPinned,
    bool? isHighlighted,
    String? text,
    String? replyToId,
    String? replyToName,
    String? clientRef,
  }) {
    return LiveComment(
      id: id ?? this.id,
      roomId: roomId,
      authorId: authorId,
      authorName: authorName,
      authorAvatar: authorAvatar,
      authorRole: authorRole,
      text: text ?? this.text,
      timestamp: timestamp,
      isPinned: isPinned ?? this.isPinned,
      isHighlighted: isHighlighted ?? this.isHighlighted,
      isGift: isGift,
      isJoin: isJoin,
      isLeave: isLeave,
      isSystem: isSystem,
      giftIcon: giftIcon,
      giftLabel: giftLabel,
      replyToId: replyToId ?? this.replyToId,
      replyToName: replyToName ?? this.replyToName,
      clientRef: clientRef ?? this.clientRef,
      mentionedUserIds: mentionedUserIds,
    );
  }
}

/// A muted user (commenter blocked from sending messages).
class MutedUser {
  const MutedUser({
    required this.userId,
    required this.mutedBy,
    required this.mutedAt,
    this.reason,
  });

  final String userId;
  final String mutedBy;
  final DateTime mutedAt;
  final String? reason;
}

/// A blocked user (cannot join or send messages).
class BlockedUser {
  const BlockedUser({
    required this.userId,
    required this.blockedBy,
    required this.blockedAt,
  });

  final String userId;
  final String blockedBy;
  final DateTime blockedAt;
}
