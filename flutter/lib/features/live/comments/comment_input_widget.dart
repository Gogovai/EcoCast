import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MaxLengthEnforcement;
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
import '../live_stage_provider.dart';
import '../live_voice_service.dart';
import '../widgets/gift_sheet.dart';
import 'comment_models.dart';
import 'comment_provider.dart';
import 'comment_repository.dart' show LiveSendException;

/// Compact pill-shaped live-chat composer that sits at the bottom of the
/// live room, following the modern live-stream chat composer pattern used by
/// social audio rooms.
///
/// ONE horizontal interaction row: the "Say something..." field (with the
/// send icon living INSIDE the field, iMessage-style, only while there is
/// text), then raise-hand (viewers), mic (host/speakers) and gift controls.
/// The floating heart reaction is NOT part of this row — it renders beside
/// it via [LiveReactionFloatingButton] so the row stays clean.
///
/// Reply and send-error context chips attach above the bar, and the whole
/// interaction area rides the keyboard via the viewInsets-aware padding the
/// room screen provides — text always stays visible while typing.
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
    this.roomJoined = true,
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

  /// Whether the user has successfully joined the room (for listeners).
  /// When false, the comment input is disabled with a hint.
  final bool roomJoined;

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
            roomId: widget.roomId,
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
    } on LiveSendException catch (e) {
      if (!mounted) return;
      setState(() => _sendError = e.message);
      widget.onSendError?.call(e.message);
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
    final voice = ref.watch(liveVoiceProvider);
    // A listener approved onto the stage remains a viewer for chat styling,
    // but LiveKit grants microphone publishing independently of that role.
    final canSpeak = voice.canPublish || voice.micEnabled;
    final isViewer =
        widget.currentUserRole == CommentAuthorRole.viewer && !canSpeak;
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
                    // ── Text field (send icon lives INSIDE, iMessage-)
                    // Expanded field; the send button only occupies space
                    // once there is text, so the empty state never reserves
                    // a dead slot.
                    Expanded(
                      child: TextField(
                        controller: _controller,
                        focusNode: _focusNode,
                        keyboardType: TextInputType.multiline,
                        textInputAction: TextInputAction.send,
                        minLines: 1,
                        maxLines: 3,
                        maxLength: 2000,
                        maxLengthEnforcement: MaxLengthEnforcement.enforced,
                        cursorColor: AppColors.eco,
                        textAlignVertical: TextAlignVertical.center,
                        enabled: widget.roomJoined,
                        onSubmitted: widget.roomJoined ? (_) => _send() : null,
                        style: const TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: AppTypography.cardTitle,
                          color: AppColors.onImage,
                        ),
                        decoration: InputDecoration(
                          hintText: widget.roomJoined
                              ? 'Say something...'
                              : 'Joining room...',
                          hintStyle: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: AppTypography.cardTitle,
                            color: AppColors.onImageTertiary,
                          ),
                          isCollapsed: true,
                          border: InputBorder.none,
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 10,
                          ),
                          counterText: '',
                        ),
                        // Enter (web/desktop action key) sends; the inline
                        // send button covers mobile where the action key is
                        // a send/newline key.
                      ),
                    ),

                    // ── Send — iMessage-style, INSIDE the field; hidden
                    // while empty so no space is reserved for it.
                    // AnimatedSwitcher/SizedBox keeps the field width stable
                    // as it appears.
                    AnimatedSize(
                      duration: const Duration(milliseconds: 160),
                      curve: Curves.easeOutCubic,
                      alignment: Alignment.centerLeft,
                      child: _hasText || _sending
                          ? Padding(
                              padding: const EdgeInsets.only(left: 6),
                              child: _SendButton(
                                active: _hasText && !_sending,
                                sending: _sending,
                                onTap: _send,
                              ),
                            )
                          : const SizedBox(width: 0, height: 40),
                    ),
                    const SizedBox(width: AppSpacing.xs),

                    // ── Microphone (host / approved speakers only) ────
                    if (!isViewer) ...[
                      const _MicToggleButton(),
                      const SizedBox(width: AppSpacing.xs),
                    ],

                    // ── Raise hand (viewers only) ──────────────
                    if (isViewer && widget.roomJoined) ...[
                      _RaiseHandButton(roomId: widget.roomId),
                      const SizedBox(width: AppSpacing.xs),
                    ],

                    // ── Gift ────────────────────────────────────
                    if (widget.roomJoined)
                      _ComposerIconButton(
                        tooltip: 'Send a gift',
                        icon: Icons.card_giftcard_rounded,
                        onTap: () =>
                            showGiftSheet(context, roomId: widget.roomId),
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

// ── Microphone toggle (host / approved speakers) ───────────────────────
//
// Lives IN the bottom interaction row (Comment → Raise Hand → Mic → Gift).
// Only rendered for non-viewers (host / speakers / moderators): viewers get
// the raise-hand control instead and must never see a mic they cannot use.
// Toggles the existing [liveVoiceProvider] — no new audio path.
class _MicToggleButton extends ConsumerWidget {
  const _MicToggleButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final voice = ref.watch(liveVoiceProvider);
    final canPublish = voice.canPublish || voice.micEnabled;
    final muted = !voice.micEnabled;

    return Semantics(
      label: muted ? 'Unmute microphone' : 'Mute microphone',
      button: true,
      child: GestureDetector(
        onTap: canPublish
            ? () => ref
                  .read(liveVoiceProvider.notifier)
                  .setMicrophoneEnabled(muted)
            : null,
        behavior: HitTestBehavior.opaque,
        child: Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: canPublish && !muted
                ? AppColors.eco.withValues(alpha: 0.22)
                : Colors.transparent,
            border: canPublish && !muted
                ? Border.all(color: AppColors.eco.withValues(alpha: 0.45))
                : null,
          ),
          child: Icon(
            muted ? Icons.mic_off_rounded : Icons.mic_rounded,
            size: 20,
            color: !canPublish
                ? AppColors.onImageTertiary
                : muted
                ? AppColors.coral
                : AppColors.eco,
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
