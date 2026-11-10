import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/avatar.dart';
import 'comment_models.dart';

/// Renders a single comment bubble in the live overlay.
///
/// Adapts to the comment type:
/// - Normal: rounded glass bubble with avatar, name, text
/// - Host: eco-tinted border + host badge
/// - Moderator: violet border + mod badge
/// - System: centered muted text
/// - Gift: gold accent with gift icon
/// - Join: small centered text
/// - Pinned: pinned icon + highlighted border
/// - Highlighted: accent glow
class CommentBubble extends StatelessWidget {
  const CommentBubble({
    super.key,
    required this.comment,
    this.isOwn = false,
    this.onTap,
    this.onLongPress,
  });

  final LiveComment comment;
  final bool isOwn;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  // NOTE: the live-room surface is always dark (AppGradients.liveRoom), so
  // bubbles render with the on-image (light) palette in BOTH app themes.

  // ── Type-specific styling ──────────────────────────────────────────

  Color get _accentColor => switch (comment.authorRole) {
    CommentAuthorRole.host => const Color(0xFFE63946),
    CommentAuthorRole.speaker => AppColors.onImageSecondary,
    CommentAuthorRole.moderator => AppColors.violet,
    CommentAuthorRole.system => Colors.transparent,
    CommentAuthorRole.viewer => Colors.white,
  };

  Color get _bgColor {
    if (comment.isSystem) return Colors.transparent;
    if (comment.isGift)
      return const Color(0xFFE63946).withValues(alpha: 0x14 / 255);
    if (comment.isJoin) return Colors.transparent;
    if (comment.isHighlighted)
      return const Color(0xFFE63946).withValues(alpha: 0x10 / 255);
    if (comment.authorRole == CommentAuthorRole.host) {
      return const Color(0xFFE63946).withValues(alpha: 0x10 / 255);
    }
    if (comment.authorRole == CommentAuthorRole.moderator) {
      return AppColors.violet.withValues(alpha: 0x10 / 255);
    }
    return Colors.white.withValues(alpha: 0.08);
  }

  Color get _borderColor {
    if (comment.isPinned) return const Color(0xFFE63946).withValues(alpha: 0.5);
    if (comment.isHighlighted)
      return const Color(0xFFE63946).withValues(alpha: 0.3);
    if (comment.isGift) return const Color(0xFFE63946).withValues(alpha: 0.3);
    if (comment.authorRole == CommentAuthorRole.host) {
      return const Color(0xFFE63946).withValues(alpha: 0.25);
    }
    if (comment.authorRole == CommentAuthorRole.moderator) {
      return AppColors.violet.withValues(alpha: 0.25);
    }
    return Colors.transparent;
  }

  @override
  Widget build(BuildContext context) {
    // ── System messages ──────────────────────────────────────────
    if (comment.isSystem) {
      return _SystemMessage(text: comment.text);
    }

    // ── Presence messages (listener joined / left) ────────────────
    if (comment.isJoin || comment.isLeave) {
      return _PresenceMessage(
        text: comment.text,
        isLeave: comment.isLeave,
        avatar: comment.authorAvatar,
      );
    }

    // ── Gift messages ────────────────────────────────────────────
    if (comment.isGift) {
      return _GiftBubble(comment: comment, onTap: onTap);
    }

    // ── Normal / Host / Moderator / Pinned / Highlighted ─────────
    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Container(
        margin: const EdgeInsets.only(bottom: 3),
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.s,
          AppSpacing.xs,
          AppSpacing.s,
          AppSpacing.xs,
        ),
        decoration: BoxDecoration(
          color: comment.authorRole == CommentAuthorRole.viewer
              ? Colors.black.withValues(alpha: 0.28)
              : _bgColor,
          borderRadius: BorderRadius.circular(AppRadius.l),
          border: Border.all(
            color: _borderColor,
            width: comment.isPinned ? 1.5 : 1,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Avatar (24px) ────────────────────────────────────
            Avatar(photoId: comment.authorAvatar, size: 24),
            const SizedBox(width: AppSpacing.s),

            // ── Content ──────────────────────────────────────────
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // ── Author name ────────────────────────────
                      Flexible(
                        child: Text(
                          comment.authorName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: AppTypography.bodyS,
                            fontWeight: FontWeight.w700,
                            color: _accentColor,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      // ── Role badge ─────────────────────────────
                      if (comment.authorRole == CommentAuthorRole.host)
                        _BadgeChip(
                          label: 'Host',
                          color: const Color(0xFFE63946),
                        ),
                      if (comment.authorRole == CommentAuthorRole.moderator)
                        _BadgeChip(label: 'Mod', color: AppColors.violet),
                      // ── Pinned icon ────────────────────────────
                      if (comment.isPinned)
                        const Padding(
                          padding: EdgeInsets.only(left: 4),
                          child: Icon(
                            Icons.push_pin_rounded,
                            size: 12,
                            color: Color(0xFFE63946),
                          ),
                        ),
                      // ── Highlighted icon ───────────────────────
                      if (comment.isHighlighted)
                        const Padding(
                          padding: EdgeInsets.only(left: 4),
                          child: Icon(
                            Icons.auto_awesome_rounded,
                            size: 12,
                            color: Color(0xFFE63946),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  // ── Reply indicator ────────────────────────────
                  if (comment.replyToName != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: Text(
                        '↰ ${comment.replyToName}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: AppTypography.bodyS,
                          color: const Color(0xFFE63946).withValues(alpha: 0.6),
                        ),
                      ),
                    ),
                  // ── Comment text ──────────────────────────────
                  Text(
                    comment.text,
                    maxLines: 6,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.body,
                      fontWeight: FontWeight.w500,
                      height: 1.4,
                      color: AppColors.onImage,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Badge chip (Host / Mod) ───────────────────────────────────────────

class _BadgeChip extends StatelessWidget {
  const _BadgeChip({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(3),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: color,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}

// ── System message ────────────────────────────────────────────────────

class _SystemMessage extends StatelessWidget {
  const _SystemMessage({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    // LEFT-aligned on the same content edge as normal comments so the feed
    // reads as one continuous conversation stream (never centered).
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          text,
          style: const TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.bodyS,
            color: AppColors.onImageTertiary,
            fontStyle: FontStyle.italic,
          ),
        ),
      ),
    );
  }
}

// ── Presence message (listener joined / left) ────────────────────────

/// Small LEFT-aligned pill announcing a listener joining (green) or leaving
/// (neutral) the room, e.g. `"Aya Nakamura joined"` / `"Emma Clarke left"`.
/// Leads with the listener's avatar so joins/leaves are scannable at a
/// glance (the join/leave icon is the fallback when no avatar is known).
/// Shares the same left content edge as normal comments so the activity
/// feed and chat feel like one continuous conversation stream.
class _PresenceMessage extends StatelessWidget {
  const _PresenceMessage({
    required this.text,
    required this.avatar,
    this.isLeave = false,
  });

  final String text;

  /// The listener's avatar photo id (may be empty).
  final String avatar;
  final bool isLeave;

  @override
  Widget build(BuildContext context) {
    final accent = isLeave
        ? AppColors.onImageSecondary
        : const Color(0xFFE63946);
    final bg = isLeave
        ? Colors.white.withValues(alpha: 0.04)
        : const Color(0xFFE63946).withValues(alpha: 0x08 / 255);
    final border = isLeave
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0xFFE63946).withValues(alpha: 0x15 / 255);

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sPlus,
            vertical: 2,
          ),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(AppRadius.s),
            border: Border.all(color: border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (avatar.isNotEmpty)
                Avatar(photoId: avatar, size: 16)
              else
                Icon(
                  isLeave
                      ? Icons.logout_rounded
                      : Icons.person_add_alt_1_rounded,
                  size: 10,
                  color: accent,
                ),
              const SizedBox(width: 5),
              Text(
                text,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.bodyS,
                  fontWeight: FontWeight.w500,
                  color: accent,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Gift message ──────────────────────────────────────────────────────

class _GiftBubble extends StatelessWidget {
  const _GiftBubble({required this.comment, required this.onTap});

  final LiveComment comment;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 4),
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.m,
          AppSpacing.s,
          AppSpacing.m,
          AppSpacing.s,
        ),
        decoration: BoxDecoration(
          color: const Color(0xFFE63946).withValues(alpha: 0x14 / 255),
          borderRadius: BorderRadius.circular(AppRadius.sm),
          border: Border.all(
            color: const Color(0xFFE63946).withValues(alpha: 0.25),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (comment.giftIcon != null)
              Icon(comment.giftIcon, size: 16, color: const Color(0xFFE63946)),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                comment.text,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.body,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFFE63946),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A pinned comment banner that sits at the top of the comment area.
class PinnedCommentBanner extends StatelessWidget {
  const PinnedCommentBanner({
    super.key,
    required this.comment,
    this.onUnpin,
    this.onTap,
  });

  final LiveComment comment;
  final VoidCallback? onUnpin;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.m,
        AppSpacing.sPlus,
        AppSpacing.m,
        AppSpacing.sPlus,
      ),
      decoration: BoxDecoration(
        color: const Color(0xFFE63946).withValues(alpha: 0x10 / 255),
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(
          color: const Color(0xFFE63946).withValues(alpha: 0.4),
          width: 1.5,
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.push_pin_rounded,
            size: 14,
            color: Color(0xFFE63946),
          ),
          const SizedBox(width: AppSpacing.s),
          Expanded(
            child: GestureDetector(
              onTap: onTap,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          comment.authorName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: AppTypography.bodyS,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFFE63946),
                          ),
                        ),
                      ),
                      if (comment.authorRole == CommentAuthorRole.host) ...[
                        const SizedBox(width: 4),
                        const _BadgeChip(
                          label: 'Host',
                          color: Color(0xFFE63946),
                        ),
                      ],
                      if (comment.authorRole ==
                          CommentAuthorRole.moderator) ...[
                        const SizedBox(width: 4),
                        const _BadgeChip(label: 'Mod', color: AppColors.violet),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    comment.text,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.body,
                      fontWeight: FontWeight.w500,
                      color: AppColors.onImage,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (onUnpin != null)
            IconButton(
              tooltip: 'Unpin comment',
              onPressed: onUnpin,
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              icon: const Icon(
                Icons.close_rounded,
                size: 16,
                color: AppColors.onImageSecondary,
              ),
            ),
        ],
      ),
    );
  }
}

/// Context menu for a comment (long-press).
class CommentContextMenu extends StatelessWidget {
  const CommentContextMenu({
    super.key,
    required this.comment,
    required this.isHost,
    required this.isModerator,
    required this.isDark,
    this.isOwn = false,
    required this.onPin,
    required this.onUnpin,
    required this.onDelete,
    required this.onMute,
    required this.onBlock,
    required this.onReply,
    required this.onCopy,
    required this.onReport,
  });

  final LiveComment comment;
  final bool isHost;
  final bool isModerator;
  final bool isDark;
  final bool isOwn;
  final VoidCallback onPin;
  final VoidCallback onUnpin;
  final VoidCallback onDelete;
  final VoidCallback onMute;
  final VoidCallback onBlock;
  final VoidCallback onReply;
  final VoidCallback onCopy;
  final VoidCallback onReport;

  @override
  Widget build(BuildContext context) {
    final bg = isDark
        ? AppColors.glassSheetBackground
        : AppColors.glassLightBackground;

    return Container(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.m,
        AppSpacing.m,
        AppSpacing.m,
        AppSpacing.m + MediaQuery.viewPaddingOf(context).bottom,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppRadius.xl),
        ),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Handle
            Container(
              width: 32,
              height: 4,
              margin: const EdgeInsets.only(bottom: AppSpacing.m),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.2)
                    : Colors.black.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            if (!comment.id.startsWith('local-') &&
                !comment.isSystem &&
                !comment.isJoin &&
                !comment.isLeave)
              _MenuAction(
                icon: Icons.reply_rounded,
                label: 'Reply',
                onTap: () {
                  Navigator.of(context).pop();
                  onReply();
                },
              ),
            if ((isHost || isModerator) &&
                !comment.id.startsWith('local-') &&
                !comment.isSystem) ...[
              _MenuAction(
                icon: comment.isPinned
                    ? Icons.push_pin_rounded
                    : Icons.push_pin_outlined,
                label: comment.isPinned ? 'Unpin' : 'Pin',
                onTap: () {
                  Navigator.of(context).pop();
                  comment.isPinned ? onUnpin() : onPin();
                },
              ),
              if (!isOwn)
                _MenuAction(
                  icon: Icons.volume_off_rounded,
                  label: 'Mute User',
                  color: AppColors.coral,
                  onTap: () {
                    Navigator.of(context).pop();
                    onMute();
                  },
                ),
            ],
            if ((isOwn || isHost || isModerator) &&
                !comment.id.startsWith('local-') &&
                !comment.isSystem)
              _MenuAction(
                icon: Icons.delete_outline_rounded,
                label: 'Delete',
                color: AppColors.coral,
                onTap: () {
                  Navigator.of(context).pop();
                  onDelete();
                },
              ),
            if (isHost &&
                !isOwn &&
                !comment.id.startsWith('local-') &&
                !comment.isSystem) ...[
              _MenuAction(
                icon: Icons.block_rounded,
                label: 'Block User',
                color: AppColors.coralHot,
                onTap: () {
                  Navigator.of(context).pop();
                  onBlock();
                },
              ),
            ],
            _MenuAction(
              icon: Icons.copy_rounded,
              label: 'Copy',
              onTap: () {
                Navigator.of(context).pop();
                onCopy();
              },
            ),
            if (!isOwn && !comment.id.startsWith('local-') && !comment.isSystem)
              _MenuAction(
                icon: Icons.outlined_flag_rounded,
                label: 'Report',
                color: AppColors.coral,
                onTap: () {
                  Navigator.of(context).pop();
                  onReport();
                },
              ),
          ],
        ),
      ),
    );
  }
}

class _MenuAction extends StatelessWidget {
  const _MenuAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.color,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final text = AppColors.textPrimary;

    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.l),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.m,
            vertical: AppSpacing.mPlus,
          ),
          child: Row(
            children: [
              Icon(icon, size: 20, color: color ?? (AppColors.textTertiary)),
              const SizedBox(width: AppSpacing.mPlus),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.body,
                    fontWeight: FontWeight.w600,
                    color: color ?? text,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
