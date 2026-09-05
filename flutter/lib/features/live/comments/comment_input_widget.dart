import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback, MaxLengthEnforcement;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../repositories/live_host_repository.dart';
import '../live_host_data.dart';
import '../live_reaction.dart';
import '../live_reaction_provider.dart';
import '../live_stage_provider.dart';
import '../widgets/gift_sheet.dart';
import 'comment_models.dart';
import 'comment_provider.dart';

/// Compact live-stream composer inspired by modern live-audio interfaces.
///
/// The composer keeps the comment field and primary live actions visually
/// together while leaving the comment feed above it unobstructed. All actions
/// continue to use the real Supabase/Realtime-backed providers.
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
  final LiveComment? replyToComment;
  final VoidCallback? onCancelReply;
  final ValueChanged<String>? onSendError;

  @override
  ConsumerState<CommentInputWidget> createState() => _CommentInputWidgetState();
}

class _CommentInputWidgetState extends ConsumerState<CommentInputWidget> {
  static const _maxLength = 2000;

  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onTextChanged);
  }

  @override
  void didUpdateWidget(covariant CommentInputWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.replyToComment != null && oldWidget.replyToComment?.id != widget.replyToComment?.id) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focusNode.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onTextChanged);
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _onTextChanged() {
    final next = _controller.text.trim().isNotEmpty;
    if (next != _hasText && mounted) setState(() => _hasText = next);
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty) return;

    final mentionedIds = RegExp(r'@(\w+)')
        .allMatches(text)
        .map((match) => match.group(1)!)
        .toSet()
        .toList(growable: false);

    HapticFeedback.lightImpact();
    try {
      await ref.read(liveCommentProvider.notifier).sendComment(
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
      _controller.clear();
      widget.onCancelReply?.call();
    } catch (error) {
      widget.onSendError?.call(error.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final secondary = isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
    final primary = isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
    final sending = ref.watch(liveCommentProvider.select((state) => state.isSending));

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(AppSpacing.m, AppSpacing.xs, AppSpacing.m, AppSpacing.s),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.replyToComment != null)
              _ReplyBanner(
                authorName: widget.replyToComment!.authorName,
                text: widget.replyToComment!.text,
                secondary: secondary,
                onCancel: widget.onCancelReply,
              ),
            Material(
              color: Colors.transparent,
              child: Container(
                constraints: const BoxConstraints(minHeight: 52, maxHeight: 132),
                decoration: BoxDecoration(
                  color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.045),
                  borderRadius: BorderRadius.circular(AppRadius.l),
                  border: Border.all(
                    color: isDark ? Colors.white.withValues(alpha: 0.12) : Colors.black.withValues(alpha: 0.08),
                  ),
                ),
                padding: const EdgeInsets.fromLTRB(AppSpacing.m, AppSpacing.xs, AppSpacing.xs, AppSpacing.xs),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _controller,
                        focusNode: _focusNode,
                        keyboardType: TextInputType.multiline,
                        textInputAction: TextInputAction.newline,
                        minLines: 1,
                        maxLines: 4,
                        maxLength: _maxLength,
                        maxLengthEnforcement: MaxLengthEnforcement.enforced,
                        cursorColor: AppColors.accent,
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: AppTypography.cardTitle,
                          color: primary,
                        ),
                        decoration: InputDecoration(
                          hintText: widget.replyToComment == null ? 'Say something…' : 'Reply to ${widget.replyToComment!.authorName}…',
                          hintStyle: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: AppTypography.cardTitle,
                            color: secondary,
                          ),
                          border: InputBorder.none,
                          isCollapsed: true,
                          contentPadding: const EdgeInsets.symmetric(vertical: 9),
                          counterText: '',
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    _ComposerAction(
                      icon: Icons.emoji_emotions_outlined,
                      tooltip: 'Add reaction',
                      color: secondary,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        _controller.text = '${_controller.text}🙂';
                        _controller.selection = TextSelection.collapsed(offset: _controller.text.length);
                      },
                    ),
                    const SizedBox(width: 2),
                    _ComposerAction(
                      icon: Icons.card_giftcard_rounded,
                      tooltip: 'Send a gift',
                      color: secondary,
                      onTap: () => showGiftSheet(context, roomId: widget.roomId),
                    ),
                    const SizedBox(width: 2),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 160),
                      child: sending
                          ? const SizedBox(
                              key: ValueKey('sending'),
                              width: 40,
                              height: 40,
                              child: Padding(
                                padding: EdgeInsets.all(11),
                                child: CircularProgressIndicator(strokeWidth: 2),
                              ),
                            )
                          : _SendButton(
                              key: ValueKey(_hasText),
                              enabled: _hasText,
                              onTap: _send,
                            ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Row(
              children: [
                _ReactionButton(
                  onTap: () => ref.read(liveReactionProvider.notifier).send(ReactionType.heart),
                ),
                if (widget.currentUserRole == CommentAuthorRole.viewer) ...[
                  const SizedBox(width: AppSpacing.xs),
                  _RaiseHandButton(roomId: widget.roomId, isDark: isDark),
                ],
                const Spacer(),
                Text(
                  _hasText ? '${_controller.text.characters.length}/$_maxLength' : 'Live chat',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.micro,
                    color: secondary,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ReplyBanner extends StatelessWidget {
  const _ReplyBanner({required this.authorName, required this.text, required this.secondary, required this.onCancel});

  final String authorName;
  final String text;
  final Color secondary;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(horizontal: AppSpacing.s),
      padding: const EdgeInsets.fromLTRB(AppSpacing.m, AppSpacing.xs, AppSpacing.xs, AppSpacing.xs),
      decoration: BoxDecoration(
        color: AppColors.accent.withValues(alpha: 0.08),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadius.sm)),
        border: Border(left: BorderSide(color: AppColors.accentLine, width: 3)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: 'Replying to $authorName\n', style: const TextStyle(fontWeight: FontWeight.w700)),
                  TextSpan(text: text, style: TextStyle(color: secondary, fontWeight: FontWeight.w400)),
                ],
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontFamily: AppTypography.fontFamily, fontSize: AppTypography.micro, color: AppColors.accent),
            ),
          ),
          if (onCancel != null)
            IconButton(
              tooltip: 'Cancel reply',
              onPressed: onCancel,
              icon: Icon(Icons.close_rounded, size: 18, color: secondary),
              visualDensity: VisualDensity.compact,
            ),
        ],
      ),
    );
  }
}

class _ComposerAction extends StatelessWidget {
  const _ComposerAction({required this.icon, required this.tooltip, required this.color, required this.onTap});

  final IconData icon;
  final String tooltip;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onTap,
      visualDensity: VisualDensity.compact,
      padding: const EdgeInsets.all(8),
      constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
      icon: Icon(icon, size: 20, color: color),
    );
  }
}

class _SendButton extends StatelessWidget {
  const _SendButton({super.key, required this.enabled, required this.onTap});

  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: enabled ? 'Send comment' : 'Send comment disabled',
      child: IconButton(
        tooltip: 'Send comment',
        onPressed: enabled ? onTap : null,
        style: IconButton.styleFrom(
          backgroundColor: enabled ? AppColors.accent : Colors.transparent,
          foregroundColor: Colors.white,
          disabledForegroundColor: AppColors.textSecondary.withValues(alpha: 0.45),
          minimumSize: const Size(40, 40),
          maximumSize: const Size(40, 40),
        ),
        icon: const Icon(Icons.arrow_upward_rounded, size: 20),
      ),
    );
  }
}

class _ReactionButton extends StatelessWidget {
  const _ReactionButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Send a heart reaction',
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        borderRadius: BorderRadius.circular(AppRadius.round),
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.coral.withValues(alpha: 0.14),
            border: Border.all(color: AppColors.coral.withValues(alpha: 0.35)),
          ),
          child: const Icon(Icons.favorite_rounded, size: 19, color: AppColors.coral),
        ),
      ),
    );
  }
}

class _RaiseHandButton extends ConsumerWidget {
  const _RaiseHandButton({required this.roomId, required this.isDark});

  final int roomId;
  final bool isDark;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stage = ref.watch(liveStageStatusProvider(roomId)).value;
    if (stage?.status == StageStatus.speaker) return const SizedBox.shrink();

    final pending = stage?.status == StageStatus.pending;
    final secondary = isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
    final repository = ref.read(liveHostRepositoryProvider);

    return Semantics(
      button: true,
      label: pending ? 'Cancel stage request' : 'Request to speak',
      child: IconButton(
        tooltip: pending ? 'Cancel stage request' : 'Request to speak',
        onPressed: pending ? () => repository.cancelRequestToSpeak(roomId) : () => repository.requestToSpeak(roomId),
        style: IconButton.styleFrom(
          backgroundColor: pending ? AppColors.accent.withValues(alpha: 0.14) : Colors.transparent,
          foregroundColor: pending ? AppColors.accent : secondary,
          minimumSize: const Size(40, 40),
          maximumSize: const Size(40, 40),
        ),
        icon: Icon(pending ? Icons.back_hand_rounded : Icons.front_hand_rounded, size: 20),
      ),
    );
  }
}
