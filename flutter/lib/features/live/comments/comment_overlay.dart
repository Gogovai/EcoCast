import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/sheet_chrome.dart';
import '../../../repositories/comment_repository.dart';
import '../../../repositories/live_host_repository.dart';
import '../live_data.dart' show LiveViewerEvent;
import '../live_room_telemetry_provider.dart';
import 'comment_models.dart';
import 'comment_provider.dart';
import 'comment_widgets.dart';

/// Overlay that displays the live comment stream above the bottom controls.
///
/// TikTok-style flow: the newest comment is always at the BOTTOM (right
/// above the input bar) and older comments flow upward as new ones arrive.
///
/// - New comments pop in at the bottom
/// - Older comments remain available by scrolling upward
/// - Does not cover host info or reaction animations
///
/// Uses AnimatedList for smooth insertions without expiring chat history.
class LiveCommentOverlay extends ConsumerStatefulWidget {
  const LiveCommentOverlay({
    super.key,
    required this.roomId,
    required this.currentUserId,
    required this.isHost,
    required this.isModerator,
    this.maxVisible = 0,
    this.commentLifetime = Duration.zero,
    this.bottomOffset = 60,
    this.onReplyToComment,
    this.replyToComment,
  });

  final int roomId;
  final String currentUserId;
  final bool isHost;
  final bool isModerator;
  final int maxVisible;
  final Duration commentLifetime;
  final double bottomOffset;

  /// Called when the user wants to reply to a comment.
  final ValueChanged<LiveComment>? onReplyToComment;

  /// The comment currently being replied to (null if not replying).
  final LiveComment? replyToComment;

  @override
  ConsumerState<LiveCommentOverlay> createState() => _LiveCommentOverlayState();
}

class _LiveCommentOverlayState extends ConsumerState<LiveCommentOverlay> {
  GlobalKey<AnimatedListState> _listKey = GlobalKey<AnimatedListState>();
  final Object _feedLease = Object();
  final ScrollController _scrollController = ScrollController();
  final List<LiveComment> _displayedComments = [];

  /// Feed keys already handed to the AnimatedList.
  ///
  /// Keyed by identity rather than by feed length: the feed is not
  /// append-only (moderation deletes and soft-delete sentinels remove rows),
  /// so a length-based diff fell out of sync after any removal and silently
  /// dropped the next comment — including the viewer's own sent message.
  final Set<String> _renderedKeys = <String>{};

  /// Last presence event already shown in the chat. The telemetry provider
  /// caps its event history, so new events are detected by identity — never
  /// by list length.
  LiveViewerEvent? _lastPresenceEvent;

  // Captured in initState — Riverpod 3 forbids `ref` inside dispose (the
  // element is already deactivated by then).
  late final LiveCommentNotifier _commentNotifier;

  @override
  void initState() {
    super.initState();
    _commentNotifier = ref.read(liveCommentProvider.notifier);
    // Start the comment provider for this room. Deferred: startListening
    // resets provider state, which Riverpod 3 forbids inside initState.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted)
        _commentNotifier.startListening(widget.roomId, lease: _feedLease);
    });

    // Comments persist — no auto-cleanup timer.
    // Listeners scroll up to see history; newest always at bottom.
  }

  @override
  void didUpdateWidget(covariant LiveCommentOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.roomId == widget.roomId) return;
    _displayedComments.clear();
    _renderedKeys.clear();
    _lastPresenceEvent = null;
    _listKey = GlobalKey<AnimatedListState>();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted)
        _commentNotifier.startListening(widget.roomId, lease: _feedLease);
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    // Leaving the room removes the realtime subscription instead of leaving
    // it open for the app's lifetime. Deferred post-frame: the notifier
    // writes provider state, which Riverpod 3 forbids inside dispose.
    final commentNotifier = _commentNotifier;
    final roomId = widget.roomId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      commentNotifier.stopListening(
        expectedRoomId: roomId,
        expectedLease: _feedLease,
      );
    });
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(liveCommentProvider);
    // Listener presence (join/leave) lives on the room telemetry provider —
    // its event history is diffed below and rendered into the chat.
    final telemetry = ref.watch(liveRoomTelemetryProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    var inserted = false;

    // Sync the visible feed with the provider's comment list (see
    // [_renderedKeys] for why this diffs by identity, not by length).
    // Newest-first ordering: each new comment is inserted at index 0, and
    // with `reverse: true` index 0 renders at the BOTTOM — so the newest
    // comment sits just above the input bar and older ones flow upward,
    // exactly like TikTok / Instagram Live.
    //
    // Join notices in the comment stream are skipped: join/leave presence is
    // delivered by the telemetry stream below, so the two sources never
    // double-announce the same listener.
    final comments = state.comments.where(
      (comment) => comment.roomId == widget.roomId,
    );
    final activeKeys = comments.map((comment) => comment.feedKey).toSet();
    // A delete or rejected optimistic send removes the actual bubble too.
    // Presence entries come from telemetry and are not in the comment feed.
    for (var index = _displayedComments.length - 1; index >= 0; index--) {
      final comment = _displayedComments[index];
      if (!comment.id.startsWith('presence-') &&
          !activeKeys.contains(comment.feedKey)) {
        final removed = _displayedComments.removeAt(index);
        _listKey.currentState?.removeItem(
          index,
          (context, animation) => SizeTransition(
            sizeFactor: animation,
            child: FadeTransition(
              opacity: animation,
              child: CommentBubble(comment: removed),
            ),
          ),
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 180),
        );
      }
    }
    _renderedKeys.retainAll(activeKeys);
    for (final comment in comments) {
      if (_renderedKeys.add(comment.feedKey)) {
        if (comment.isJoin) continue;
        _insertEntry(comment);
        inserted = true;
        continue;
      }
      // The row already exists: refresh it in place. This is how a sent
      // message's optimistic placeholder turns into its server-confirmed
      // copy without the feed rendering the same text twice.
      final index = _displayedComments.indexWhere(
        (c) => c.feedKey == comment.feedKey,
      );
      if (index >= 0 && !identical(_displayedComments[index], comment)) {
        _displayedComments[index] = comment;
      }
    }

    // Add listener presence that arrived since last build — one chat entry
    // per join / leave event (`"Aya Nakamura joined"`, `"Emma Clarke left"`).
    // The viewer's own presence reads as `"You joined"` / `"You left"`.
    final events = telemetry.viewerEvents;
    if (events.isNotEmpty) {
      var start = 0;
      final last = _lastPresenceEvent;
      if (last != null) {
        final index = events.indexOf(last);
        if (index >= 0) start = index + 1;
      }
      for (var i = start; i < events.length; i++) {
        final event = events[i];
        final isSelf = event.id == widget.currentUserId;
        _insertEntry(
          LiveComment(
            id: 'presence-${event.id}-${event.timestamp.millisecondsSinceEpoch}',
            roomId: widget.roomId,
            authorId: event.id,
            authorName: event.name,
            authorAvatar: event.avatar,
            authorRole: CommentAuthorRole.system,
            text: event.joined
                ? (isSelf ? 'You joined' : '${event.name} joined')
                : (isSelf ? 'You left' : '${event.name} left'),
            timestamp: event.timestamp,
            isJoin: event.joined,
            isLeave: !event.joined,
          ),
        );
        inserted = true;
      }
      _lastPresenceEvent = events.isEmpty ? null : events.last;
    }

    // Auto-scroll to the newest entry once the frame with the new items has
    // been laid out (AnimatedList insertions resize during the frame).
    if (inserted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _stickToNewest();
      });
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // ── Pinned comment banner (if any) ───────────────────────
        if (state.pinnedComment != null)
          PinnedCommentBanner(
            comment: state.pinnedComment!,
            onUnpin: widget.isHost || widget.isModerator
                ? () => _moderate(
                    _commentNotifier.unpinComment,
                    'Could not unpin the comment.',
                  )
                : null,
          ),

        // ── Animated comment list ────────────────────────────────
        Expanded(
          child: ShaderMask(
            shaderCallback: (bounds) => LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.transparent,
                Colors.black,
                Colors.black,
                Colors.black,
              ],
              stops: const [0.0, 0.08, 0.92, 1.0],
            ).createShader(bounds),
            blendMode: BlendMode.dstIn,
            child: AnimatedList(
              key: _listKey,
              controller: _scrollController,
              initialItemCount: _displayedComments.length,
              reverse: true,
              padding: EdgeInsets.only(
                left: AppSpacing.s,
                right: AppSpacing.s,
                bottom: widget.bottomOffset,
              ),
              itemBuilder: (context, index, animation) {
                if (index >= _displayedComments.length) {
                  return const SizedBox.shrink();
                }
                final comment = _displayedComments[index];
                final isOwn = comment.authorId == widget.currentUserId;

                return _AnimatedCommentEntry(
                  animation: animation,
                  comment: comment,
                  isOwn: isOwn,
                  isHost: widget.isHost,
                  isModerator: widget.isModerator,
                  isReplying: widget.replyToComment?.id == comment.id,
                  onReply: () {
                    if (!comment.id.startsWith('local-') &&
                        !comment.isSystem &&
                        !comment.isJoin &&
                        !comment.isLeave) {
                      widget.onReplyToComment?.call(comment);
                    }
                  },
                  onLongPress: () => _showContextMenu(context, comment, isDark),
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  /// Inserts [comment] as the newest entry (index 0 = bottom in the reversed
  /// list) and enforces [LiveCommentOverlay.maxVisible] by dropping the
  /// oldest non-pinned entry from the top of the viewport.
  void _insertEntry(LiveComment comment) {
    _displayedComments.insert(0, comment);
    _listKey.currentState?.insertItem(
      0,
      duration: const Duration(milliseconds: 400),
    );

    if (widget.maxVisible > 0 &&
        _displayedComments.length > widget.maxVisible) {
      final oldestNonPinned = _displayedComments.lastIndexWhere(
        (c) => !c.isPinned,
      );
      if (oldestNonPinned >= 0) {
        final removed = _displayedComments.removeAt(oldestNonPinned);
        _listKey.currentState?.removeItem(
          oldestNonPinned,
          (context, animation) => SizeTransition(
            sizeFactor: animation,
            child: FadeTransition(
              opacity: animation,
              child: CommentBubble(comment: removed),
            ),
          ),
          duration: const Duration(milliseconds: 300),
        );
      }
    }
  }

  /// Keeps the chat pinned to the newest message: while the user is at the
  /// bottom (offset 0 in the reversed list = newest entry), a newly arrived
  /// message snaps the list back so the latest comment stays on screen.
  /// Readers who scrolled up to catch up on history are left alone.
  void _stickToNewest() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (position.pixels <= 32) {
      _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  }

  Future<void> _moderate(Future<void> Function() action, String failure) async {
    try {
      await action();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(failure)));
    }
  }

  void _showContextMenu(
    BuildContext context,
    LiveComment comment,
    bool isDark,
  ) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.4),
      builder: (sheetContext) => CommentContextMenu(
        comment: comment,
        isHost: widget.isHost,
        isModerator: widget.isModerator,
        isOwn: comment.authorId == widget.currentUserId,
        isDark: isDark,
        onPin: () => _moderate(
          () => _commentNotifier.pinComment(comment.id),
          'Could not pin the comment.',
        ),
        onUnpin: () => _moderate(
          _commentNotifier.unpinComment,
          'Could not unpin the comment.',
        ),
        onDelete: () => _moderate(
          () => _commentNotifier.deleteComment(comment.id),
          'Could not delete the comment.',
        ),
        onMute: () => _moderate(
          () => _commentNotifier.muteUser(comment.authorId),
          'Could not mute this listener.',
        ),
        onBlock: () => _moderate(() async {
          await ref
              .read(liveHostRepositoryProvider)
              .blockUser(widget.roomId, comment.authorId);
        }, 'Could not block this listener.'),
        onReply: () => widget.onReplyToComment?.call(comment),
        onCopy: () {
          Clipboard.setData(ClipboardData(text: comment.text));
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              const SnackBar(
                content: Text('Comment copied'),
                behavior: SnackBarBehavior.floating,
                duration: Duration(seconds: 1),
              ),
            );
        },
        onReport: () => _showReportSheet(context, comment),
      ),
    );
  }

  /// Real moderation-report flow: pick a reason, persist to the
  /// `comment_reports` table.
  void _showReportSheet(BuildContext context, LiveComment comment) {
    const reasons = [
      'Inappropriate content',
      'Harassment or bullying',
      'Spam or scam',
      'Hate speech',
      'Other',
    ];
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final text = AppColors.textPrimary;
    final muted = AppColors.textSecondary;
    var submitting = false;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.4),
      builder: (sheetContext) => SheetChrome(
        title: 'Report comment',
        subtitle: 'Reports are reviewed by our moderation team.',
        children: [
          for (final reason in reasons)
            GestureDetector(
              onTap: () async {
                if (submitting) return;
                submitting = true;
                final messenger = ScaffoldMessenger.of(context);
                try {
                  await ref
                      .read(commentRepositoryProvider)
                      .reportComment(
                        contentId: comment.id,
                        contentType: 'live',
                        authorId: comment.authorId,
                        reason: reason,
                      );
                  if (sheetContext.mounted) Navigator.of(sheetContext).pop();
                  if (!mounted || !messenger.mounted) return;
                  messenger
                    ..hideCurrentSnackBar()
                    ..showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Report submitted — thanks for keeping EcoCast safe',
                        ),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                } catch (_) {
                  if (sheetContext.mounted) Navigator.of(sheetContext).pop();
                  if (!mounted || !messenger.mounted) return;
                  messenger
                    ..hideCurrentSnackBar()
                    ..showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Could not submit the report — please try again',
                        ),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                }
              },
              child: Container(
                margin: const EdgeInsets.only(bottom: AppSpacing.s),
                padding: const EdgeInsets.all(AppSpacing.mPlus),
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.06)
                      : Colors.black.withValues(alpha: 0.04),
                  borderRadius: BorderRadius.circular(AppRadius.l),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.flag_rounded,
                      size: 18,
                      color: AppColors.coral,
                    ),
                    const SizedBox(width: AppSpacing.m),
                    Expanded(
                      child: Text(
                        reason,
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: AppTypography.body,
                          fontWeight: FontWeight.w600,
                          color: text,
                        ),
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, size: 18, color: muted),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// An individual comment entry with fade-in slide-up animation.
class _AnimatedCommentEntry extends StatelessWidget {
  const _AnimatedCommentEntry({
    required this.animation,
    required this.comment,
    required this.isOwn,
    required this.isHost,
    required this.isModerator,
    required this.isReplying,
    required this.onReply,
    required this.onLongPress,
  });

  final Animation<double> animation;
  final LiveComment comment;
  final bool isOwn;
  final bool isHost;
  final bool isModerator;
  final bool isReplying;
  final VoidCallback onReply;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    return SizeTransition(
      sizeFactor: animation,
      child: FadeTransition(
        opacity: animation,
        child: CommentBubble(
          comment: comment,
          isOwn: isOwn,
          onTap: onReply,
          onLongPress: onLongPress,
        ),
      ),
    );
  }
}
