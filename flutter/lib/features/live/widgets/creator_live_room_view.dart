import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_glass.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/avatar.dart';
import '../../../core/widgets/glass_container.dart';
import '../../../repositories/authentication_repository.dart';
import '../../../repositories/podcast_repository.dart' show photoIdFromUrl;
import '../comments/comments.dart';
import '../live_data.dart';
import '../live_host_provider.dart';
import '../live_recorder.dart';
import '../live_room_telemetry_provider.dart';
import '../live_voice_service.dart';
import '../room_gift_totals_provider.dart';
import 'creator_bottom_dock.dart';
import 'floating_reactions_layer.dart';
import 'live_invite_sheet.dart';
import 'live_participant_grid.dart';
import 'live_room_hud.dart';
import 'live_sound_check_sheet.dart';

/// The **creator** live-room interface — deliberately a different screen from
/// the audience experience.
///
/// Layout:
/// ```text
/// [share]        Room title          [12] [⏻]
///                 ● 00:11:46
///         ── co-host / speaker grid (4 × 2) ──
///         ── activity + chat feed ───────────
///         [ mic ]  [ ● Record / ■ Stop ]  [ 👥 ]  [ 💬 ]
/// ```
///
/// The creator never sees the audience chrome (follow button, listener
/// avatars row, host spotlight stage, floating reaction FAB). What they get
/// instead is stage management: a co-host grid where each speaker is
/// tappable for moderation, the spotlight queue (call-ins), live recording
/// control and the end-live power control.
class CreatorLiveRoomView extends ConsumerStatefulWidget {
  const CreatorLiveRoomView({
    super.key,
    required this.room,
    required this.onExitRequest,
    required this.onOpenControls,
    required this.onOpenShareSheet,
    required this.onUploadRecording,
    this.replyToComment,
    this.onReplyToComment,
    this.onCancelReply,
  });

  final LiveRoom room;

  /// Role-aware exit flow (leave / end live) owned by the room screen.
  final VoidCallback onExitRequest;

  /// Opens the creator control panel (status, guest queue, room, audience).
  final VoidCallback onOpenControls;

  final VoidCallback onOpenShareSheet;

  final Future<void> Function(List<int> bytes, int duration, String mimeType)?
  onUploadRecording;

  final LiveComment? replyToComment;
  final ValueChanged<LiveComment>? onReplyToComment;
  final VoidCallback? onCancelReply;

  @override
  ConsumerState<CreatorLiveRoomView> createState() =>
      _CreatorLiveRoomViewState();
}

class _CreatorLiveRoomViewState extends ConsumerState<CreatorLiveRoomView> {
  bool _chatOpen = false;

  /// Session-cap events from the recorder (final warning + hard stop).
  StreamSubscription<LiveRecordingEvent>? _recordingEvents;

  @override
  void initState() {
    super.initState();
    _recordingEvents = LiveRecorder.instance.events.listen(_onRecordingEvent);
  }

  @override
  void dispose() {
    _recordingEvents?.cancel();
    super.dispose();
  }

  /// A session may not run past the platform cap: warn the host near the end,
  /// then stop, publish and tell them plainly what happened.
  void _onRecordingEvent(LiveRecordingEvent event) {
    if (!mounted) return;
    switch (event.kind) {
      case LiveRecordingEventKind.warning:
        final left = event.remaining ?? Duration.zero;
        _toast(
          '${left.inMinutes} minutes left in this session — it will end and '
          'publish automatically.',
        );
      case LiveRecordingEventKind.maxDurationReached:
        _finalizeAtCap();
    }
  }

  Future<void> _finalizeAtCap() async {
    _toast('Session limit reached — publishing the recording…');
    final recording = await LiveRecorder.instance.stop();
    await ref.read(liveHostProvider.notifier).setRecording(false);
    if (!mounted) return;
    if (recording == null) {
      _toast(
        'The live session ended, but the recording could not be finalized.',
      );
      return;
    }
    await widget.onUploadRecording?.call(
      recording.bytes,
      recording.durationSeconds,
      recording.mimeType,
    );
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }

  Future<void> _renameRoom() async {
    final controller = TextEditingController(text: widget.room.title);
    final next = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF1E1E26),
        title: const Text(
          'Room title',
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.bodyL,
            fontWeight: FontWeight.w700,
            color: AppColors.onImage,
          ),
        ),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 60,
          style: const TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.body,
            color: AppColors.onImage,
          ),
          decoration: const InputDecoration(
            hintText: 'Name your live room',
            counterStyle: TextStyle(color: AppColors.onImageTertiary),
          ),
          onSubmitted: (value) => Navigator.of(dialogContext).pop(value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (next == null || next.isEmpty || next == widget.room.title) return;
    await ref.read(liveHostProvider.notifier).setRoomTitle(next);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('Room title updated.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> _editGreeting() async {
    final current = ref.read(liveHostProvider).host?.greetingMessage ?? '';
    final controller = TextEditingController(text: current);
    final next = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF1E1E26),
        title: const Text(
          'Listener greeting',
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.bodyL,
            fontWeight: FontWeight.w700,
            color: AppColors.onImage,
          ),
        ),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 160,
          maxLines: 3,
          style: const TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.body,
            color: AppColors.onImage,
          ),
          decoration: const InputDecoration(
            hintText: 'Welcome listeners to your room',
            counterStyle: TextStyle(color: AppColors.onImageTertiary),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (next == null || next == current) return;
    await ref.read(liveHostProvider.notifier).setGreetingMessage(next);
    if (mounted) _toast('Listener greeting updated.');
  }

  /// Per-speaker moderation for the creator — mute, promote or remove.
  Future<void> _openSpeakerModeration(LiveSpeaker speaker) async {
    if (speaker.isHost) return;
    final hostState = ref.read(liveHostProvider);
    final member = hostState.audience
        .where((m) => m.id == speaker.id)
        .firstOrNull;
    final muted = member?.muted ?? !speaker.speaking;

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF1B1B22),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadius.xxl),
        ),
      ),
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.s),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // ── Header: who is being moderated ───────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.l,
                  AppSpacing.s,
                  AppSpacing.l,
                  AppSpacing.m,
                ),
                child: Row(
                  children: [
                    Avatar(photoId: speaker.avatar, size: 40),
                    const SizedBox(width: AppSpacing.m),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            speaker.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: AppTypography.fontFamily,
                              fontSize: AppTypography.body,
                              fontWeight: FontWeight.w700,
                              color: AppColors.onImage,
                            ),
                          ),
                          Text(
                            muted ? 'Muted on stage' : 'Live on stage',
                            style: TextStyle(
                              fontFamily: AppTypography.fontFamily,
                              fontSize: AppTypography.caption,
                              color: muted
                                  ? AppColors.onImageTertiary
                                  : AppColors.ecoLight,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, color: Color(0x1AFFFFFF)),

              _ModerationAction(
                icon: muted ? Icons.mic_rounded : Icons.mic_off_rounded,
                label: muted ? 'Unmute speaker' : 'Mute speaker',
                onTap: () async {
                  Navigator.of(sheetContext).pop();
                  final notifier = ref.read(liveHostProvider.notifier);
                  if (muted) {
                    await notifier.unmuteAudienceMember(speaker.id);
                  } else {
                    await notifier.muteAudienceMember(speaker.id);
                  }
                },
              ),
              _ModerationAction(
                icon: Icons.star_rounded,
                label: 'Make co-host',
                onTap: () async {
                  Navigator.of(sheetContext).pop();
                  await ref
                      .read(liveHostProvider.notifier)
                      .setMemberRole(speaker.id, 'co_host');
                },
              ),
              _ModerationAction(
                icon: Icons.person_remove_alt_1_rounded,
                label: 'Remove from stage',
                onTap: () async {
                  Navigator.of(sheetContext).pop();
                  await ref
                      .read(liveHostProvider.notifier)
                      .removeSpeaker(speaker.id);
                },
              ),
              _ModerationAction(
                icon: Icons.block_rounded,
                label: 'Remove from room',
                destructive: true,
                onTap: () async {
                  Navigator.of(sheetContext).pop();
                  await ref
                      .read(liveHostProvider.notifier)
                      .removeAudienceMember(speaker.id);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final telemetry = ref.watch(liveRoomTelemetryProvider);
    final stats = telemetry.stats ?? fallbackRoomStats(widget.room);
    final voice = ref.watch(liveVoiceProvider);
    final hostState = ref.watch(liveHostProvider);
    final isRecording =
        hostState.host?.isRecording ?? LiveRecorder.instance.isRecording;
    final giftTotals =
        ref.watch(roomGiftTotalsProvider(widget.room.id)).value ??
        const <String, int>{};
    final user = ref.watch(currentUserProvider);
    final currentUserId = user?.id ?? 'demo-user';
    final currentUserName = user?.displayName ?? 'Host';
    final rawAvatar = user?.avatarUrl ?? '';
    final currentUserAvatar = rawAvatar.isEmpty
        ? '1494790108377-be9c29b29330'
        : photoIdFromUrl(rawAvatar);
    final pendingRequests = hostState.requests.length;

    // Merge real LiveKit speaking events with the telemetry snapshot so the
    // grid reflects who is actually publishing audio.
    final speakers = [
      for (final s in stats.speakers)
        s.copyWith(
          speaking: s.speaking || voice.speaking.contains(s.id),
          giftCount: giftTotals[s.id] ?? 0,
        ),
    ];

    return Column(
      children: [
        // ── Creator header: share · title + live timer · power ─────
        _CreatorRoomHeader(
          title: widget.room.title,
          listeners: stats.listeners,
          startedAt: stats.startedAt,
          isRecording: isRecording,
          onRename: _renameRoom,
          onShare: widget.onOpenShareSheet,
          onEndLive: widget.onExitRequest,
        ),

        // ── Honest audio/recording state (no fake "LIVE") ──────────
        _CreatorAudioStatusStrip(voice: voice, isRecording: isRecording),

        const SizedBox(height: AppSpacing.xs),

        // ── Session controls: call-ins gate, sound check ───────────
        _CreatorSessionRow(
          onOpenControls: widget.onOpenControls,
          onEditGreeting: _editGreeting,
          onSoundCheck: () =>
              showLiveSoundCheckSheet(context, room: widget.room),
        ),

        // ── Call-in queue banner ──────────────────────────────────
        if (pendingRequests > 0)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.s),
            child: GestureDetector(
              onTap: widget.onOpenControls,
              behavior: HitTestBehavior.opaque,
              child: GlassContainer(
                spec: GlassSpec(
                  background: AppColors.amber.withValues(alpha: 0.16),
                  blurSigma: 18,
                  saturation: 1.4,
                  borderColor: AppColors.amber.withValues(alpha: 0.4),
                ),
                borderRadius: BorderRadius.circular(AppRadius.circle),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.m,
                  vertical: AppSpacing.xxsPlus,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.pan_tool_alt_rounded,
                      size: 13,
                      color: AppColors.amber,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Text(
                      pendingRequests == 1
                          ? '1 listener wants to speak'
                          : '$pendingRequests listeners want to speak',
                      style: const TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.caption,
                        fontWeight: FontWeight.w700,
                        color: AppColors.onImage,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    const Text(
                      'Review',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.caption,
                        fontWeight: FontWeight.w800,
                        color: AppColors.amber,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

        // ── Co-host / speaker grid (tap a speaker to moderate) ─────
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.s),
          child: LiveParticipantGrid(
            speakers: speakers,
            onTapSpeaker: _openSpeakerModeration,
            onTapEmptySlot: () => showLiveInviteSheet(
              context,
              room: widget.room,
              audience: ref.read(liveHostProvider).audience,
            ),
          ),
        ),

        const SizedBox(height: AppSpacing.s),

        // ── Activity + chat feed ──────────────────────────────────
        Expanded(
          child: Stack(
            children: [
              Positioned.fill(
                child: LiveCommentOverlay(
                  roomId: widget.room.id,
                  currentUserId: currentUserId,
                  isHost: true,
                  isModerator: true,
                  maxVisible: 10,
                  bottomOffset: AppSpacing.s,
                  onReplyToComment: widget.onReplyToComment,
                  replyToComment: widget.replyToComment,
                ),
              ),
              Positioned.fill(
                child: FloatingReactionsLayer(roomId: widget.room.id),
              ),
            ],
          ),
        ),

        // ── Chat composer (only while the chat toggle is on) ───────
        if (_chatOpen)
          CommentInputWidget(
            roomId: widget.room.id,
            currentUserId: currentUserId,
            currentUserName: currentUserName,
            currentUserAvatar: currentUserAvatar,
            currentUserRole: CommentAuthorRole.host,
            replyToComment: widget.replyToComment,
            onCancelReply: widget.onCancelReply,
          ),

        // ── Creator dock: mic · record/stop · call-ins · chat ──────
        CreatorBottomDock(
          room: widget.room,
          chatOpen: _chatOpen,
          onToggleChat: () => setState(() => _chatOpen = !_chatOpen),
          onOpenControls: widget.onOpenControls,
          onUploadRecording: widget.onUploadRecording,
        ),
      ],
    );
  }
}

/// Creator header — the studio top bar:
/// `[share] title (tap to rename) [● timer] [listeners] [power]`.
class _CreatorRoomHeader extends StatelessWidget {
  const _CreatorRoomHeader({
    required this.title,
    required this.listeners,
    required this.startedAt,
    required this.isRecording,
    required this.onRename,
    required this.onShare,
    required this.onEndLive,
  });

  final String title;
  final int listeners;
  final DateTime startedAt;
  final bool isRecording;
  final VoidCallback onRename;
  final VoidCallback onShare;
  final VoidCallback onEndLive;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.m,
        AppSpacing.s,
        AppSpacing.m,
        0,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Share (left) ─────────────────────────────────────────
          HudIconButton(
            icon: Icons.ios_share_rounded,
            size: 34,
            onTap: onShare,
            semanticsLabel: 'Share room',
          ),

          // ── Centered title + live timer ──────────────────────────
          Expanded(
            child: GestureDetector(
              onTap: onRename,
              behavior: HitTestBehavior.opaque,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.xs,
                          vertical: AppSpacing.xxs,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.coral.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(AppRadius.xs),
                          border: Border.all(
                            color: AppColors.coral.withValues(alpha: 0.5),
                          ),
                        ),
                        child: const Text(
                          'LIVE',
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: AppTypography.micro,
                            fontWeight: FontWeight.w800,
                            letterSpacing: AppTypography.trackingWide,
                            color: AppColors.coral,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Flexible(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: AppTypography.bodyL,
                            fontWeight: FontWeight.w800,
                            color: AppColors.onImage,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      const Icon(
                        Icons.edit_rounded,
                        size: 12,
                        color: AppColors.onImageTertiary,
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xxs),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const _PulsingDot(color: AppColors.coral),
                      const SizedBox(width: AppSpacing.xs),
                      LiveDurationTimer(
                        startedAt: startedAt,
                        style: const TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: AppTypography.body,
                          fontWeight: FontWeight.w700,
                          letterSpacing: AppTypography.trackingWide,
                          color: AppColors.onImage,
                        ),
                      ),
                      if (isRecording) ...[
                        const SizedBox(width: AppSpacing.s),
                        const RecIndicator(),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),

          // ── Listener count ───────────────────────────────────────
          GlassContainer(
            spec: hudGlassSpec(context),
            borderRadius: BorderRadius.circular(AppRadius.circle),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sPlus,
              vertical: AppSpacing.xxsPlus,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.headphones_rounded,
                  size: 12,
                  color: AppColors.onImageSecondary,
                ),
                const SizedBox(width: AppSpacing.xs),
                Text(
                  '$listeners',
                  style: const TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.caption,
                    fontWeight: FontWeight.w700,
                    color: AppColors.onImage,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.s),

          // ── Power: end the live session (confirmed) ──────────────
          Semantics(
            button: true,
            label: 'End live',
            child: GestureDetector(
              onTap: onEndLive,
              behavior: HitTestBehavior.opaque,
              child: Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.red.withValues(alpha: 0.18),
                  border: Border.all(
                    color: AppColors.red.withValues(alpha: 0.5),
                  ),
                ),
                child: const Icon(
                  Icons.power_settings_new_rounded,
                  size: 20,
                  color: AppColors.coral,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Real audio/recording state for the creator — connection, microphone
/// publication and recording. Never reports "live" when the mic is not
/// actually publishing.
class _CreatorAudioStatusStrip extends StatelessWidget {
  const _CreatorAudioStatusStrip({
    required this.voice,
    required this.isRecording,
  });

  final LiveVoiceState voice;
  final bool isRecording;

  @override
  Widget build(BuildContext context) {
    final (String label, IconData icon, Color color) = switch (voice.status) {
      LiveVoiceStatus.connected when voice.micEnabled => (
        'Microphone live',
        Icons.mic_rounded,
        AppColors.ecoLight,
      ),
      LiveVoiceStatus.connected => (
        'Microphone muted',
        Icons.mic_off_rounded,
        AppColors.onImageSecondary,
      ),
      LiveVoiceStatus.connecting => (
        'Connecting to live audio…',
        Icons.sync_rounded,
        AppColors.amber,
      ),
      LiveVoiceStatus.error => (
        'Unable to connect to the live audio service',
        Icons.error_outline_rounded,
        AppColors.coral,
      ),
      _ => (
        'Live audio not connected',
        Icons.power_off_rounded,
        AppColors.onImageTertiary,
      ),
    };

    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.s),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: AppSpacing.xs),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.caption,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ),
          if (isRecording) ...[
            const SizedBox(width: AppSpacing.s),
            const Text(
              '· recording',
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.caption,
                fontWeight: FontWeight.w700,
                color: AppColors.coral,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Session-level creator controls that sit under the status strip: the
/// call-in gate and the pre-flight sound check.
class _CreatorSessionRow extends ConsumerWidget {
  const _CreatorSessionRow({
    required this.onOpenControls,
    required this.onEditGreeting,
    required this.onSoundCheck,
  });

  final VoidCallback onOpenControls;
  final VoidCallback onEditGreeting;
  final VoidCallback onSoundCheck;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled =
        ref.watch(liveHostProvider).host?.stageRequestsEnabled ?? true;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _SessionChip(
          icon: enabled
              ? Icons.pan_tool_alt_rounded
              : Icons.pan_tool_alt_outlined,
          label: enabled ? 'Call-ins on' : 'Call-ins off',
          active: enabled,
          onTap: () async {
            await ref
                .read(liveHostProvider.notifier)
                .setStageRequestsEnabled(!enabled);
            if (!context.mounted) return;
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(
                SnackBar(
                  content: Text(
                    enabled
                        ? 'Call-ins disabled — listeners can no longer request '
                              'the stage.'
                        : 'Call-ins enabled — listeners can request the stage.',
                  ),
                  behavior: SnackBarBehavior.floating,
                ),
              );
          },
        ),
        const SizedBox(width: AppSpacing.s),
        _SessionChip(
          icon: Icons.graphic_eq_rounded,
          label: 'Sound check',
          active: false,
          onTap: onSoundCheck,
        ),
        const SizedBox(width: AppSpacing.s),
        _SessionChip(
          icon: Icons.waving_hand_rounded,
          label: 'Greeting',
          active: false,
          onTap: onEditGreeting,
        ),
        const SizedBox(width: AppSpacing.s),
        _SessionChip(
          icon: Icons.tune_rounded,
          label: 'Guests & call-ins',
          active: false,
          onTap: onOpenControls,
        ),
      ],
    );
  }
}

class _SessionChip extends StatelessWidget {
  const _SessionChip({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = active ? AppColors.ecoLight : AppColors.onImageSecondary;
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: GlassContainer(
          spec: GlassSpec(
            background: active
                ? AppColors.eco.withValues(alpha: 0.16)
                : Colors.white.withValues(alpha: 0.07),
            blurSigma: 18,
            saturation: 1.4,
            borderColor: active
                ? AppColors.eco.withValues(alpha: 0.4)
                : Colors.white.withValues(alpha: 0.12),
          ),
          borderRadius: BorderRadius.circular(AppRadius.circle),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sPlus,
            vertical: AppSpacing.xxsPlus,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 13, color: color),
              const SizedBox(width: AppSpacing.xs),
              Text(
                label,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.caption,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Row entry inside the creator's per-speaker moderation sheet.
class _ModerationAction extends StatelessWidget {
  const _ModerationAction({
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
    final color = destructive ? AppColors.coral : AppColors.onImage;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.l,
          vertical: AppSpacing.m,
        ),
        child: Row(
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(width: AppSpacing.m),
            Text(
              label,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.body,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Small pulsing dot used for the live timer (red, like the reference).
class _PulsingDot extends StatefulWidget {
  const _PulsingDot({required this.color});

  final Color color;

  @override
  State<_PulsingDot> createState() => _PulsingDotState();
}

class _PulsingDotState extends State<_PulsingDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => Container(
        width: 7,
        height: 7,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: widget.color.withValues(alpha: 0.4 + 0.6 * _controller.value),
        ),
      ),
    );
  }
}
