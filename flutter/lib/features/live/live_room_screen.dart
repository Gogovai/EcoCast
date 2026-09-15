import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/supabase_config.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../repositories/authentication_repository.dart';
import '../../repositories/live_repository.dart';
import '../../repositories/podcast_repository.dart' show photoIdFromUrl;
import 'comments/comments.dart';
import 'gift_provider.dart';
import 'live_data.dart';
import 'live_host_data.dart';
import 'live_host_provider.dart';
import 'live_reaction_provider.dart';
import 'live_recorder.dart';
import 'live_room_telemetry_provider.dart';
import 'room_gift_totals_provider.dart';
import 'live_stage_provider.dart';
import 'live_voice_service.dart';
import 'widgets/creator_live_control_panel.dart';
import 'widgets/share_sheet.dart';
import 'widgets/floating_reactions_layer.dart';
import 'widgets/gift_animation_overlay.dart';
import 'widgets/live_host_stage.dart';
import 'widgets/live_participant_grid.dart';
import 'widgets/live_room_hud.dart';
import 'widgets/reaction_fab.dart';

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
/// Layout is a deliberate top-to-bottom hierarchy: room info + controls in
/// the header, the stage (now-speaking + speakers) beneath it, the flowing
/// chat filling the middle, and the composer pinned to the bottom. The room
/// itself never scrolls — only the chat does — so controls stay reachable.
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
  /// resolved by id, or null when resolution failed.
  LiveRoom? _resolvedRoom;

  /// Whether a deep-link resolution is still in flight.
  bool _resolving = true;

  /// When true the deep-linked room could not be resolved (ended, deleted,
  /// or does not exist).
  bool _resolutionFailed = false;

  LiveRoom? get _room => widget.room ?? _resolvedRoom;

  @override
  void initState() {
    super.initState();
    final deepLinkId = widget.roomId;
    if (deepLinkId != null && widget.room == null) {
      // Resolve the room by its app-facing PublicId so deep links land on
      // the real room instead of silently falling back to a seed room.
      Future(() async {
        try {
          final room = await ref
              .read(liveRepositoryProvider)
              .getLiveRoom(deepLinkId);
          if (mounted && room.id != 0) {
            setState(() {
              _resolvedRoom = room;
              _resolving = false;
            });
          } else if (mounted) {
            setState(() {
              _resolutionFailed = true;
              _resolving = false;
            });
          }
        } catch (_) {
          if (mounted) {
            setState(() {
              _resolutionFailed = true;
              _resolving = false;
            });
          }
        }
      });
    } else {
      _resolving = false;
    }
  }

  /// Role-aware exit. Hosts get an explicit choice between leaving the room
  /// (stays live for the audience) and ending it (destructive, confirmed);
  /// listeners just leave. Back-press funnels through the same flow so the
  /// destructive action is never triggered accidentally.
  Future<void> _handleExitRequest() async {
    if (!widget.isHost) {
      Navigator.of(context).pop();
      return;
    }
    final ended = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => _HostExitSheet(
        roomTitle: _room?.title ?? '',
        onLeave: () => Navigator.of(sheetContext).pop(false),
        onEnd: () => Navigator.of(sheetContext).pop(true),
      ),
    );
    if (!mounted || ended == null) return;
    if (ended) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => const _EndRoomDialog(),
      );
      if (!mounted || confirmed != true) return;

      // Stop recording and upload if recording was active.
      if (LiveRecorder.instance.isRecording) {
        if (mounted) {
          _screenToast('Ending live — processing recording...');
        }
        final recording = await LiveRecorder.instance.stop();
        if (recording != null) {
          await _uploadRecording(
            recording.bytes,
            recording.durationSeconds,
            recording.mimeType,
          );
        } else if (mounted) {
          _screenToast(
            'The live session ended, but the recording could not be finalized.',
          );
        }
      }

      await ref.read(liveHostProvider.notifier).endLive();
      if (!mounted) return;
    }
    Navigator.of(context).pop();
  }

  /// Toast from the screen-level state (before the room body exists).
  void _screenToast(String message) {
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

  /// Upload recorded audio and auto-create episode.
  Future<void> _uploadRecording(List<int> bytes, int duration, String mimeType) async {
    if (!mounted) return;
    _screenToast('Processing recording...');
    try {
      final client = SupabaseConfig.tryResolveClient();
      if (client == null) {
        _screenToast('The live session ended, but the recording could not be finalized.');
        return;
      }

      // Convert bytes to base64.
      final base64Data = base64Encode(bytes);

      final result = await client.functions.invoke(
        'finalize-live-recording',
        body: {
          'room_id': _room?.id ?? widget.roomId,
          'audio': base64Data,
          'duration': duration,
          'mime_type': mimeType,
        },
      );

      final data = (result.data as Map?)?.cast<String, dynamic>() ?? const {};
      if (data['ok'] == true) {
        debugPrint('[live_room] Recording uploaded, episode: ${data['episode_public_id']}');
        if (mounted) {
          _screenToast('Recording saved — episode published.');
        }
      } else {
        debugPrint('[live_room] Recording upload failed: $data');
        if (mounted) {
          _screenToast('The live session ended, but the recording could not be finalized.');
        }
      }
    } catch (e) {
      debugPrint('[live_room] Recording upload error: $e');
      if (mounted) {
        _screenToast('The live session ended, but the recording could not be finalized.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // The room is a media surface (like a video player): it keeps the dark
    // stage backdrop in BOTH themes so the on-image (light) HUD and chat
    // palette always read with proper contrast. Light mode is served by the
    // rest of the app — inside the room, dark is the deliberate design.
    return Scaffold(
      backgroundColor: const Color(0xFF15151A),
      // The composer applies the bottom safe-area inset itself; resizing the
      // body for the keyboard would compress the HUD. Chat scrolls instead.
      resizeToAvoidBottomInset: false,
      body: PopScope(
        canPop: !widget.isHost,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _handleExitRequest();
        },
        child: SafeArea(
          bottom: false,
          child: Stack(
            children: [
              if (_room?.coverUrl?.isNotEmpty == true)
                Positioned.fill(
                  child: Image.network(
                    _room!.coverUrl!,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
              // Keep creator artwork visible while ensuring every HUD and
              // chat label remains readable on bright or busy images.
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0x99000000),
                        Color(0xB8000000),
                        Color(0xE6000000),
                      ],
                    ),
                  ),
                ),
              ),

              // ── Resolution states ───────────────────────────────
              if (_resolving)
                const Positioned.fill(
                  child: Center(
                    child: CircularProgressIndicator(
                      color: AppColors.evergreen,
                      strokeWidth: 2.5,
                    ),
                  ),
                )
              else if (_resolutionFailed || _room == null)
                Positioned.fill(
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.wifi_off_rounded,
                            size: 48,
                            color: AppColors.textTertiary,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'Live room unavailable',
                            style: TextStyle(
                              fontFamily: AppTypography.fontFamily,
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'This live room may have ended or no longer exists.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontFamily: AppTypography.fontFamily,
                              fontSize: 13,
                              color: AppColors.textTertiary,
                            ),
                          ),
                          const SizedBox(height: 24),
                          GestureDetector(
                            onTap: () => Navigator.of(context).pop(),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 24,
                                vertical: 12,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.evergreen.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(24),
                              ),
                              child: Text(
                                'Go Back',
                                style: TextStyle(
                                  fontFamily: AppTypography.fontFamily,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.evergreen,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else
                // ── The room experience ──────────────────────────────
                Positioned.fill(
                  child: _LiveRoomBody(
                    room: _room!,
                    isHost: widget.isHost,
                    onExitRequest: _handleExitRequest,
                    onUploadRecording: _uploadRecording,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The room body: HUD pinned to the top, composer pinned to the bottom, and
/// the flowing chat filling the space between.
class _LiveRoomBody extends ConsumerStatefulWidget {
  const _LiveRoomBody({
    required this.room,
    required this.isHost,
    required this.onExitRequest,
    required this.onUploadRecording,
  });

  final LiveRoom room;
  final bool isHost;

  /// Role-aware exit flow (leave / end-room) owned by the screen so the
  /// close button and system back behave identically.
  final VoidCallback onExitRequest;

  /// Upload recording callback — used by the host action rail when manually
  /// stopping a recording.
  final Future<void> Function(List<int> bytes, int duration, String mimeType)? onUploadRecording;

  @override
  ConsumerState<_LiveRoomBody> createState() => _LiveRoomBodyState();
}

class _LiveRoomBodyState extends ConsumerState<_LiveRoomBody> {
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
    // Deferred: `connect` writes notifier state, which Riverpod forbids
    // while the widget tree is building.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Hosts skip joinRoom — start_live_room already created their membership
      // and the heartbeat handles their presence. Listeners call joinRoom to
      // register presence and bump the listener count.
      final future = widget.isHost
          ? Future.value()
          : _joinRoom();
      future.then((_) {
        if (mounted) _connectVoice();
      }).catchError((error) {
        debugPrint('[live_room] joinRoom failed: $error');
        if (mounted) _toast('Could not join this live room.');
      });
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
      try {
        voice.disconnect();
      } catch (_) {
        // Provider may already be disposed — safe to ignore.
      }
      repo.leaveRoom(roomId).catchError((e) {
        debugPrint('[live_room] leaveRoom failed: $e');
      });
    });
    super.dispose();
  }

  /// Registers presence + bumps listener counters on the backend.
  Future<void> _joinRoom() {
    return _liveRepo.joinRoom(widget.room.id);
  }

  /// Connects the LiveKit voice room (hosts publish, listeners listen).
  void _connectVoice() {
    final user = ref.read(currentUserProvider);
    if (user == null) return;
    ref
        .read(liveVoiceProvider.notifier)
        .connect(widget.room.id, canPublish: widget.isHost, user: user)
        .then((_) {
      // Start recording after voice connection is established for hosts.
      if (widget.isHost && mounted) {
        _startRecording();
      }
    });
  }

  /// Start capturing host audio for live-to-podcast recording.
  void _startRecording() {
    final voiceState = ref.read(liveVoiceProvider);
    if (voiceState.status != LiveVoiceStatus.connected) return;
    final room = ref.read(liveVoiceProvider.notifier).room;
    if (room == null) return;
    LiveRecorder.instance.start(room).then((ok) {
      if (ok) debugPrint('[live_room] Recording started');
      if (!ok && mounted) {
        _toast('Live audio is active, but recording could not be started.');
      }
    });
  }

  /// Keeps the room alive while the host is streaming — the backend auto-ends
  /// any room whose heartbeat goes stale (crash-safe cleanup).
  void _startHeartbeat() {
    // Initial heartbeat — catch errors so a transient network issue does not
    // crash the host on entry.
    _liveRepo.heartbeatRoom(widget.room.id).catchError((e) {
      debugPrint('[live_room] initial heartbeat failed: $e');
    });
    _heartbeat = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!mounted || _roomEnded) {
        _heartbeat?.cancel();
        _heartbeat = null;
        return;
      }
      _liveRepo.heartbeatRoom(widget.room.id).catchError((e) {
        debugPrint('[live_room] heartbeat failed: $e');
      });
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
        final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();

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
    final myRole =
        ref.watch(liveRoomMyRoleProvider(widget.room.id)).value ?? 'listener';
    final isModerator = isHost || myRole == 'moderator' || myRole == 'co_host';
    final currentUserId = user?.id ?? 'demo-user';
    final currentUserName = user?.displayName ?? (isHost ? 'Host' : 'Listener');
    final rawAvatar = user?.avatarUrl ?? '';
    final currentUserAvatar = rawAvatar.isEmpty
        ? '1494790108377-be9c29b29330'
        : photoIdFromUrl(rawAvatar);

    // ── Full-bleed room: HUD top, stage, grid, chat middle, composer bottom
    // Merge real LiveKit speaking events with the telemetry.
    final voice = ref.watch(liveVoiceProvider);
    final voiceSpeaking = voice.speaking;
    final telemetry = ref.watch(liveRoomTelemetryProvider);
    final LiveRoomStats stats = telemetry.stats ?? fallbackRoomStats(widget.room);
    // Real per-participant gift totals from the room's gift stream.
    final giftTotals =
        ref.watch(roomGiftTotalsProvider(widget.room.id)).value ??
            const <String, int>{};
    final enrichedSpeakers = [
      for (final s in stats.speakers)
        s.copyWith(
          speaking: s.speaking || voiceSpeaking.contains(s.id),
          giftCount: giftTotals[s.id] ?? 0,
        ),
    ];
    final hostSpeaking = stats.hostSpeaking ||
        voiceSpeaking.contains(
          stats.speakers.any((s) => s.isHost)
              ? stats.speakers.firstWhere((s) => s.isHost).id
              : '',
        );

    return Column(
      children: [
        // ── Room header: host identity, listeners, ranking/gift ──
        LiveRoomHud(
          room: widget.room,
          showStats: _showStats,
          onToggleStats: () => setState(() => _showStats = !_showStats),
          canControl: isHost,
          onOpenControls: () =>
              showCreatorLiveControlPanel(context, room: widget.room),
          onOpenShareSheet: () => showShareSheet(
            context,
            roomId: widget.room.id,
            roomTitle: widget.room.title,
          ),
          onExitRequest: widget.onExitRequest,
        ),

        // ── Host stage: large centered avatar ────────────────────
        // Listeners see real audio states: an explicit Enable-audio control
        // when autoplay is blocked, or a waiting/error line until the host's
        // audio actually plays. Never a fake "live" with dead audio.
        Stack(
          children: [
            LiveHostStageSection(
              host: widget.room.host,
              speaking: hostSpeaking,
              micActive: hostSpeaking,
            ),
            if (!isHost &&
                voice.status == LiveVoiceStatus.connected &&
                voice.needsAudioUnlock)
              Positioned.fill(
                child: Center(
                  child: _AudioGateButton(
                    label: 'Tap to enable audio',
                    icon: Icons.volume_up_rounded,
                    onTap: () => ref.read(liveVoiceProvider.notifier).unlockAudio(),
                  ),
                ),
              ),
          ],
        ),
        if (!isHost &&
            voice.status == LiveVoiceStatus.connected &&
            !voice.remoteAudioPlaying &&
            !voice.needsAudioUnlock)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: Center(
              child: Text(
                voice.remoteAudioFailed
                    ? 'Connected to the live room, but audio is not currently available.'
                    : 'Waiting for the host\'s audio…',
                style: const TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.meta,
                  color: AppColors.onImageSecondary,
                ),
              ),
            ),
          ),

        // ── Participant grid: 4-column speaker layout ───────────
        LiveParticipantGrid(speakers: enrichedSpeakers),

        const SizedBox(height: AppSpacing.s),

        // ── Chat feed (fills remaining space, scrolls) ──────────
        Expanded(
          child: Stack(
            children: [
              // ── Comment overlay area (owns its own scrolling) ──
              Positioned.fill(
                child: LiveCommentOverlay(
                  roomId: widget.room.id,
                  currentUserId: currentUserId,
                  isHost: isHost,
                  isModerator: isModerator,
                  maxVisible: 10,
                  bottomOffset: AppSpacing.s,
                  onReplyToComment: _onReplyToComment,
                  replyToComment: _replyToComment,
                ),
              ),

              // ── Statistics panel ────────────────────────────────
              Positioned(
                top: 0,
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

              // ── Floating reactions ────────────────────────────
              Positioned.fill(
                child: FloatingReactionsLayer(roomId: widget.room.id),
              ),
            ],
          ),
        ),

        // ── Bottom interaction area ──────────────────────────────
        // Hosts get the creator action rail + a compact chat input.
        // Listeners get the full comment input + floating reaction.
        if (isHost)
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _CreatorRoomActionRail(
                room: widget.room,
                onOpenControls: () =>
                    showCreatorLiveControlPanel(context, room: widget.room),
                onEndRoom: widget.onExitRequest,
                onUploadRecording: widget.onUploadRecording,
                onOpenShareSheet: () => showShareSheet(
                  context,
                  roomId: widget.room.id,
                  roomTitle: widget.room.title,
                ),
              ),
              CommentInputWidget(
                roomId: widget.room.id,
                currentUserId: currentUserId,
                currentUserName: currentUserName,
                currentUserAvatar: currentUserAvatar,
                currentUserRole: CommentAuthorRole.host,
                replyToComment: _replyToComment,
                onCancelReply: _cancelReply,
              ),
            ],
          )
        else
          Stack(
            alignment: Alignment.bottomRight,
            children: [
              CommentInputWidget(
                roomId: widget.room.id,
                currentUserId: currentUserId,
                currentUserName: currentUserName,
                currentUserAvatar: currentUserAvatar,
                currentUserRole: CommentAuthorRole.viewer,
                replyToComment: _replyToComment,
                onCancelReply: _cancelReply,
              ),
              Positioned(
                right: AppSpacing.xs,
                bottom: AppSpacing.s + 72,
                child: LiveReactionFloatingButton(
                  key: const ValueKey('live-reaction-fab'),
                  roomId: widget.room.id,
                ),
              ),
            ],
          ),
      ],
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
}

class _CreatorRoomActionRail extends ConsumerWidget {
  const _CreatorRoomActionRail({
    required this.room,
    required this.onOpenControls,
    required this.onEndRoom,
    required this.onUploadRecording,
    this.onOpenShareSheet,
  });

  final LiveRoom room;
  final VoidCallback onOpenControls;
  final VoidCallback onEndRoom;
  final Future<void> Function(List<int> bytes, int duration, String mimeType)? onUploadRecording;
  final VoidCallback? onOpenShareSheet;

  Future<void> _toggleRecording(WidgetRef ref, bool currentlyRecording) async {
    final recorder = LiveRecorder.instance;
    if (currentlyRecording) {
      final result = await recorder.stop();
      // Upload the recording if we got bytes back.
      if (result != null && onUploadRecording != null) {
        await onUploadRecording!(result.bytes, result.durationSeconds, result.mimeType);
      }
    } else {
      final liveKitRoom = ref.read(liveVoiceProvider.notifier).room;
      if (liveKitRoom == null) return;
      final started = await recorder.start(liveKitRoom);
      if (!started) return;
    }
    await ref
      .read(liveHostProvider.notifier)
      .setRecording(!currentlyRecording);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final voice = ref.watch(liveVoiceProvider);
    final host = ref.watch(liveHostProvider).host;
    final isRecording = host?.isRecording ?? LiveRecorder.instance.isRecording;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.m,
          AppSpacing.s,
          AppSpacing.m,
          AppSpacing.m,
        ),
        child: Row(
          children: [
            _CreatorRailButton(
              icon: voice.micEnabled ? Icons.mic_rounded : Icons.mic_off_rounded,
              label: voice.micEnabled ? 'Mic on' : 'Mic off',
              onTap: () => ref
                  .read(liveVoiceProvider.notifier)
                  .setMicrophoneEnabled(!voice.micEnabled),
            ),
            const SizedBox(width: AppSpacing.s),
            Expanded(
              child: FilledButton.icon(
                onPressed: () => _toggleRecording(ref, isRecording),
                icon: Icon(
                  isRecording ? Icons.stop_circle_outlined : Icons.fiber_manual_record_rounded,
                  size: 18,
                ),
                label: Text(isRecording ? 'Recording' : 'Record live'),
                style: FilledButton.styleFrom(
                  backgroundColor: isRecording ? AppColors.red : AppColors.eco,
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(48),
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.s),
            _CreatorRailButton(
              icon: Icons.tune_rounded,
              label: 'Controls',
              onTap: onOpenControls,
            ),
            const SizedBox(width: AppSpacing.s),
            if (onOpenShareSheet != null)
              _CreatorRailButton(
                icon: Icons.ios_share_rounded,
                label: 'Share',
                onTap: onOpenShareSheet!,
              ),
            const SizedBox(width: AppSpacing.s),
            _CreatorRailButton(
              icon: Icons.stop_rounded,
              label: 'End',
              destructive: true,
              onTap: onEndRoom,
            ),
          ],
        ),
      ),
    );
  }
}

class _CreatorRailButton extends StatelessWidget {
  const _CreatorRailButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.destructive = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: IconButton.filledTonal(
        onPressed: onTap,
        tooltip: label,
        icon: Icon(icon),
        style: IconButton.styleFrom(
          foregroundColor: destructive ? Colors.white : AppColors.onImage,
          backgroundColor: destructive
              ? AppColors.red.withValues(alpha: 0.8)
              : Colors.white.withValues(alpha: 0.1),
          minimumSize: const Size(48, 48),
        ),
      ),
    );
  }
}

/// Host exit sheet: an explicit, unambiguous choice between leaving the room
/// (it stays live for the audience) and ending it (destructive, confirmed by
/// a dialog). Reached from the top-left close button and system back.
class _HostExitSheet extends StatelessWidget {
  const _HostExitSheet({
    required this.roomTitle,
    required this.onLeave,
    required this.onEnd,
  });

  final String roomTitle;
  final VoidCallback onLeave;
  final VoidCallback onEnd;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        margin: const EdgeInsets.all(AppSpacing.m),
        padding: const EdgeInsets.all(AppSpacing.m),
        decoration: BoxDecoration(
          color: AppColors.darkCard,
          borderRadius: BorderRadius.circular(AppRadius.xl),
          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              roomTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.body,
                fontWeight: FontWeight.w700,
                color: AppColors.onImage,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            const Text(
              'You are the host of this room',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.meta,
                color: AppColors.onImageSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.m),
            // Leave keeps the room alive — the safe, non-destructive choice.
            FilledButton.tonal(
              onPressed: onLeave,
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white.withValues(alpha: 0.08),
                foregroundColor: AppColors.onImage,
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.m),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.l),
                ),
              ),
              child: const Text('Leave room (stays live)'),
            ),
            const SizedBox(height: AppSpacing.s),
            // End room is destructive and clearly styled as such; it also
            // asks for confirmation before anything happens.
            FilledButton(
              onPressed: onEnd,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.coral,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.m),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.l),
                ),
              ),
              child: const Text('End room for everyone'),
            ),
            const SizedBox(height: AppSpacing.xs),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text(
                'Cancel',
                style: TextStyle(color: AppColors.onImageSecondary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Destructive-action confirmation for ending the room. The primary action
/// is visually distinct from the cancel so the destructive choice can never
/// be confused with the safe one.
class _EndRoomDialog extends StatelessWidget {
  const _EndRoomDialog();

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.darkCard,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.xl),
      ),
      title: const Text(
        'End live room?',
        style: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: AppTypography.titleS,
          fontWeight: FontWeight.w700,
          color: AppColors.onImage,
        ),
      ),
      content: const Text(
        'The room closes for you and every listener. This cannot be undone.',
        style: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: AppTypography.body,
          color: AppColors.onImageSecondary,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text(
            'Cancel',
            style: TextStyle(color: AppColors.onImageSecondary),
          ),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.coral,
            foregroundColor: Colors.white,
          ),
          child: const Text('End room'),
        ),
      ],
    );
  }
}

/// Autoplay-unlock gate: the browser blocked remote-audio playback, so the
/// listener must tap to unlock. Rendered over the host stage, styled to the
/// EcoCast dark live palette.
class _AudioGateButton extends StatelessWidget {
  const _AudioGateButton({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(32),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.l,
            vertical: AppSpacing.m,
          ),
          decoration: BoxDecoration(
            color: AppColors.evergreen.withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(32),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.35),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.volume_up_rounded, color: Colors.white, size: 20),
              const SizedBox(width: AppSpacing.s),
              Text(
                label,
                style: const TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.body,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
