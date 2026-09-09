import 'package:flutter/material.dart';
import 'package:flutter/services.dart'
    show HapticFeedback, MaxLengthEnforcement;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_blur.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_glass.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/glass_container.dart';
import '../../../repositories/live_host_repository.dart';
import '../live_host_data.dart' show StageStatus;
import '../live_reaction.dart';
import '../live_reaction_provider.dart';
import '../live_stage_provider.dart';
import '../widgets/gift_sheet.dart';
import 'comment_models.dart';
import 'comment_provider.dart';

/// Compact pill-shaped live-chat composer that sits at the bottom of the
/// live room, inspired by modern live-stream chat inputs (TikTok / YouTube /
/// Podbean).
///
/// One rounded bar holds everything: a reaction (heart) button, the
/// "Say something..." field, a raise-hand control (viewers), the gift
/// button and a send button that activates once there is text. Reply and
/// send-error context chips attach above the bar, and a single safe-area
/// inset keeps it clear of the home indicator / keyboard.
///
/// Sends through the existing [liveCommentProvider] (server-authoritative
/// `send_live_message` RPC in production); the field is only cleared after
/// the backend accepts the message, and a failed send keeps the text with an
/// inline Retry bar — the composer never fakes a sent message.
///
/// The live-room surface is always dark, so all colors here use the
/// on-image (light) palette regardless of the app theme.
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

  /// When set, the composer enters reply mode for this comment.
  final LiveComment? replyToComment;
  final VoidCallback? onCancelReply;

  /// Optional hook for the host screen to also surface send failures.
  final ValueChanged<String>? onSendError;

  @override
  ConsumerState<CommentInputWidget> createState() => _CommentInputWidgetState();
}

class _CommentInputWidgetState extends ConsumerState<CommentInputWidget> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  bool _hasText = false;

  /// True while the backend is processing a send — blocks duplicate sends.
  bool _sending = false;

  /// Human-readable failure from the last send attempt (null = all good).
  /// Kept separate from the text so the draft survives a failed send.
  String? _sendError;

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
    if (hasText != _hasText || _sendError != null) {
      // Editing the draft clears the previous failure so the error chip does
      // not linger over newer text.
      setState(() {
        _hasText = hasText;
        _sendError = null;
      });
    }
  }

  String get _sendErrorMessage =>
      'Couldn\'t send. Check your connection or the room\'s chat rules, '
      'then try again.';

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _sending) return;

    // Extract @mentions
    final mentionedIds = <String>[];
    final mentionRegex = RegExp(r'@(\w+)');
    for (final match in mentionRegex.allMatches(text)) {
      mentionedIds.add(match.group(1)!);
    }

    setState(() {
      _sending = true;
      _sendError = null;
    });
    try {
      await ref
          .read(liveCommentProvider.notifier)
          .sendComment(
            authorId: widget.currentUserId,
            authorName: widget.currentUserName,
            authorAvatar: widget.currentUserAvatar,
            authorRole: widget.currentUserRole,
            text: text,
            replyToId: widget.replyToComment?.id,
            replyToName: widget.replyToComment?.authorName,
            mentionedUserIds: mentionedIds,
          );
      if (!mounted) return;
      // Accepted by the backend — only now clear the draft and leave reply
      // mode. The message itself arrives back through Realtime.
      _controller.clear();
      widget.onCancelReply?.call();
    } catch (_) {
      if (!mounted) return;
      setState(() => _sendError = _sendErrorMessage);
      widget.onSendError?.call(_sendErrorMessage);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // The room surface is always dark — never switch to dark-app text.
    final isViewer = widget.currentUserRole == CommentAuthorRole.viewer;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    // Padding + insets wrap the composer so the keyboard never covers the
    // input: the view inset pushes the whole column up, and the safe-area
    // inset keeps the pill clear of the gesture bar when no keyboard is up.
    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: MediaQuery(
        // The inset is already applied above; stripping it here prevents the
        // TextField from adding a second inset and misaligning the pill.
        data: MediaQuery.of(
          context,
        ).copyWith(padding: MediaQuery.of(context).padding.copyWith(bottom: 0)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // ── Send-error chip (with Retry) ───────────────────────
            if (_sendError != null)
              _ContextChip(
                icon: Icons.error_outline_rounded,
                iconColor: AppColors.coral,
                label: _sendError!,
                labelColor: AppColors.onImage,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _ChipAction(
                      key: const ValueKey('composer-retry'),
                      label: 'Retry',
                      icon: Icons.refresh_rounded,
                      onTap: _send,
                    ),
                    _ChipAction(
                      label: 'Dismiss error',
                      icon: Icons.close_rounded,
                      onTap: () => setState(() => _sendError = null),
                    ),
                  ],
                ),
              ),

            // ── Reply context chip ─────────────────────────────────
            if (widget.replyToComment != null)
              _ContextChip(
                icon: Icons.reply_rounded,
                iconColor: AppColors.eco,
                label: 'Replying to @${widget.replyToComment!.authorName}',
                labelColor: AppColors.onImage,
                trailing: _ChipAction(
                  key: const ValueKey('composer-cancel-reply'),
                  label: 'Cancel reply',
                  icon: Icons.close_rounded,
                  onTap: widget.onCancelReply,
                ),
              ),

            // ── The pill composer ──────────────────────────────────
            Padding(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.m,
                _sendError != null || widget.replyToComment != null
                    ? AppSpacing.xs
                    : AppSpacing.s,
                AppSpacing.m,
                AppSpacing.s,
              ),
              child: GlassContainer(
                spec: GlassSpec(
                  background: Colors.white.withValues(alpha: 0.08),
                  blurSigma: AppBlur.glass,
                  saturation: AppBlur.saturationGlass,
                  borderColor: Colors.white.withValues(alpha: 0.14),
                ),
                borderRadius: BorderRadius.circular(AppRadius.xxl),
                padding: const EdgeInsets.fromLTRB(6, 4, 6, 4),
                child: Row(
                  children: [
                    // ── Reaction (heart) ────────────────────────────
                    _HeartReactionButton(
                      onHeart: () => ref
                          .read(liveReactionProvider.notifier)
                          .send(ReactionType.heart),
                    ),
                    const SizedBox(width: AppSpacing.xs),

                    // ── Text field ──────────────────────────────────
                    Expanded(
                      child: TextField(
                        controller: _controller,
                        focusNode: _focusNode,
                        keyboardType: TextInputType.multiline,
                        textInputAction: TextInputAction.send,
                        minLines: 1,
                        maxLines: 4,
                        maxLength: 2000,
                        maxLengthEnforcement: MaxLengthEnforcement.enforced,
                        cursorColor: AppColors.eco,
                        style: const TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: AppTypography.cardTitle,
                          color: AppColors.onImage,
                        ),
                        decoration: const InputDecoration(
                          hintText: 'Say something...',
                          hintStyle: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: AppTypography.cardTitle,
                            color: AppColors.onImageTertiary,
                          ),
                          isCollapsed: true,
                          border: InputBorder.none,
                          contentPadding: EdgeInsets.zero,
                          counterText: '',
                        ),
                        // Enter (web/desktop action key) sends; the explicit
                        // send button covers mobile where the action key is a
                        // send/newline key.
                        onSubmitted: (_) => _send(),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),

                    // ── Raise hand (viewers only) ───────────────────
                    if (isViewer) ...[
                      _RaiseHandButton(roomId: widget.roomId),
                      const SizedBox(width: AppSpacing.xs),
                    ],

                    // ── Gift ────────────────────────────────────────
                    _ComposerIconButton(
                      tooltip: 'Send a gift',
                      icon: Icons.card_giftcard_rounded,
                      onTap: () =>
                          showGiftSheet(context, roomId: widget.roomId),
                    ),
                    const SizedBox(width: AppSpacing.xs),

                    // ── Send ────────────────────────────────────────
                    _SendButton(
                      active: _hasText && !_sending,
                      sending: _sending,
                      onTap: _send,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Heart tap-to-react button (TikTok-style) ─────────────────────────
//
// Each tap sends exactly one heart that floats upward. No holding, no
// long-press — tap repeatedly to keep hearts flowing. The button is red
// (EcoCast design system) so it reads as a reaction control at a glance.
class _HeartReactionButton extends StatefulWidget {
  const _HeartReactionButton({required this.onHeart});

  final VoidCallback onHeart;

  @override
  State<_HeartReactionButton> createState() => _HeartReactionButtonState();
}

class _HeartReactionButtonState extends State<_HeartReactionButton> {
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
            width: 40,
            height: 40,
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

// ── Raise hand — requests to join the stage (viewers only) ───────────

class _RaiseHandButton extends ConsumerWidget {
  const _RaiseHandButton({required this.roomId});

  final int roomId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stage = ref.watch(liveStageStatusProvider(roomId)).value;
    if (stage?.status == StageStatus.speaker) return const SizedBox.shrink();
    final pending = stage?.status == StageStatus.pending;
    final repo = ref.read(liveHostRepositoryProvider);

    return _ComposerIconButton(
      tooltip: pending ? 'Cancel stage request' : 'Request to speak',
      icon: pending ? Icons.back_hand_rounded : Icons.front_hand_rounded,
      highlight: pending,
      onTap: pending
          ? () => repo.cancelRequestToSpeak(roomId)
          : () => repo.requestToSpeak(roomId),
    );
  }
}

// ── Small square icon control inside the pill ─────────────────────────

class _ComposerIconButton extends StatelessWidget {
  const _ComposerIconButton({
    required this.tooltip,
    required this.icon,
    required this.onTap,
    this.highlight = false,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onTap;

  /// Pending-state emphasis (accent tint) for the raise-hand control.
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: tooltip,
      button: true,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: highlight
                ? AppColors.accent.withValues(alpha: 0.22)
                : Colors.transparent,
            border: highlight ? Border.all(color: AppColors.accentLine) : null,
          ),
          child: Icon(
            icon,
            size: 20,
            color: highlight ? AppColors.accent : AppColors.onImageSecondary,
          ),
        ),
      ),
    );
  }
}

// ── Send button — activates with text, shows progress while sending ───

class _SendButton extends StatelessWidget {
  const _SendButton({
    required this.active,
    required this.sending,
    required this.onTap,
  });

  /// Whether the field has sendable (non-whitespace) text.
  final bool active;
  final bool sending;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = active && !sending;
    return Semantics(
      label: 'Send comment',
      button: true,
      enabled: enabled,
      child: GestureDetector(
        onTap: enabled ? onTap : null,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          key: const ValueKey('composer-send'),
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: active
                ? AppColors.eco
                : Colors.white.withValues(alpha: 0.10),
            border: Border.all(
              color: active
                  ? AppColors.eco
                  : Colors.white.withValues(alpha: 0.16),
            ),
          ),
          child: Center(
            child: sending
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppColors.onImage,
                    ),
                  )
                : Icon(
                    Icons.send_rounded,
                    size: 16,
                    color: active
                        ? const Color(0xFF161616)
                        : AppColors.onImageTertiary,
                  ),
          ),
        ),
      ),
    );
  }
}

// ── Context chip (reply target / send error) above the pill ──────────

class _ContextChip extends StatelessWidget {
  const _ContextChip({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.labelColor,
    this.trailing,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final Color labelColor;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(
        AppSpacing.m,
        AppSpacing.xs,
        AppSpacing.m,
        0,
      ),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.m,
        AppSpacing.xsPlus,
        AppSpacing.xs,
        AppSpacing.xsPlus,
      ),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 15, color: iconColor),
          const SizedBox(width: AppSpacing.s),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.micro,
                fontWeight: FontWeight.w600,
                color: labelColor,
              ),
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: AppSpacing.xs),
            trailing!,
          ],
        ],
      ),
    );
  }
}

/// A small tappable icon+label action used inside a context chip (Retry,
/// dismiss, cancel-reply). Label is exposed for screen readers; icon-only
/// keeps the chip compact.
class _ChipAction extends StatelessWidget {
  const _ChipAction({
    super.key,
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      button: true,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Icon(icon, size: 15, color: AppColors.onImageSecondary),
        ),
      ),
    );
  }
}
