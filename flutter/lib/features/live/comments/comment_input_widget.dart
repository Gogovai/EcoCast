import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MaxLengthEnforcement;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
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
    this.onFocusChanged,
    this.idleActions,
    this.applyBottomSafeArea = true,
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
  final ValueChanged<bool>? onFocusChanged;
  /// Listener-only SVG controls. Hidden while the input is focused.
  final Widget? idleActions;
  /// Set false when a separate creator-control dock owns the bottom inset.
  final bool applyBottomSafeArea;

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
    // MediaQuery/view insets are inherited dependencies of build().
    // Metrics changes trigger a rebuild without retaining a second, stale
    // keyboard-visibility state alongside the actual viewport insets.
    setState(() {});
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
    if (mounted && focused != _focused) {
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
      // A slow network send must not erase text the user typed meanwhile.
      // Keep the keyboard open for consecutive live-room messages.
      if (_controller.text.trim() == text) {
        _controller.clear();
        widget.onCancelReply?.call();
      }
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


  @override
  void didUpdateWidget(covariant CommentInputWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.replyToComment != null &&
        widget.replyToComment?.id != oldWidget.replyToComment?.id) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focusNode.requestFocus();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // Reuse the existing backend send/reply/error logic; only the OLD
    // composer visuals are replaced. The real device owns its keyboard.
    ref.watch(roomFanClubMembershipProvider(widget.roomId));
    final media = MediaQuery.of(context);
    final keyboardVisible =
        media.viewInsets.bottom > 0 || View.of(context).viewInsets.bottom > 0;
    final focused = _focused || keyboardVisible;
    final safeBottom = widget.applyBottomSafeArea && !keyboardVisible
        ? media.viewPadding.bottom
        : 0.0;

    return Container(
      key: const ValueKey('live-comment-footer'),
      decoration: const BoxDecoration(
        color: Color(0xFF111113),
        border: Border(top: BorderSide(color: Color(0xFF474747), width: 1)),
      ),
      padding: EdgeInsets.fromLTRB(14, 12, 14, 12 + safeBottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_sendError != null)
            _ContextChip(
              iconAsset: 'assets/icons/live/alert-circle.svg',
              iconColor: const Color(0xFFED1C24),
              label: _sendError!,
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _ChipAction(
                    key: const ValueKey('composer-retry'),
                    label: 'Retry',
                    iconAsset: 'assets/icons/live/rotate-cw.svg',
                    onTap: _send,
                  ),
                  _ChipAction(
                    label: 'Dismiss error',
                    iconAsset: 'assets/icons/live/x.svg',
                    onTap: () => setState(() => _sendError = null),
                  ),
                ],
              ),
            ),
          if (widget.replyToComment != null)
            _ContextChip(
              iconAsset: 'assets/icons/live/reply.svg',
              iconColor: const Color(0xFFED1C24),
              label: 'Replying to @${widget.replyToComment!.authorName}',
              trailing: _ChipAction(
                key: const ValueKey('composer-cancel-reply'),
                label: 'Cancel reply',
                iconAsset: 'assets/icons/live/x.svg',
                onTap: widget.onCancelReply,
              ),
            ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  // Send is in the TextField's tap region so tapping it
                  // does not dismiss the device keyboard while composing.
                  child: TextFieldTapRegion(
                    child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: const Color(0xFF262627),
                      borderRadius: BorderRadius.circular(26),
                      border: Border.all(
                        color: const Color(0xFF474747),
                        width: 1,
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 3, 6, 3),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _controller,
                              focusNode: _focusNode,
                              enabled: widget.roomJoined,
                              keyboardType: TextInputType.multiline,
                              textInputAction: TextInputAction.send,
                              minLines: 1,
                              maxLines: 4,
                              maxLength: 2000,
                              maxLengthEnforcement: MaxLengthEnforcement.enforced,
                              onSubmitted: widget.roomJoined
                                  ? (_) => _send()
                                  : null,
                              cursorColor: const Color(0xFFED1C24),
                              style: const TextStyle(
                                fontFamily: AppTypography.fontFamily,
                                fontSize: 14,
                                color: Color(0xFFFFFFFF),
                                fontWeight: FontWeight.w500,
                              ),
                              decoration: InputDecoration(
                                // Prevent the app-wide InputDecorationTheme from
                                // painting a second rectangular focus outline
                                // or filled surface inside the pill itself.
                                filled: false,
                                fillColor: Colors.transparent,
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                disabledBorder: InputBorder.none,
                                errorBorder: InputBorder.none,
                                focusedErrorBorder: InputBorder.none,
                                hintText: widget.roomJoined
                                    ? 'Say something...'
                                    : 'Joining room...',
                                hintStyle: const TextStyle(
                                  fontFamily: AppTypography.fontFamily,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w400,
                                  color: Color(0xFF969696),
                                ),
                                isDense: true,
                                counterText: '',
                                contentPadding: const EdgeInsets.symmetric(
                                  vertical: 10,
                                  horizontal: 0,
                                ),
                              ),
                            ),
                          ),
                          if (focused) ...[
                            const SizedBox(width: 6),
                            Semantics(
                              label: 'Send comment',
                              button: true,
                              enabled: _hasText && !_sending && widget.roomJoined,
                              child: GestureDetector(
                                key: const ValueKey('composer-send'),
                                behavior: HitTestBehavior.opaque,
                                onTap: _hasText && !_sending && widget.roomJoined
                                    ? _send
                                    : null,
                                child: Container(
                                  width: 40,
                                  height: 40,
                                  decoration: const BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: Color(0xFFED1C24),
                                  ),
                                  alignment: Alignment.center,
                                  child: _sending
                                      ? const SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Color(0xFF0B0A0A),
                                          ),
                                        )
                                      : Opacity(
                                          opacity: _hasText ? 1 : .48,
                                          child: SvgPicture.asset(
                                            'assets/icons/live/send.svg',
                                            width: 23,
                                            height: 23,
                                            colorFilter: const ColorFilter.mode(
                                              Color(0xFF0B0A0A),
                                              BlendMode.srcIn,
                                            ),
                                          ),
                                        ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    ),
                  ),
                ),
              ),
              if (!focused && widget.idleActions != null) ...[
                const SizedBox(width: 8),
                widget.idleActions!,
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// Native tap targets matching the UXMagic live-room footer; SVG only.
/// Standard listener layout uses Call in, Share and Gift in a single row.
class LiveFooterActionButton extends StatelessWidget {
  const LiveFooterActionButton({
    super.key,
    required this.iconName,
    required this.label,
    required this.onTap,
    this.active = false,
  });

  final String iconName;
  final String label;
  final VoidCallback? onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      button: true,
      enabled: onTap != null,
      child: Tooltip(
        message: label,
        excludeFromSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            width: 48,
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: active ? const Color(0xFF343436) : const Color(0xFF262627),
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0xFF474747), width: 1),
            ),
            child: SvgPicture.asset(
              'assets/icons/live/$iconName.svg',
              width: 22,
              height: 22,
              colorFilter: const ColorFilter.mode(
                Color(0xFFFFFFFF),
                BlendMode.srcIn,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ContextChip extends StatelessWidget {
  const _ContextChip({
    required this.iconAsset,
    required this.iconColor,
    required this.label,
    this.trailing,
  });
  final String iconAsset;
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
          SvgPicture.asset(iconAsset, width: 15, height: 15, colorFilter: ColorFilter.mode(iconColor, BlendMode.srcIn)),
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
    required this.iconAsset,
    required this.onTap,
  });
  final String label;
  final String iconAsset;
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
          child: SvgPicture.asset(iconAsset, width: 15, height: 15, colorFilter: const ColorFilter.mode(Color(0xFFFFFFFF), BlendMode.srcIn)),
        ),
      ),
    );
  }
}
