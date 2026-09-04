import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/supabase_config.dart';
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
  final bool isHost;
}

/// Deep-link arguments for `/live-room/:id` — rooms are addressable by id.
class LiveRoomDeepLinkArgs {
  const LiveRoomDeepLinkArgs({required this.roomId, this.isHost = false});

  final int roomId;
  final bool isHost;
}

/// Full-screen live room experience — the audience HUD (speakers, listeners,
/// telemetry), live comments, emoji reactions and gift animations.
class LiveRoomScreen extends ConsumerStatefulWidget {
  const LiveRoomScreen({
    super.key,
    this.room,
    this.isHost = false,
    this.roomId,
  });

  final LiveRoom? room;
  final int? roomId;
  final bool isHost;

  @override
  ConsumerState<LiveRoomScreen> createState() => _LiveRoomScreenState();
}

class _LiveRoomScreenState extends ConsumerState<LiveRoomScreen> {
  LiveRoom? _resolvedRoom;
  Object? _roomLoadError;
  bool _resolvingRoom = false;

  /// Demo mode may use seed data, but a configured/production build must
  /// never hide a failed deep-link lookup by opening an unrelated mock room.
  LiveRoom? get _room =>
      widget.room ??
      _resolvedRoom ??
      (!SupabaseConfig.isConfigured ? mockLiveRooms.first : null);

  @override
  void initState() {
    super.initState();
    final deepLinkId = widget.roomId;
    if (deepLinkId != null && widget.room == null) {
      _resolvingRoom = true;
      Future(() async {
        try {
          final room = await ref.read(liveRepositoryProvider).getLiveRoom(deepLinkId);
          if (!mounted) return;
          if (room.id != 0) {
            setState(() {
              _resolvedRoom = room;
              _resolvingRoom = false;
            });
          } else {
            setState(() {
              _roomLoadError = StateError('Live room not found');
              _resolvingRoom = false;
            });
          }
        } catch (error) {
          if (!mounted) return;
          setState(() {
            _roomLoadError = error;
            _resolvingRoom = false;
          });
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final room = _room;
    if (room == null) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: _resolvingRoom
                  ? const CircularProgressIndicator()
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.podcasts_rounded, size: 48),
                        const SizedBox(height: AppSpacing.m),
                        Text(
                          'Live room unavailable',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: AppSpacing.s),
                        Text(
                          _roomLoadError == null
                              ? 'This live room could not be opened.'
                              : 'This live room no longer exists or is not available.',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        const SizedBox(height: AppSpacing.l),
                        FilledButton(
                          onPressed: () => Navigator.of(context).pop(),
                          child: const Text('Go back'),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFF0D0D0D),
      body: SafeArea(
        child: Stack(
          children: [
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
                    FeaturedRoomCard(room: room, isHost: widget.isHost),
                  ],
                ),
              ),
            ),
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

class FeaturedRoomCard extends ConsumerStatefulWidget {
  const FeaturedRoomCard({
    super.key,
    required this.room,
    this.isHost = false,
  });

  final LiveRoom room;
  final bool isHost;

  @override
  ConsumerState<FeaturedRoomCard> createState() => _FeaturedRoomCardState();
}

class _FeaturedRoomCardState extends ConsumerState<FeaturedRoomCard> {
  LiveComment? _replyToComment;
  bool _showStats = false;
  late final LiveReactionNotifier _reactionNotifier;
  late final LiveVoiceNotifier _voice;
  late final LiveRepository _liveRepo;
  Timer? _heartbeat;
  String _stageNotified = '';
  bool _roomEnded = false;

  @override
  void initState() {
    super.initState();
    _reactionNotifier = ref.read(liveReactionProvider.notifier);
    _voice = ref.read(liveVoiceProvider.notifier);
    _liveRepo = ref.read(liveRepositoryProvider);
    _reactionNotifier.startListening(widget.room.id);
    _joinRoom();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _connectVoice();
    });
    if (widget.isHost) _startHeartbeat();
  }

  @override
  void dispose() {
    _heartbeat?.cancel();
    _heartbeat = null;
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

  void _joinRoom() {
    _liveRepo.joinRoom(widget.room.id).catchError((_) {});
  }

  void _connectVoice() {
    final user = ref.read(currentUserProvider);
    if (user == null) return;
    ref.read(liveVoiceProvider.notifier).connect(
          widget.room.id,
          canPublish: widget.isHost,
          user: user,
        );
  }

  void _startHeartbeat() {
    _liveRepo.heartbeatRoom(widget.room.id).catchError((_) {});
    _heartbeat = Timer.periodic(const Duration(seconds: 30), (_) {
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
    ref.listen(giftProvider, (prev, next) {
      if (next.showAnimation && next.lastSentGift != null && mounted) {
        showGiftAnimation(context, event: next.lastSentGift!);
        Future.delayed(const Duration(milliseconds: 2500), () {
          if (mounted) ref.read(giftProvider.notifier).dismissAnimation();
        });
      }
    });

    ref.listen(liveRoomStatusProvider(widget.room.id), (prev, next) {
      if (next.value == 'ended') _handleRoomEnded();
    });
    ref.listen(liveHostProvider, (prev, next) {
      if (widget.isHost && next.host?.isLive == false) _handleRoomEnded();
    });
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
    ref.listen(liveVoiceProvider, (prev, next) {
      if (!mounted || next.status != LiveVoiceStatus.error) return;
      if (next.error == 'microphone_denied') {
        final messenger = ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar();
        if (next.micPermanentlyDenied) {
          messenger.showSnackBar(
            SnackBar(
              content: const Text(
                'Microphone access is disabled. Enable it in Settings to speak in this room.',
              ),
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.m),
              ),
              action: SnackBarAction(
                label: 'Open Settings',
                onPressed: () =>
                    ref.read(liveVoiceProvider.notifier).openSettings(),
              ),
            ),
          );
        } else if (next.micRestricted) {
          messenger.showSnackBar(
            SnackBar(
              content: const Text(
                'Microphone access is restricted by your device. Check your device settings for restrictions.',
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
    final user = ref.watch(currentUserProvider);
    final myRole = ref.watch(liveRoomMyRoleProvider(widget.room.id)).value ?? 'listener';
    final isModerator = isHost || myRole == 'moderator' || myRole == 'co_host';
    final currentUserId = user?.id ?? 'demo-user';
    final currentUserName = user?.displayName ?? (isHost ? 'Host' : 'Listener');
    final rawAvatar = user?.avatarUrl ?? '';
    final currentUserAvatar = rawAvatar.isEmpty
        ? '1494790108377-be9c29b29330'
        : photoIdFromUrl(rawAvatar);

    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.xxl),
      child: SizedBox(
        height: 480,
        child: Container(
          decoration: const BoxDecoration(gradient: AppGradients.liveRoom),
          child: Stack(
            children: [
              _buildGoldGlow(),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: LiveRoomHud(
                  room: widget.room,
                  showStats: _showStats,
                  onToggleStats: () => setState(() => _showStats = !_showStats),
                  canControl: isHost,
                  onOpenControls: () => showCreatorLiveControlPanel(
                    context,
                    room: widget.room,
                  ),
                ),
              ),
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
                      offset: _showStats ? Offset.zero : const Offset(0, -0.12),
                      duration: const Duration(milliseconds: 280),
                      curve: Curves.easeOutCubic,
                      child: AnimatedScale(
                        scale: _showStats ? 1 : 0.97,
                        duration: const Duration(milliseconds: 280),
                        curve: Curves.easeOutCubic,
                        child: LiveStatsPanel(
                          room: widget.room,
                          onClose: () => setState(() => _showStats = false),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              FloatingReactionsLayer(roomId: widget.room.id),
            ],
          ),
        ),
      ),
    );
  }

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
