import 'package:flutter/material.dart';
import 'package:flutter/services.dart'
    show HapticFeedback, MaxLengthEnforcement;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/glass_container.dart';
import '../../../core/theme/app_glass.dart';
import '../../../core/theme/app_blur.dart';
import '../../../repositories/live_host_repository.dart';
import '../live_host_data.dart';
import '../live_reaction.dart';
import '../live_reaction_provider.dart';
import '../live_stage_provider.dart';
import '../widgets/gift_sheet.dart';
import 'comment_models.dart';
import 'comment_provider.dart';

/// Glass comment input bar that sits at the bottom of the live room.
///
/// Features:
/// - Rounded glass text field with "Say something..." placeholder
/// - Send button (eco gradient)
/// - Emoji button
/// - Mention (@) button
/// - Reply-to indicator when replying to a comment
/// - Keyboard-aware positioning
class CommentInputWidget extends ConsumerStatefulWidget {
  const CommentInputWidget({
    super.key,
    required this.roomId,
    required this.currentUserId,
    required this.currentUserName,
    required this.currentUserAvatar,
    required this.currentUserRole,
    this.replyToComment,
    this.onCancelReply,
    this.onSendError,
  });

  final int roomId;
  final String currentUserId;
  final String currentUserName;
  final String currentUserAvatar;
  final CommentAuthorRole currentUserRole;

  /// When set, the input shows a reply indicator.
  final LiveComment? replyToComment;
  final VoidCallback? onCancelReply;
  final ValueChanged<String>? onSendError;

  @override
  ConsumerState<CommentInputWidget> createState() => _CommentInputWidgetState();
}

class _CommentInputWidgetState extends ConsumerState<CommentInputWidget> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onTextChanged);
  }

  @override
  void dispose() {
    _controller.removeListener(_onTextChanged);
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _onTextChanged() {
    final hasText = _controller.text.trim().isNotEmpty;
    if (hasText != _hasText) setState(() => _hasText = hasText);
  }

  void _send() {
    final text = _controller.text.trim();
    if (text.isEmpty) return;

    // Extract @mentions
    final mentionedIds = <String>[];
    final mentionRegex = RegExp(r'@(\w+)');
    for (final match in mentionRegex.allMatches(text)) {
      mentionedIds.add(match.group(1)!);
    }

    // Send via the comment provider
    ref.read(liveCommentProvider.notifier).sendComment(
      authorId: widget.currentUserId,
      authorName: widget.currentUserName,
      authorAvatar: widget.currentUserAvatar,
      authorRole: widget.currentUserRole,
      text: text,
      replyToId: widget.replyToComment?.id,
      replyToName: widget.replyToComment?.authorName,
      mentionedUserIds: mentionedIds,
    );

    _controller.clear();
    widget.onCancelReply?.call();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final muted = AppColors.textSecondary;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // ── Reply indicator ──────────────────────────────────────
        if (widget.replyToComment != null)
          _ReplyIndicator(
            authorName: widget.replyToComment!.authorName,
            text: widget.replyToComment!.text,
            isDark: isDark,
            onCancel: widget.onCancelReply,
          ),

        // ── Glass input bar ──────────────────────────────────────
        Padding(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.m,
            widget.replyToComment != null ? 0 : AppSpacing.s,
            AppSpacing.m,
            MediaQuery.of(context).padding.bottom + AppSpacing.s,
          ),
          child: GlassContainer(
            spec: GlassSpec(
              background: isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : Colors.black.withValues(alpha: 0.05),
              blurSigma: AppBlur.glass,
              saturation: AppBlur.saturationGlass,
              borderColor: isDark
                  ? Colors.white.withValues(alpha: 0.12)
                  : Colors.black.withValues(alpha: 0.08),
            ),
            borderRadius: BorderRadius.circular(AppRadius.l),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.m,
              vertical: AppSpacing.xs,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                // ── Text field (iMessage-style: Enter inserts a   ──
                // ── newline; the Send icon appears with text)      ──
                Expanded(
                  child: TextField(
                    controller: _controller,
                    focusNode: _focusNode,
                    keyboardType: TextInputType.multiline,
                    minLines: 1,
                    maxLines: 3,
                    maxLength: 2000,
                    maxLengthEnforcement: MaxLengthEnforcement.enforced,
                    cursorColor: AppColors.accent,
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.cardTitle,
                      color: isDark
                          ? AppColors.darkTextPrimary
                          : AppColors.lightTextPrimary,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Say something...',
                      hintStyle: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.cardTitle,
                        color: muted,
                      ),
                      isCollapsed: true,
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                ),

                // ── Send button — appears only while typing, exactly ──
                // ── like iMessage (no permanent send affordance)     ──
                // ── (Reaction / Gift / Raise Hand live in the separate ──
                // ── action row below, not inside the text input.)     ──
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 180),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeIn,
                  transitionBuilder: (child, animation) =>
                      ScaleTransition(scale: animation, child: child),
                  child: _hasText
                      ? Semantics(
                          key: const ValueKey('send-active'),
                          label: 'Send comment',
                          button: true,
                          child: GestureDetector(
                            onTap: _send,
                            child: Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: AppColors.accent,
                              ),
                              child: const Icon(
                                Icons.send_rounded,
                                size: 16,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        )
                      : const SizedBox(
                          key: ValueKey('send-idle'),
                          width: 36,
                          height: 36,
                        ),
                ),
              ],
            ),
          ),
        ),

        // ── Live-room action controls ─────────────────────────────
        // Visually related to the input area but clearly NOT part of the
        // text field: Heart = reaction, Gift = gift panel, Hand = raise
        // hand (listeners only). Tapping Heart sends exactly one heart;
        // tap repeatedly to keep hearts flowing (TikTok-style taps).
        Padding(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.m,
            AppSpacing.s,
            AppSpacing.m,
            MediaQuery.of(context).padding.bottom + AppSpacing.s,
          ),
          child: Row(
            children: [
              _HeartTapButton(
                onHeart: () => ref
                    .read(liveReactionProvider.notifier)
                    .send(ReactionType.heart),
              ),
              const SizedBox(width: AppSpacing.m),
              Semantics(
                label: 'Send a gift',
                button: true,
                child: _IconButtonSmall(
                  icon: Icons.card_giftcard_rounded,
                  onTap: () => showGiftSheet(
                    context,
                    roomId: widget.roomId,
                  ),
                  isDark: isDark,
                ),
              ),
              if (widget.currentUserRole == CommentAuthorRole.viewer) ...[
                const SizedBox(width: AppSpacing.m),
                _RaiseHandButton(roomId: widget.roomId, isDark: isDark),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

// ── Heart tap-to-react button (TikTok-style) ─────────────────────────
//
// Each tap sends exactly one heart that floats upward. No holding, no
// long-press — tap repeatedly to keep hearts flowing. The button is red
// (EcoCast design system) so it reads as a reaction control at a glance.
class _HeartTapButton extends StatefulWidget {
  const _HeartTapButton({required this.onHeart});

  final VoidCallback onHeart;

  @override
  State<_HeartTapButton> createState() => _HeartTapButtonState();
}

class _HeartTapButtonState extends State<_HeartTapButton> {
  bool _pressed = false;

  void _tap() {
    HapticFeedback.selectionClick();
    widget.onHeart();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Send a heart reaction',
      button: true,
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) {
          setState(() => _pressed = false);
          _tap();
        },
        onTapCancel: () => setState(() => _pressed = false),
        behavior: HitTestBehavior.opaque,
        child: AnimatedScale(
          scale: _pressed ? 0.82 : 1,
          duration: const Duration(milliseconds: 90),
          curve: Curves.easeOut,
          child: Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _pressed
                  ? AppColors.coralHot.withValues(alpha: 0.28)
                  : AppColors.coral.withValues(alpha: 0.16),
              border: Border.all(
                color: AppColors.coral.withValues(alpha: 0.45),
              ),
            ),
            child: Icon(
              Icons.favorite_rounded,
              size: 19,
              color: _pressed ? AppColors.coralHot : AppColors.coral,
            ),
          ),
        ),
      ),
    );
  }
}

// ── Raise hand — requests to join the stage (beside heart + gift) ─────

class _RaiseHandButton extends ConsumerWidget {
  const _RaiseHandButton({required this.roomId, required this.isDark});

  final int roomId;
  final bool isDark;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stage = ref.watch(liveStageStatusProvider(roomId)).value;
    if (stage?.status == StageStatus.speaker) return const SizedBox.shrink();
    final pending = stage?.status == StageStatus.pending;
    final repo = ref.read(liveHostRepositoryProvider);
    final muted = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;

    return Semantics(
      label: pending ? 'Cancel stage request' : 'Request to speak',
      button: true,
      child: GestureDetector(
        onTap: pending
            ? () => repo.cancelRequestToSpeak(roomId)
            : () => repo.requestToSpeak(roomId),
        child: Container(
          width: 36,
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: pending
                ? AppColors.accent.withValues(alpha: 0.22)
                : Colors.transparent,
            border: pending ? Border.all(color: AppColors.accentLine) : null,
          ),
          child: Icon(
            pending ? Icons.back_hand_rounded : Icons.front_hand_rounded,
            size: 20,
            color: pending ? AppColors.accent : muted,
          ),
        ),
      ),
    );
  }
}

// ── Small icon button for the input bar ───────────────────────────────

class _IconButtonSmall extends StatelessWidget {
  const _IconButtonSmall({
    required this.icon,
    required this.onTap,
    required this.isDark,
  });

  final IconData icon;
  final VoidCallback onTap;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final muted = AppColors.textSecondary;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 36,
        height: 36,
        alignment: Alignment.center,
        child: Icon(icon, size: 20, color: muted),
      ),
    );
  }
}

// ── Reply indicator chip ──────────────────────────────────────────────

class _ReplyIndicator extends StatelessWidget {
  const _ReplyIndicator({
    required this.authorName,
    required this.text,
    required this.isDark,
    required this.onCancel,
  });

  final String authorName;
  final String text;
  final bool isDark;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(AppSpacing.m, 0, AppSpacing.m, 0),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.mPlus,
        AppSpacing.s,
        AppSpacing.s,
        AppSpacing.s,
      ),
      decoration: BoxDecoration(
        color: AppColors.accent.withValues(alpha: 0x10 / 255),
        borderRadius: BorderRadius.vertical(
          top: const Radius.circular(AppRadius.sm),
        ),
        border: Border(
          left: BorderSide(
            color: AppColors.accentLine,
            width: 3,
          ),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Replying to $authorName',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.micro,
                    fontWeight: FontWeight.w700,
                    color: AppColors.accent,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.micro,
                    color: isDark
                        ? AppColors.darkTextSecondary
                        : AppColors.lightTextSecondary,
                  ),
                ),
              ],
            ),
          ),
          if (onCancel != null)
            GestureDetector(
              onTap: onCancel,
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(
                  Icons.close_rounded,
                  size: 16,
                  color: isDark
                      ? AppColors.darkTextSecondary
                      : AppColors.lightTextSecondary,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

