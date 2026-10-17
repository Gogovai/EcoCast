import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MaxLengthEnforcement;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/ecocast_icon.dart';
import '../../../repositories/live_host_repository.dart';
import '../live_host_data.dart' show StageStatus;
import '../live_stage_provider.dart';
import '../live_voice_service.dart';
import '../widgets/gift_sheet.dart';
import '../widgets/share_sheet.dart';
import 'comment_models.dart';
import 'comment_provider.dart';
import 'comment_repository.dart' show LiveSendException;
import 'room_membership_provider.dart';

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
    this.showVoiceControl = true,
    this.onFocusChanged,
  });

  final int roomId;
  final String currentUserId;
  final String currentUserName;
  final String currentUserAvatar;
  final CommentAuthorRole currentUserRole;
  final LiveComment? replyToComment;
  final VoidCallback? onCancelReply;
  final ValueChanged<String>? onSendError;
  final bool roomJoined;
  final bool showVoiceControl;
  final ValueChanged<bool>? onFocusChanged;

  @override
  ConsumerState<CommentInputWidget> createState() => _CommentInputWidgetState();
}

class _CommentInputWidgetState extends ConsumerState<CommentInputWidget>
    with WidgetsBindingObserver {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  bool _hasText = false;
  bool _sending = false;
  bool _focused = false;
  bool _keyboardVisible = false;
  bool _keyboardVisibilityKnown = false;
  String? _sendError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller.addListener(_onTextChanged);
    _focusNode.addListener(_onFocusChange);
  }

  @override
  void didChangeMetrics() {
    if (!mounted) return;
    final keyboardVisible = View.of(context).viewInsets.bottom > 0;
    if (!_keyboardVisibilityKnown || keyboardVisible != _keyboardVisible) {
      setState(() {
        _keyboardVisibilityKnown = true;
        _keyboardVisible = keyboardVisible;
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.removeListener(_onTextChanged);
    _focusNode.removeListener(_onFocusChange);
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _onFocusChange() {
    final focused = _focusNode.hasFocus;
    if (focused != _focused) {
      setState(() => _focused = focused);
      widget.onFocusChanged?.call(focused);
    }
  }

  void _onTextChanged() {
    final hasText = _controller.text.trim().isNotEmpty;
    if (hasText != _hasText || _sendError != null) {
      setState(() {
        _hasText = hasText;
        _sendError = null;
      });
    }
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _sending || !widget.roomJoined) return;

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
            // Fan-club members pass the "members only" chat gate (§14).
            isSubscribed:
                ref.read(roomFanClubMembershipProvider(widget.roomId)).value ??
                false,
          );
      if (!mounted) return;
      _controller.clear();
      widget.onCancelReply?.call();
      _focusNode.unfocus();
    } on LiveSendException catch (e) {
      if (!mounted) return;
      setState(() => _sendError = e.message);
      widget.onSendError?.call(e.message);
    } catch (_) {
      if (!mounted) return;
      const message = 'Couldn\'t send. Check your connection and try again.';
      setState(() => _sendError = message);
      widget.onSendError?.call(message);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _showEmojiPicker() async {
    const emojis = [
      '😀',
      '😂',
      '😍',
      '😎',
      '😊',
      '👏',
      '❤️',
      '🔥',
      '🎉',
      '🙏',
      '👍',
      '🙌',
      '💯',
      '🤣',
      '😅',
      '🥰',
      '🤔',
      '😮',
      '😢',
      '💚',
      '💛',
      '🎙️',
      '🎧',
      '✨',
    ];
    final emoji = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.surface,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: GridView.builder(
          padding: const EdgeInsets.all(16),
          shrinkWrap: true,
          itemCount: emojis.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 8,
            mainAxisSpacing: 6,
            crossAxisSpacing: 6,
          ),
          itemBuilder: (_, index) => InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => Navigator.of(context).pop(emojis[index]),
            child: Center(
              child: Text(emojis[index], style: const TextStyle(fontSize: 25)),
            ),
          ),
        ),
      ),
    );
    if (!mounted || emoji == null) return;
    final selection = _controller.selection;
    final start = selection.start < 0
        ? _controller.text.length
        : selection.start;
    final end = selection.end < 0 ? start : selection.end;
    final value = _controller.text.replaceRange(start, end, emoji);
    _controller.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: start + emoji.length),
    );
    _focusNode.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    // Kick off the membership probe on first frame so a fan-club member is
    // not briefly rejected by the "members only" chat gate on their first
    // message (§14).
    ref.watch(roomFanClubMembershipProvider(widget.roomId));
    final voice = ref.watch(liveVoiceProvider);
    final canSpeak = voice.canPublish || voice.micEnabled;
    final isViewer =
        widget.currentUserRole == CommentAuthorRole.viewer && !canSpeak;
    final media = MediaQuery.of(context);
    final keyboardVisible =
        media.viewInsets.bottom > 0 || View.of(context).viewInsets.bottom > 0;
    // The software keyboard already consumes the bottom viewport. Do not add
    // the device's navigation/home-indicator inset on top of that keyboard.
    final safeBottom = keyboardVisible ? 0.0 : media.viewPadding.bottom;
    final platform = Theme.of(context).platform;
    final isMobilePlatform =
        platform == TargetPlatform.android || platform == TargetPlatform.iOS;
    final isFocused =
        _focused &&
        (!isMobilePlatform ||
            (keyboardVisible || _keyboardVisible || !_keyboardVisibilityKnown));
    final actionTransitionDuration = media.disableAnimations
        ? Duration.zero
        : const Duration(milliseconds: 160);

    return Padding(
      // Safe area exactly once, and never stacked on top of the keyboard:
      // when the software keyboard is open the viewInsets already place the
      // composer above it, so adding the bottom inset again would leave a
      // dead gap (double-counting keyboard height + safe-area padding).
      // `View.of` is used because Scaffold consumes the keyboard inset from
      // the child MediaQuery — MediaQuery.viewInsets reads 0 inside a
      // resized Scaffold body.
      padding: EdgeInsets.only(
        bottom: (keyboardVisible || View.of(context).viewInsets.bottom > 0)
            ? 0
            : safeBottom,
      ),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_sendError != null)
                _ContextChip(
                  icon: EcoCastIconType.error,
                  iconColor: AppColors.coral,
                  label: _sendError!,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _ChipAction(
                        key: const ValueKey('composer-retry'),
                        label: 'Retry',
                        icon: EcoCastIconType.refresh,
                        onTap: _send,
                      ),
                      _ChipAction(
                        label: 'Dismiss error',
                        icon: EcoCastIconType.close,
                        onTap: () => setState(() => _sendError = null),
                      ),
                    ],
                  ),
                ),
              if (widget.replyToComment != null)
                _ContextChip(
                  icon: EcoCastIconType.reply,
                  iconColor: const Color(0xFFE63946),
                  label: 'Replying to @${widget.replyToComment!.authorName}',
                  trailing: _ChipAction(
                    key: const ValueKey('composer-cancel-reply'),
                    label: 'Cancel reply',
                    icon: EcoCastIconType.close,
                    onTap: widget.onCancelReply,
                  ),
                ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  AppSpacing.m,
                  AppSpacing.xs,
                  AppSpacing.m,
                  isFocused ? AppSpacing.m : AppSpacing.s,
                ),
                child: Container(
                  decoration: BoxDecoration(
                    color: isFocused
                        ? AppColors.surfaceSubtle
                        : Colors.white.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isFocused
                          ? const Color(0xFFE63946).withValues(alpha: 0.6)
                          : Colors.white.withValues(alpha: 0.14),
                      width: isFocused ? 1.5 : 1,
                    ),
                  ),
                  padding: const EdgeInsets.fromLTRB(10, 4, 6, 4),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final compact = constraints.maxWidth < 390;
                      final controlSize = compact ? 36.0 : 40.0;
                      return Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _controller,
                              focusNode: _focusNode,
                              keyboardType: TextInputType.multiline,
                              textInputAction: TextInputAction.send,
                              minLines: 1,
                              // Grows with the message up to four lines,
                              // then scrolls internally — capped so the
                              // composer never swallows the chat feed.
                              maxLines: 4,
                              maxLength: 2000,
                              maxLengthEnforcement:
                                  MaxLengthEnforcement.enforced,
                              enabled: widget.roomJoined,
                              onSubmitted: widget.roomJoined
                                  ? (_) => _send()
                                  : null,
                              cursorColor: const Color(0xFFE63946),
                              textAlignVertical: TextAlignVertical.center,
                              style: const TextStyle(
                                fontFamily: AppTypography.fontFamily,
                                fontSize: AppTypography.body,
                                color: AppColors.onImage,
                              ),
                              decoration: InputDecoration(
                                hintText: widget.roomJoined
                                    ? 'Say something...'
                                    : 'Joining room...',
                                hintStyle: const TextStyle(
                                  fontFamily: AppTypography.fontFamily,
                                  fontSize: AppTypography.body,
                                  color: AppColors.onImageTertiary,
                                ),
                                isCollapsed: true,
                                border: InputBorder.none,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 9,
                                ),
                                counterText: '',
                              ),
                            ),
                          ),
                          AnimatedSize(
                            duration: actionTransitionDuration,
                            curve: Curves.easeOut,
                            alignment: Alignment.centerRight,
                            child: AnimatedSwitcher(
                              duration: actionTransitionDuration,
                              switchInCurve: Curves.easeOut,
                              switchOutCurve: Curves.easeIn,
                              transitionBuilder: (child, animation) =>
                                  AnimatedBuilder(
                                    animation: animation,
                                    child: child,
                                    builder: (context, child) {
                                      final leaving =
                                          animation.status ==
                                          AnimationStatus.reverse;
                                      return IgnorePointer(
                                        ignoring: leaving,
                                        child: ExcludeSemantics(
                                          excluding: leaving,
                                          child: FadeTransition(
                                            opacity: animation,
                                            child: child,
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                              child: isFocused
                                  ? Row(
                                      key: const ValueKey('focused-actions'),
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        _SendButton(
                                          key: const ValueKey('composer-send'),
                                          size: controlSize,
                                          active: _hasText && !_sending,
                                          sending: _sending,
                                          onTap: _send,
                                        ),
                                      ],
                                    )
                                  : Row(
                                      key: const ValueKey('idle-actions'),
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        _ComposerIconButton(
                                          tooltip: 'Emoji',
                                          type: EcoCastIconType.emoji,
                                          size: controlSize,
                                          onTap: _showEmojiPicker,
                                        ),
                                        const SizedBox(width: 3),
                                        if (_hasText || _sending) ...[
                                          Padding(
                                            padding: const EdgeInsets.only(
                                              left: 4,
                                            ),
                                            child: _SendButton(
                                              key: const ValueKey(
                                                'composer-send',
                                              ),
                                              size: controlSize,
                                              active: _hasText && !_sending,
                                              sending: _sending,
                                              onTap: _send,
                                            ),
                                          ),
                                          const SizedBox(width: 3),
                                        ],
                                        _ComposerIconButton(
                                          tooltip: 'Share live show',
                                          type: EcoCastIconType.share,
                                          size: controlSize,
                                          onTap: () => showShareSheet(
                                            context,
                                            roomId: widget.roomId,
                                            roomTitle: 'Live show',
                                          ),
                                        ),
                                        const SizedBox(width: 3),
                                        if (!isViewer &&
                                            widget.showVoiceControl)
                                          _ComposerIconButton(
                                            tooltip: voice.micEnabled
                                                ? 'Mute microphone'
                                                : 'Unmute microphone',
                                            type: voice.micEnabled
                                                ? EcoCastIconType.mic
                                                : EcoCastIconType.micOff,
                                            size: controlSize,
                                            enabled:
                                                voice.canPublish ||
                                                voice.micEnabled,
                                            onTap: () => ref
                                                .read(
                                                  liveVoiceProvider.notifier,
                                                )
                                                .setMicrophoneEnabled(
                                                  !voice.micEnabled,
                                                ),
                                          )
                                        else if (isViewer &&
                                            widget.showVoiceControl &&
                                            widget.roomJoined)
                                          _RaiseHandButton(
                                            roomId: widget.roomId,
                                            size: controlSize,
                                          ),
                                        const SizedBox(width: 3),
                                        if (widget.roomJoined)
                                          _ComposerIconButton(
                                            tooltip: 'Send a gift',
                                            type: EcoCastIconType.gift,
                                            size: controlSize,
                                            onTap: () => showGiftSheet(
                                              context,
                                              roomId: widget.roomId,
                                            ),
                                          ),
                                      ],
                                    ),
                            ),
                          ),
                        ],
                      );
                    },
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

class _RaiseHandButton extends ConsumerWidget {
  const _RaiseHandButton({required this.roomId, required this.size});
  final int roomId;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stage = ref.watch(liveStageStatusProvider(roomId)).value;
    if (stage?.status == StageStatus.speaker) return const SizedBox.shrink();
    final pending = stage?.status == StageStatus.pending;
    final repo = ref.read(liveHostRepositoryProvider);
    return _ComposerIconButton(
      tooltip: pending ? 'Cancel stage request' : 'Request to speak',
      type: pending ? EcoCastIconType.handPending : EcoCastIconType.hand,
      size: size,
      highlight: pending,
      onTap: pending
          ? () => repo.cancelRequestToSpeak(roomId)
          : () => repo.requestToSpeak(roomId),
    );
  }
}

class _ComposerIconButton extends StatelessWidget {
  const _ComposerIconButton({
    required this.tooltip,
    required this.type,
    required this.onTap,
    this.size = 40,
    this.highlight = false,
    this.enabled = true,
  });

  final String tooltip;
  final EcoCastIconType type;
  final VoidCallback onTap;
  final double size;
  final bool highlight;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final activeColor = highlight
        ? AppColors.accent
        : AppColors.onImageSecondary;
    return Semantics(
      label: tooltip,
      button: true,
      enabled: enabled,
      child: GestureDetector(
        onTap: enabled ? onTap : null,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: highlight
                ? AppColors.accent.withValues(alpha: 0.22)
                : Colors.transparent,
            border: highlight ? Border.all(color: AppColors.accentLine) : null,
          ),
          child: EcoCastIcon(
            type,
            size: size * 0.48,
            color: enabled ? activeColor : AppColors.onImageTertiary,
          ),
        ),
      ),
    );
  }
}

class _SendButton extends StatelessWidget {
  const _SendButton({
    super.key,
    required this.size,
    required this.active,
    required this.sending,
    required this.onTap,
  });
  final double size;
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
          duration: const Duration(milliseconds: 150),
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: active
                ? const Color(0xFFE63946)
                : Colors.white.withValues(alpha: 0.10),
            border: Border.all(
              color: active
                  ? const Color(0xFFE63946)
                  : Colors.white.withValues(alpha: 0.16),
            ),
          ),
          child: Center(
            child: sending
                ? SizedBox(
                    width: size * .4,
                    height: size * .4,
                    child: const CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppColors.onImage,
                    ),
                  )
                : EcoCastIcon(
                    EcoCastIconType.send,
                    size: size * .42,
                    color: active
                        ? AppColors.onAccent
                        : AppColors.onImageTertiary,
                  ),
          ),
        ),
      ),
    );
  }
}

class _ContextChip extends StatelessWidget {
  const _ContextChip({
    required this.icon,
    required this.iconColor,
    required this.label,
    this.trailing,
  });
  final EcoCastIconType icon;
  final Color iconColor;
  final String label;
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
        color: Colors.white.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(color: Colors.white.withValues(alpha: 0.11)),
      ),
      child: Row(
        children: [
          EcoCastIcon(icon, size: 15, color: iconColor),
          const SizedBox(width: AppSpacing.s),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.bodyS,
                fontWeight: FontWeight.w600,
                color: AppColors.onImage,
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

class _ChipAction extends StatelessWidget {
  const _ChipAction({
    super.key,
    required this.label,
    required this.icon,
    required this.onTap,
  });
  final String label;
  final EcoCastIconType icon;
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
          child: EcoCastIcon(icon, size: 15, color: AppColors.onImageSecondary),
        ),
      ),
    );
  }
}
