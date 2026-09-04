import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_gradients.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../repositories/authentication_repository.dart';
import '../../repositories/live_repository.dart';
import '../../repositories/podcast_repository.dart';
import 'comments/comments.dart';
import 'gift_provider.dart';
import 'live_data.dart';
import 'live_host_data.dart';
import 'live_host_provider.dart';
import 'live_reaction_provider.dart';
import 'live_stage_provider.dart';
import 'live_voice_service.dart';
import 'widgets/creator_live_control_panel.dart';
import 'widgets/floating_reactions_layer.dart';
import 'widgets/gift_animation_overlay.dart';
import 'widgets/live_room_hud.dart';

/// Arguments for the `/live-room` route (GoRouter `extra`).
class LiveRoomRouteArgs {
  const LiveRoomRouteArgs({required this.room, this.isHost = false});

  final LiveRoom room;

  /// Whether the current user controls the stage (host/co-host).
  final bool isHost;
}

/// Deep-link arguments for `/live-room/:id` — rooms are addressable by id
/// (audit §15: the route used to drop the id and fall back to a seed room).
class LiveRoomDeepLinkArgs {
  const LiveRoomDeepLinkArgs({required this.roomId, this.isHost = false});

  final int roomId;
  final bool isHost;
}

/// Full-screen live room experience — the audience HUD (speakers, listeners,
/// telemetry), live comments, emoji reactions and gift animations.
///
/// Hosts reach this screen from the Live tab's "Go Live" action
/// ([LiveRoomRouteArgs.isHost] = true, where the HUD also exposes the host
/// control panel); listeners reach it by tapping any discovery room card.
///
/// Deep links (`/live-room/:id`) pass [roomId] instead of [room]; the screen
/// resolves the room asynchronously and falls back to a seed room when the
/// id cannot be resolved.
class LiveRoomScreen extends ConsumerStatefulWidget {
  const LiveRoomScreen({
    super.key,
    this.room,
    this.isHost = false,
    this.roomId,
  });

  /// The live room being entered. Falls back to a seed room when null
  /// (stray deep links / demo mode).
  final LiveRoom? room;

  /// Room id for deep links (`/live-room/:id`) — resolved via the live
  /// repository when no [room] object is passed.
  final int? roomId;

  /// Whether the current user controls the stage (host/co-host).
  final bool isHost;

  @override
  ConsumerState<LiveRoomScreen> createState() => _LiveRoomScreenState();
}

class _LiveRoomScreenState extends ConsumerState<LiveRoomScreen> {
  /// The room actually shown — the passed-in room, a deep-linked room
  /// resolved by id, or a seed fallback for demo mode.
  LiveRoom? _resolvedRoom;

  LiveRoom get _room =>
      widget.room ?? _resolvedRoom ?? mockLiveRooms.first;

  @override
  void initState() {
    super.initState();
    final deepLinkId = widget.roomId;
    if (deepLinkId != null && widget.room == null) {
      // Best-effort resolution so `/live-room/:id` deep links land on the
      // real room instead of silently falling back to a seed room.
      Future(() async {
        try {
          final room =
              await ref.read(liveRepositoryProvider).getLiveRoom(deepLinkId);
          if (mounted && room.id != 0) {
            setState(() => _resolvedRoom = room);
          }
        } catch (_) {
          // Keep the seed fallback when the room can't be resolved.
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0D0D0D),
      body: SafeArea(
        child: Stack(
          children: [
            // ── Gold glow backdrop ──────────────────────────────
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    radius: 1.2,
                    colors: [
                      AppColors.eco.withValues(alpha: 0.16),
                      const Color(0xFF0D0D0D),
                    ],
                  ),
                ),
              ),
            ),

            // ── The room experience ──────────────────────────────
            Positioned.fill(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.m,
                  AppSpacing.xxl,
                  AppSpacing.m,
                  AppSpacing.xxxl,
                ),
                child: Column(
                  children: [
                    FeaturedRoomCard(room: _room, isHost: widget.isHost),
                  ],
                ),
              ),
            ),

            // ── Close (leave) button ─────────────────────────────
            Positioned(
              top: AppSpacing.s,
              right: AppSpacing.m,
              child: GestureDetector(
                onTap: () => Navigator.of(context).pop(),
                behavior: HitTestBehavior.opaque,
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.2),
                    ),
                  ),
                  child: const Icon(
                    Icons.close_rounded,
                    color: Colors.white,
                    size: 22,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The premium in-room experience: audience HUD (speakers, listeners,
/// telemetry), live comments, emoji reactions and gift animations.
class FeaturedRoomCard extends ConsumerStatefulWidget {
  const FeaturedRoomCard({
    super.key,
    required this.room,
    this.isHost = false,
  });

  final LiveRoom room;

  /// Whether the current user controls the stage (host/co-host).
  final bool isHost;

  @override
  ConsumerState<FeaturedRoomCard> createState() => _FeaturedRoomCardState();
}

class _FeaturedRoomCardState extends ConsumerState<FeaturedRoomCard> {
  LiveComment? _replyToComment;
  bool _showStats = false;
  late final LiveReactionNotifier _reactionNotifier;
  // Notifiers/repos are captured in initState — Riverpod 3 forbids `ref`
  // inside dispose (the element is already deactivated by then).
  late final LiveVoiceNotifier _voice;
  late final LiveRepository _liveRepo;
  Timer? _heartbeat;

  /// Tracks which stage-status toast was already shown so stream events
  /// never double-toast across rebuilds.
  String _stageNotified = '';

  /// Guards the room-ended close flow so it runs exactly once.
  bool _roomEnded = false;

  @override
  void initState() {
    super.initState();
    _reactionNotifier = ref.read(liveReactionProvider.notifier);
    _voice = ref.read(liveVoiceProvider.notifier);
    _liveRepo = ref.read(liveRepositoryProvider);
    _reactionNotifier.startListening(widget.room.id);
    _joinRoom();
    // Deferred: `connect` writes notifier state, which Riverpod forbids
    // while the widget tree is building.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _connectVoice();
    });
    if (widget.isHost) _startHeartbeat();
  }

  @override
  void dispose() {
    _heartbeat?.cancel();
    _heartbeat = null;
    // Leaving the room: tear down the reaction subscription (it lived on the
    // global notifier and used to leak), leave presence, and drop the voice
    // connection so the LiveKit channel + mic are released. Deferred post-
    // frame: these notifiers write provider state, which Riverpod 3 forbids
    // inside dispose (the element is already deactivated).
    final reaction = _reactionNotifier;
    final voice = _voice;
    final repo = _liveRepo;
    final roomId = widget.room.id;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      reaction.stopListening();
      voice.disconnect();
      repo.leaveRoom(roomId).catchError((_) {});
    });
    super.dispose();
  }

  /// Registers presence + bumps listener counters on the backend.
  void _joinRoom() {
    _liveRepo.joinRoom(widget.room.id).catchError((_) {});
  }

  /// Connects the LiveKit voice room (hosts publish, listeners listen).
  void _connectVoice() {
    final user = ref.read(currentUserProvider);
    if (user == null) return;
    ref.read(liveVoiceProvider.notifier).connect(
          widget.room.id,
          canPublish: widget.isHost,
          user: user,
        );
  }

  /// Keeps the room alive while the host is streaming — the backend auto-ends
  /// any room whose heartbeat goes stale (crash-safe cleanup).
  void _startHeartbeat() {
    // Initial heartbeat — catch errors so a transient network issue does not
    // crash the host on entry.
    _liveRepo.heartbeatRoom(widget.room.id).catchError((_) {});
    _heartbeat = Timer.periodic(const Duration(seconds: 30), (_) {
      // Guard: do not heartbeat after the widget has been disposed or the
      // room has ended.
      if (!mounted || _roomEnded) {
        _heartbeat?.cancel();
        _heartbeat = null;
        return;
      }
      _liveRepo.heartbeatRoom(widget.room.id).catchError((_) {});
    });
  }

  void _onReplyToComment(LiveComment comment) {
    setState(() => _replyToComment = comment);
  }

  void _cancelReply() {
    setState(() => _replyToComment = null);
  }

  @override
  Widget build(BuildContext context) {
    // Listen for gift animation triggers.
    ref.listen(giftProvider, (prev, next) {
      if (next.showAnimation && next.lastSentGift != null && mounted) {
        showGiftAnimation(context, event: next.lastSentGift!);
        Future.delayed(const Duration(milliseconds: 2500), () {
          if (mounted) {
            ref.read(giftProvider.notifier).dismissAnimation();
          }
        });
      }
    });

    // Close gracefully when the room ends (host ended it, or the crash-safe
    // cleanup finished it) — realtime status from the backend.
    ref.listen(liveRoomStatusProvider(widget.room.id), (prev, next) {
      if (next.value == 'ended') _handleRoomEnded();
    });
    // Hosts additionally observe their own live flag (covers mock mode where
    // there is no room-status realtime event). ref.listen, never a build-time
    // condition: _handleRoomEnded shows a SnackBar, which is illegal during
    // build.
    ref.listen(liveHostProvider, (prev, next) {
      if (widget.isHost && next.host?.isLive == false) _handleRoomEnded();
    });

    // Listener stage feedback: approval upgrades the mic, rejection shows a
    // toast, leaving the stage mutes again.
    ref.listen(liveStageStatusProvider(widget.room.id), (prev, next) {
      if (!mounted || widget.isHost) return;
      final status = next.value;
      if (status == null) return;
      switch (status.status) {
        case StageStatus.speaker:
          ref.read(liveVoiceProvider.notifier).setPublishEnabled(true);
          if (_stageNotified != 'speaker') {
            _stageNotified = 'speaker';
            _toast('You are on stage — your mic is live');
          }
        case StageStatus.rejected:
          ref.read(liveVoiceProvider.notifier).setPublishEnabled(false);
          if (_stageNotified != 'rejected') {
            _stageNotified = 'rejected';
            _toast(status.message ?? 'The host declined your stage request');
          }
        case StageStatus.pending:
          _stageNotified = 'pending';
        case StageStatus.listener:
          if (_stageNotified == 'speaker') _toast('You left the stage');
          _stageNotified = 'listener';
      }
    });

    // Surface voice-transport errors (e.g. microphone permission denied).
    ref.listen(liveVoiceProvider, (prev, next) {
      if (!mounted || next.status != LiveVoiceStatus.error) return;
      if (next.error == 'microphone_denied') {
        final messenger = ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar();

        if (next.micPermanentlyDenied) {
          messenger.showSnackBar(
            SnackBar(
              content: const Text(
                'Microphone access is disabled. Enable it in Settings '
                'to speak in this room.',
              ),
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.m),
              ),
              action: SnackBarAction(
                label: 'Open Settings',
                onPressed: () {
                  ref.read(liveVoiceProvider.notifier).openSettings();
                },
              ),
            ),
          );
        } else if (next.micRestricted) {
          messenger.showSnackBar(
            SnackBar(
              content: const Text(
                'Microphone access is restricted by your device. '
                'Check your device settings for restrictions.',
              ),
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.m),
              ),
            ),
          );
        } else {
          messenger.showSnackBar(
            SnackBar(
              content: const Text(
                'Microphone permission is needed to speak in this room.',
              ),
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.m),
              ),
            ),
          );
        }
      }
    });

    final isHost = widget.isHost;

    // ── Real authenticated identity ────────────────────────────
    final user = ref.watch(currentUserProvider);
    final myRole = ref.watch(liveRoomMyRoleProvider(widget.room.id)).value ?? 'listener';
    final isModerator = isHost ||
        myRole == 'moderator' ||
        myRole == 'co_host';
    final currentUserId = user?.id ?? 'demo-user';
    final currentUserName = user?.displayName ?? (isHost ? 'Host' : 'Listener');
    final rawAvatar = user?.avatarUrl ?? '';
    final currentUserAvatar = rawAvatar.isEmpty
        ? '1494790108377-be9c29b29330'
        : photoIdFromUrl(rawAvatar);

    // ── Live mode: premium audience HUD + comments + input ──────
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.xxl),
      child: SizedBox(
        height: 480,
        child: Container(
          decoration: const BoxDecoration(gradient: AppGradients.liveRoom),
          child: Stack(
            children: [
              _buildGoldGlow(),

              // ── Audience HUD (header, now speaking, speakers,   ──
              // ── listeners row) — owns the telemetry subscription ──
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: LiveRoomHud(
                  room: widget.room,
                  showStats: _showStats,
                  onToggleStats: () =>
                      setState(() => _showStats = !_showStats),
                  canControl: isHost,
                  onOpenControls: () =>
                      showCreatorLiveControlPanel(context, room: widget.room),
                ),
              ),

              // ── Comment overlay area ──────────────────────────
              Positioned(
                top: 200,
                left: 0,
                right: 0,
                bottom: 60,
                child: LiveCommentOverlay(
                  roomId: widget.room.id,
                  currentUserId: currentUserId,
                  isHost: isHost,
                  isModerator: isModerator,
                  maxVisible: 10,
                  bottomOffset: 0,
                  onReplyToComment: _onReplyToComment,
                  replyToComment: _replyToComment,
                ),
              ),

              // ── Input bar at bottom ───────────────────────────
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: CommentInputWidget(
                  roomId: widget.room.id,
                  currentUserId: currentUserId,
                  currentUserName: currentUserName,
                  currentUserAvatar: currentUserAvatar,
                  currentUserRole: isHost
                      ? CommentAuthorRole.host
                      : CommentAuthorRole.viewer,
                  replyToComment: _replyToComment,
                  onCancelReply: _cancelReply,
                ),
              ),

              // ── Statistics panel (glass overlay, animated) ─────
              Positioned(
                top: 200,
                left: AppSpacing.m,
                right: AppSpacing.m,
                child: IgnorePointer(
                  ignoring: !_showStats,
                  child: AnimatedOpacity(
                    opacity: _showStats ? 1 : 0,
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOut,
                    child: AnimatedSlide(
                      offset: _showStats
                          ? Offset.zero
                          : const Offset(0, -0.12),
                      duration: const Duration(milliseconds: 280),
                      curve: Curves.easeOutCubic,
                      child: AnimatedScale(
                        scale: _showStats ? 1 : 0.97,
                        duration: const Duration(milliseconds: 280),
                        curve: Curves.easeOutCubic,
                        child: LiveStatsPanel(
                          room: widget.room,
                          onClose: () =>
                              setState(() => _showStats = false),
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              // ── Floating reactions ────────────────────────────
              FloatingReactionsLayer(roomId: widget.room.id),
            ],
          ),
        ),
      ),
    );
  }

  /// Graceful room-end flow: notify, then pop after a short beat so the
  /// audience sees the message. Runs once (guarded by [_roomEnded]).
  void _handleRoomEnded() {
    if (!mounted || _roomEnded) return;
    _roomEnded = true;
    _toast('This live room has ended.');
    Future.delayed(const Duration(milliseconds: 1400), () {
      if (mounted) Navigator.of(context).pop();
    });
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.m),
          ),
        ),
      );
  }

  Widget _buildGoldGlow() {
    return Positioned(
      top: -60,
      left: 0,
      right: 0,
      child: Center(
        child: Container(
          width: 300,
          height: 300,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              radius: 0.75,
              colors: [
                AppColors.eco.withValues(alpha: 0x25 / 255),
                AppColors.eco.withValues(alpha: 0),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
