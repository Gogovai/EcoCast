import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

// Notification data model.
//
// The Notification Center is fully backend-driven: rows come from the
// Supabase `notifications` table via `NotificationRepository`.
// Types cover the whole product surface -- social, podcasts, live, wallet,
// creator, security, system -- and every type maps to a channel used for
// the filter chips.

/// Notification channels -- the top-level filter chips in the center.
enum NotifChannel {
  social('Social'),
  podcasts('Podcasts'),
  live('Live'),
  wallet('Wallet'),
  creator('Creator'),
  security('Security'),
  system('System');

  const NotifChannel(this.label);

  final String label;

  static NotifChannel fromName(String? value) => NotifChannel.values.firstWhere(
        (c) => c.name == value,
        orElse: () => NotifChannel.social,
      );
}

/// Notification kinds -- icon + accent color + channel for each type.
enum NotifType {
  // -- Social --
  follow(Icons.person_add_rounded, AppColors.eco, NotifChannel.social),
  like(Icons.favorite_rounded, AppColors.rose, NotifChannel.social),
  comment(Icons.comment_rounded, AppColors.indigo, NotifChannel.social),
  reply(Icons.reply_rounded, AppColors.indigo, NotifChannel.social),
  mention(Icons.alternate_email_rounded, AppColors.emerald, NotifChannel.social),
  playlistFollow(Icons.playlist_add_rounded, AppColors.eco, NotifChannel.social),

  // -- Podcasts --
  newEpisode(Icons.mic_rounded, AppColors.evergreen, NotifChannel.podcasts),
  newPodcast(Icons.podcasts_rounded, AppColors.evergreen, NotifChannel.podcasts),
  recommendation(Icons.auto_awesome_rounded, AppColors.violet, NotifChannel.podcasts),
  continueListening(Icons.history_rounded, AppColors.sky, NotifChannel.podcasts),

  // -- Live --
  live(Icons.radio_button_checked_rounded, AppColors.coral, NotifChannel.live),
  stageInvite(Icons.mic_rounded, AppColors.coral, NotifChannel.live),
  stageApproved(Icons.check_circle_rounded, AppColors.coral, NotifChannel.live),
  stageRejected(Icons.cancel_rounded, AppColors.coral, NotifChannel.live),
  coHost(Icons.group_add_rounded, AppColors.coral, NotifChannel.live),
  liveReminder(Icons.alarm_rounded, AppColors.coral, NotifChannel.live),
  liveEndingSoon(Icons.hourglass_top_rounded, AppColors.coral, NotifChannel.live),

  // -- Wallet --
  gift(Icons.card_giftcard_rounded, AppColors.gold, NotifChannel.wallet),
  coins(Icons.monetization_on_rounded, AppColors.gold, NotifChannel.wallet),
  withdrawal(Icons.account_balance_wallet_rounded, AppColors.sky, NotifChannel.wallet),
  withdrawalApproved(Icons.verified_rounded, AppColors.sky, NotifChannel.wallet),
  withdrawalRejected(Icons.cancel_rounded, AppColors.sky, NotifChannel.wallet),
  paymentFailed(Icons.error_rounded, AppColors.rose, NotifChannel.wallet),
  refund(Icons.currency_exchange_rounded, AppColors.gold, NotifChannel.wallet),

  // -- Creator --
  verified(Icons.verified_rounded, AppColors.violet, NotifChannel.creator),
  verificationRejected(Icons.gpp_bad_rounded, AppColors.rose, NotifChannel.creator),
  milestone(Icons.emoji_events_rounded, AppColors.gold, NotifChannel.creator),
  trending(Icons.trending_up_rounded, AppColors.coral, NotifChannel.creator),

  // -- Security --
  passwordChanged(Icons.password_rounded, AppColors.indigo, NotifChannel.security),
  emailChanged(Icons.mail_rounded, AppColors.indigo, NotifChannel.security),
  loginDetected(Icons.login_rounded, AppColors.amber, NotifChannel.security),
  newDevice(Icons.devices_rounded, AppColors.amber, NotifChannel.security),
  sessionRevoked(Icons.lock_clock_rounded, AppColors.indigo, NotifChannel.security),
  twoFactorEnabled(Icons.shield_rounded, AppColors.eco, NotifChannel.security),

  // -- System --
  system(Icons.campaign_rounded, AppColors.sky, NotifChannel.system),
  maintenance(Icons.build_rounded, AppColors.sky, NotifChannel.system),
  termsUpdated(Icons.description_rounded, AppColors.sky, NotifChannel.system),
  communityWarning(Icons.warning_amber_rounded, AppColors.amber, NotifChannel.system),
  accountNotice(Icons.info_rounded, AppColors.sky, NotifChannel.system);

  const NotifType(this.icon, this.color, this.channel);

  /// Badge icon shown in the avatar's bottom-right accent circle.
  final IconData icon;

  /// Accent color used for the badge, unread card border, and glow.
  final Color color;

  /// The channel this type belongs to (drives filter chips).
  final NotifChannel channel;

  static NotifType fromName(String? value) {
    for (final t in NotifType.values) {
      if (t.name == value) return t;
    }
    // Legacy DB rows may carry the pre-Sprint-11 short set only.
    return switch (value) {
      'new_episode' => NotifType.newEpisode,
      'follow_request' => NotifType.follow,
      _ => NotifType.system,
    };
  }
}

/// Which day-group a notification belongs to.
enum NotifGroup {
  today('Today'),
  yesterday('Yesterday'),
  week('This Week'),
  earlier('Earlier');

  const NotifGroup(this.label);

  final String label;
}

class AppNotification {
  const AppNotification({
    required this.id,
    required this.type,
    required this.text,
    required this.time,
    required this.avatar,
    required this.group,
    this.title = '',
    this.channel = NotifChannel.social,
    this.metadata = const {},
    this.isArchived = false,
    this.read = false,
    this.readAt,
    this.createdAt,
  });

  final int id;
  final NotifType type;
  final String text;

  /// Relative display time ("2m", "Yesterday", ...) -- kept for compat; the
  /// feed groups off [createdAt] when present.
  final String time;
  final String avatar;
  final NotifGroup group;

  /// Short headline shown above [text] (bold, from the backend).
  final String title;

  /// Filter channel (social / podcasts / live / wallet / creator / ...).
  final NotifChannel channel;

  /// Deep-link payload -- {episode_id, podcast_id, room_id, user_id, ...}.
  final Map<String, dynamic> metadata;

  final bool isArchived;
  final bool read;
  final DateTime? readAt;
  final DateTime? createdAt;

  AppNotification copyWith({
    int? id,
    NotifType? type,
    String? text,
    String? time,
    String? avatar,
    NotifGroup? group,
    String? title,
    NotifChannel? channel,
    Map<String, dynamic>? metadata,
    bool? isArchived,
    bool? read,
    DateTime? readAt,
    DateTime? createdAt,
  }) {
    return AppNotification(
      id: id ?? this.id,
      type: type ?? this.type,
      text: text ?? this.text,
      time: time ?? this.time,
      avatar: avatar ?? this.avatar,
      group: group ?? this.group,
      title: title ?? this.title,
      channel: channel ?? this.channel,
      metadata: metadata ?? this.metadata,
      isArchived: isArchived ?? this.isArchived,
      read: read ?? this.read,
      readAt: readAt ?? this.readAt,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type.name,
        'text': text,
        'time': time,
        'avatar': avatar,
        'group': group.name,
        'title': title,
        'channel': channel.name,
        'metadata': metadata,
        'isArchived': isArchived,
        'read': read,
        'readAt': readAt?.millisecondsSinceEpoch,
        'createdAt': createdAt?.millisecondsSinceEpoch,
      };

  factory AppNotification.fromJson(Map<String, dynamic> json) {
    final createdAt = json['createdAt'] is num
        ? DateTime.fromMillisecondsSinceEpoch(
            (json['createdAt'] as num).toInt(),
          )
        : null;
    return AppNotification(
      id: (json['id'] as num).toInt(),
      type: NotifType.fromName(json['type'] as String?),
      text: (json['text'] as String?) ?? '',
      time: (json['time'] as String?) ?? '',
      avatar: (json['avatar'] as String?) ?? '',
      group: NotifGroup.values.firstWhere(
        (g) => g.name == json['group'],
        orElse: () => NotifGroup.earlier,
      ),
      title: (json['title'] as String?) ?? '',
      channel: NotifChannel.fromName(json['channel'] as String?),
      metadata: (json['metadata'] as Map?)?.cast<String, dynamic>() ?? const {},
      isArchived: (json['isArchived'] as bool?) ?? false,
      read: (json['read'] as bool?) ?? false,
      readAt: json['readAt'] is num
          ? DateTime.fromMillisecondsSinceEpoch((json['readAt'] as num).toInt())
          : null,
      createdAt: createdAt,
    );
  }
}
