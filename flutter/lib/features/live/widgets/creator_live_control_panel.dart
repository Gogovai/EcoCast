import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/animations/app_animations.dart' show AppAnimations;
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_gradients.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_shadows.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/avatar.dart';
import 'solid_panel.dart';
import '../../../core/widgets/sheet_chrome.dart';
import '../bible/bible_control_sheet.dart';
import 'background_music_sheet.dart';
import '../comments/comments.dart';
import '../live_data.dart';
import '../live_host_data.dart';
import '../live_host_provider.dart';
import '../live_recorder.dart';
import '../live_room_telemetry_provider.dart';
import '../live_voice_service.dart';
import 'live_hud_widgets.dart';
import 'mic_device_sheet.dart';

// ═══════════════════════════════════════════════════════════════════
// Creator live control panel — visible only to hosts / co-hosts.
//
// A premium glass sheet over the live room. Every control talks to the
// repository interfaces through the `liveHostProvider` / `liveCommentProvider`
// notifiers — no backend yet.
// ═══════════════════════════════════════════════════════════════════

Future<void> showCreatorLiveControlPanel(
  BuildContext context, {
  required LiveRoom room,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.55),
    builder: (context) => CreatorLiveControlPanel(room: room),
  );
}

class CreatorLiveControlPanel extends ConsumerWidget {
  const CreatorLiveControlPanel({super.key, required this.room});

  final LiveRoom room;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hostState = ref.watch(liveHostProvider);
    final telemetry = ref.watch(liveRoomTelemetryProvider);
    final comment = ref.watch(liveCommentProvider);
    final host = hostState.host;
    if (host == null) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2));
    }
    final isLive = host.isLive;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(
        top: Radius.circular(AppRadius.xxl),
      ),
      // No blur: flat opaque sheet (Podbean reference style).
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          border: Border(top: BorderSide(color: AppColors.hairline)),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: MediaQuery.sizeOf(context).height * 0.88,
            child: Column(
              children: [
                  // ── Handle ─────────────────────────────────────
                  Container(
                    width: 36,
                    height: 4,
                    margin: const EdgeInsets.only(top: AppSpacing.s),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(AppRadius.micro),
                    ),
                  ),
                  // ── Header ─────────────────────────────────────
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.xl,
                      AppSpacing.m,
                      AppSpacing.xl,
                      AppSpacing.m,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Live Controls',
                                style: const TextStyle(
                                  fontFamily: AppTypography.fontFamily,
                                  fontSize: AppTypography.section,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.4,
                                  color: AppColors.onImage,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${host.title ?? room.title} · '
                                '${host.category ?? room.category}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontFamily: AppTypography.fontFamily,
                                  fontSize: AppTypography.meta,
                                  color: AppColors.onImageSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: AppSpacing.s),
                        _LiveStatusChip(isLive: isLive),
                        const SizedBox(width: AppSpacing.s),
                        GestureDetector(
                          onTap: () => Navigator.of(context).pop(),
                          behavior: HitTestBehavior.opaque,
                          child: Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(
                                AppRadius.circle,
                              ),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.14),
                              ),
                            ),
                            child: const Icon(
                              Icons.close_rounded,
                              size: 16,
                              color: AppColors.onImageSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  // ── Scrollable control cards ───────────────────
                  Expanded(
                    child: ListView(
                      padding: EdgeInsets.fromLTRB(
                        AppSpacing.xl,
                        0,
                        AppSpacing.xl,
                        AppSpacing.l +
                            MediaQuery.paddingOf(context).bottom,
                      ),
                      children: [
                        _StatusCard(
                          host: host,
                          isLive: isLive,
                          network: telemetry.stats?.network ??
                              NetworkQuality.excellent,
                          room: room,
                        ),
                        const SizedBox(height: AppSpacing.m),
                        _SpeakersCard(
                          host: host,
                          requests: hostState.requests,
                          audience: hostState.audience,
                        ),
                        const SizedBox(height: AppSpacing.m),
                        _ChatCard(
                          mode: comment.chatMode,
                          locked: host.locked ?? false,
                        ),
                        const SizedBox(height: AppSpacing.m),
                        _RoomCard(host: host),
                        const SizedBox(height: AppSpacing.m),
                        _AudienceCard(
                          audience: hostState.audience,
                          busy: hostState.busy,
                        ),
                        const SizedBox(height: AppSpacing.m),
                        _AnalyticsCard(
                          analytics: hostState.analytics,
                          liveListeners: telemetry.stats?.listeners,
                          livePeak: telemetry.stats?.peakListeners,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
    );
  }


}

// ═══════════════════════════════════════════════════════════════════
// Status card — live toggle, mic, recording, connection
// ═══════════════════════════════════════════════════════════════════

class _StatusCard extends ConsumerWidget {
  const _StatusCard({
    required this.host,
    required this.isLive,
    required this.network,
    required this.room,
  });

  final LiveHostState host;
  final bool isLive;
  final NetworkQuality network;
  final LiveRoom room;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(liveHostProvider.notifier);
    return _GlassCard(
      title: 'Status',
      icon: Icons.power_settings_new_rounded,
      iconColor: AppColors.ecoLight,
      children: [
        // ── Start / End Live ────────────────────────────────────
        _LiveToggle(
          isLive: isLive,
          onTap: () {
            if (isLive) {
              notifier.endLive();
              _toast(context, 'Live session ended');
            } else {
              notifier.startLive();
              _toast(context, 'You are now live');
            }
          },
        ),
        const SizedBox(height: AppSpacing.m),
        _SwitchRow(
          icon: host.micMuted
              ? Icons.mic_off_rounded
              : Icons.mic_rounded,
          iconColor: host.micMuted ? AppColors.coral : AppColors.ecoLight,
          title: host.micMuted ? 'Unmute microphone' : 'Mute microphone',
          value: host.micMuted,
          onChanged: (v) {
            // Mirror the DB mute flag on the LiveKit mic so the audience
            // actually hears the change.
            notifier.setMicMuted(v);
            ref.read(liveVoiceProvider.notifier).setMicrophoneEnabled(!v);
          },
          trailingLeading: GestureDetector(
            onTap: () => showMicDeviceSheet(context),
            behavior: HitTestBehavior.opaque,
            child: const Padding(
              padding: EdgeInsets.all(AppSpacing.xs),
              child: Icon(
                Icons.settings_rounded,
                size: 18,
                color: AppColors.sky,
              ),
            ),
          ),
        ),
        _SwitchRow(
          icon: Icons.fiber_manual_record_rounded,
          iconColor: AppColors.coral,
          title: 'Recording',
          trailingLeading: const RecIndicator(),
          value: host.isRecording,
          onChanged: (v) async {
            final recorder = LiveRecorder.instance;
            if (v) {
              final liveKitRoom = ref.read(liveVoiceProvider.notifier).room;
              if (liveKitRoom != null) {
                await recorder.start(liveKitRoom);
              }
            } else {
              await recorder.stop();
            }
            await notifier.setRecording(v);
          },
        ),
        _ActionRow(
          icon: Icons.menu_book_rounded,
          iconColor: AppColors.amber,
          title: 'Bible Control',
          subtitle: 'Display scriptures on-screen',
          onTap: () {
            Navigator.pop(context);
            showBibleControlSheet(context, roomId: room.id);
          },
        ),
        _ActionRow(
          icon: Icons.music_note_rounded,
          iconColor: AppColors.violet,
          title: 'Background Music',
          subtitle: 'Add ambient music to your live room',
          onTap: () {
            Navigator.pop(context);
            showBackgroundMusicSheet(context);
          },
        ),
        _InfoRow(
          icon: Icons.signal_cellular_alt_rounded,
          iconColor: NetworkQualityIndicator.colorFor(network),
          title: 'Connection quality',
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              NetworkQualityIndicator(quality: network, size: 12),
              const SizedBox(width: AppSpacing.s),
              Text(
                NetworkQualityChip.labelOf(network),
                style: const TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.meta,
                  fontWeight: FontWeight.w700,
                  color: AppColors.onImageSecondary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _LiveToggle extends StatelessWidget {
  const _LiveToggle({required this.isLive, required this.onTap});

  final bool isLive;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: AppAnimations.toggle,
        curve: AppAnimations.springOut,
        height: 52,
        decoration: BoxDecoration(
          gradient: isLive ? AppGradients.liveButton : AppGradients.primary,
          borderRadius: BorderRadius.circular(AppRadius.button),
          boxShadow: AppShadows.buttonMedium(AppColors.eco),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              isLive
                  ? Icons.stop_rounded
                  : Icons.radio_button_checked_rounded,
              color: Colors.white,
              size: 18,
            ),
            const SizedBox(width: AppSpacing.s),
            Text(
              isLive ? 'End Live' : 'Start Live',
              style: const TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.button,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Speakers card — stage, invites, pending requests
// ═══════════════════════════════════════════════════════════════════

class _SpeakersCard extends ConsumerStatefulWidget {
  const _SpeakersCard({
    required this.host,
    required this.requests,
    required this.audience,
  });

  final LiveHostState host;
  final List<SpeakerRequest> requests;
  final List<AudienceMember> audience;

  @override
  ConsumerState<_SpeakersCard> createState() => _SpeakersCardState();
}

class _SpeakersCardState extends ConsumerState<_SpeakersCard> {
  final Map<String, double> _volumes = {};

  double _getVolume(String id) => _volumes[id] ?? 1.0;

  @override
  Widget build(BuildContext context) {
    final notifier = ref.read(liveHostProvider.notifier);
    final voiceNotifier = ref.read(liveVoiceProvider.notifier);
    final stage = widget.host.stage;
    final audienceById = {for (final m in widget.audience) m.id: m};

    return _GlassCard(
      title: 'Speakers',
      icon: Icons.mic_rounded,
      iconColor: AppColors.eco,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _StageCapPill(current: stage.length, max: widget.host.maxSpeakers),
          if (widget.requests.isNotEmpty) ...[
            const SizedBox(width: AppSpacing.s),
            _QueueCountPill(count: widget.requests.length),
          ],
        ],
      ),
      children: [
        if (!kIsWeb)
          const Padding(
            padding: EdgeInsets.only(bottom: AppSpacing.s),
            child: Text(
              'Per-speaker volume control is available on web only.',
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.meta,
                color: AppColors.onImageSecondary,
              ),
            ),
          ),
        for (final speaker in stage) ...[
          _SpeakerRow(
            speaker: speaker,
            muted: audienceById[speaker.id]?.muted ?? false,
            forceMuted: audienceById[speaker.id]?.forceMuted ?? false,
            volume: _getVolume(speaker.id),
            onMute: speaker.isHost
                ? null
                : () {
                    final muted = audienceById[speaker.id]?.muted ?? false;
                    if (muted) {
                      notifier.unmuteAudienceMember(speaker.id);
                      _toast(context, '${speaker.name} unmuted');
                    } else {
                      notifier.muteAudienceMember(speaker.id);
                      _toast(context, '${speaker.name} muted');
                    }
                  },
            // LiveKit's current native audio path has no per-track gain
            // implementation. Hide this slider on native instead of showing
            // a value that does not affect playback.
            onVolumeChanged: speaker.isHost || !kIsWeb
                ? null
                : (v) {
                    setState(() => _volumes[speaker.id] = v);
                    voiceNotifier.setSpeakerVolume(speaker.id, v);
                  },
            onForceMute: speaker.isHost
                ? null
                : () {
                    notifier.forceMuteAudienceMember(speaker.id);
                    _toast(context, '${speaker.name} force muted');
                  },
            onRemove: speaker.isHost
                ? null
                : () {
                    notifier.removeSpeaker(speaker.id);
                    _toast(context, '${speaker.name} removed from stage');
                  },
          ),
          const SizedBox(height: AppSpacing.s),
        ],
        _ActionRow(
          icon: Icons.person_add_alt_1_rounded,
          title: stage.length >= widget.host.maxSpeakers
              ? 'Speaker limit reached'
              : 'Invite speaker',
          onTap: stage.length >= widget.host.maxSpeakers
              ? () => _toast(
                  context,
                  'Speaker limit reached (${widget.host.maxSpeakers})',
                )
              : () => _showMemberPicker(context, ref, widget.audience, stage),
        ),
        const SizedBox(height: AppSpacing.m),
        const _SectionLabel('SPEAKER QUEUE'),
        const SizedBox(height: AppSpacing.xs),
        _SpeakerQueue(
          requests: widget.requests,
          onApprove: (request) async {
            try {
              await notifier.approveSpeakerRequest(request.id);
              if (context.mounted) _toast(context, '${request.name} joined the stage');
            } catch (e) {
              if (context.mounted) _toast(context, e.toString().replaceFirst('Bad state: ', ''));
            }
          },
          onReject: (request) async {
            try {
              await notifier.rejectSpeakerRequest(request.id);
              if (context.mounted) _toast(context, 'Request declined');
            } catch (e) {
              if (context.mounted) _toast(context, e.toString().replaceFirst('Bad state: ', ''));
            }
          },
        ),
      ],
    );
  }
}

class _SpeakerRow extends StatelessWidget {
  const _SpeakerRow({
    required this.speaker,
    required this.muted,
    this.forceMuted = false,
    this.volume = 1.0,
    this.onMute,
    this.onVolumeChanged,
    this.onForceMute,
    this.onRemove,
  });

  final LiveSpeaker speaker;
  final bool muted;
  final bool forceMuted;
  final double volume;
  final VoidCallback? onMute;
  final ValueChanged<double>? onVolumeChanged;
  final VoidCallback? onForceMute;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final speaking = speaker.speaking;
    final String status;
    final Color statusColor;
    if (speaker.isHost) {
      status = 'Host';
      statusColor = AppColors.onImageTertiary;
    } else if (forceMuted) {
      status = 'Force Muted';
      statusColor = AppColors.coral;
    } else if (muted) {
      status = 'Muted';
      statusColor = AppColors.amber;
    } else if (speaking) {
      status = 'Speaking';
      statusColor = AppColors.ecoLight;
    } else {
      status = 'On stage';
      statusColor = AppColors.onImageTertiary;
    }

    final ringColor = forceMuted
        ? AppColors.coral
        : (muted
            ? AppColors.amber
            : (speaking ? AppColors.eco : Colors.white24));
    return GestureDetector(
      onLongPress: (onForceMute != null && !speaker.isHost)
          ? () => _showSpeakerContextMenu(context, onMute, onForceMute, onRemove)
          : null,
      behavior: HitTestBehavior.opaque,
      child: Row(
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              width: 34,
              height: 34,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: ringColor, width: 2),
              ),
              child: Avatar(photoId: speaker.avatar, size: 34),
            ),
            if (muted)
              Positioned(
                right: -1,
                bottom: -1,
                child: Container(
                  width: 12,
                  height: 12,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.amber,
                  ),
                  child: const Icon(
                    Icons.mic_off_rounded,
                    size: 8,
                    color: Colors.white,
                  ),
                ),
              )
            else if (speaking)
              Positioned(
                right: -1,
                bottom: -1,
                child: Container(
                  width: 12,
                  height: 12,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.eco,
                  ),
                  child: const Icon(
                    Icons.mic_rounded,
                    size: 8,
                    color: Colors.white,
                  ),
                ),
              ),
          ],
        ),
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
                status,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.micro,
                  fontWeight: FontWeight.w600,
                  color: statusColor,
                ),
              ),
            ],
          ),
        ),
        if (onMute != null) ...[
          _SmallIconButton(
            icon: muted ? Icons.mic_rounded : Icons.mic_off_rounded,
            color: muted ? AppColors.eco : AppColors.amber,
            tooltip: muted ? 'Unmute speaker' : 'Mute speaker',
            onTap: onMute!,
          ),
          const SizedBox(width: AppSpacing.xs),
        ],
        if (onVolumeChanged != null) ...[
          SizedBox(
            width: 80,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Expanded(
                  child: SliderTheme(
                    data: SliderThemeData(
                      trackHeight: 4,
                      activeTrackColor: AppColors.accent,
                      inactiveTrackColor: AppColors.surfaceSubtle,
                      thumbColor: AppColors.accent,
                      thumbShape: const RoundSliderThumbShape(
                        enabledThumbRadius: 5,
                      ),
                      overlayShape: const RoundSliderOverlayShape(
                        overlayRadius: 12,
                      ),
                      overlayColor: AppColors.accent.withValues(alpha: 0.16),
                    ),
                    child: Slider(
                      value: volume,
                      min: 0.0,
                      max: 1.0,
                      onChanged: onVolumeChanged,
                    ),
                  ),
                ),
                Text(
                  '${(volume * 100).round()}%',
                  style: const TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.micro,
                    fontWeight: FontWeight.w700,
                    color: AppColors.onImageSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
        ],
        if (onRemove != null)
          _SmallIconButton(
            icon: Icons.person_remove_alt_1_rounded,
            color: AppColors.coral,
            tooltip: 'Remove speaker',
            onTap: onRemove!,
          ),
      ],
    ),
    );
  }

  static void _showSpeakerContextMenu(
    BuildContext context,
    VoidCallback? onMute,
    VoidCallback? onForceMute,
    VoidCallback? onRemove,
  ) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => _DarkSheet(
        children: [
          const _SectionLabel('SPEAKER OPTIONS'),
          const SizedBox(height: AppSpacing.s),
          if (onMute != null)
            _ActionRow(
              icon: Icons.mic_off_rounded,
              iconColor: AppColors.amber,
              title: 'Mute',
              onTap: () {
                Navigator.pop(sheetContext);
                onMute();
              },
            ),
          if (onForceMute != null)
            _ActionRow(
              icon: Icons.volume_off_rounded,
              iconColor: AppColors.coral,
              title: 'Force Mute',
              onTap: () {
                Navigator.pop(sheetContext);
                onForceMute();
              },
            ),
          if (onRemove != null)
            _ActionRow(
              icon: Icons.person_remove_alt_1_rounded,
              iconColor: AppColors.coral,
              title: 'Remove from stage',
              onTap: () {
                Navigator.pop(sheetContext);
                onRemove();
              },
            ),
        ],
      ),
    );
  }
}

/// Animated speaker queue: pending requests (oldest first) with smooth
/// insert / remove transitions. Follows the same reconciliation pattern as
/// the live comment overlay — diff the incoming list against the displayed
/// one and drive [AnimatedList] insertions / removals.
class _SpeakerQueue extends StatefulWidget {
  const _SpeakerQueue({
    required this.requests,
    required this.onApprove,
    required this.onReject,
  });

  /// Pending requests in queue order (oldest first).
  final List<SpeakerRequest> requests;

  final Future<void> Function(SpeakerRequest) onApprove;
  final Future<void> Function(SpeakerRequest) onReject;

  @override
  State<_SpeakerQueue> createState() => _SpeakerQueueState();
}

class _SpeakerQueueState extends State<_SpeakerQueue> {
  final GlobalKey<AnimatedListState> _listKey = GlobalKey<AnimatedListState>();
  final List<SpeakerRequest> _items = [];
  bool _synced = false;

  @override
  Widget build(BuildContext context) {
    _reconcile(widget.requests);
    // Keep the AnimatedList mounted even when empty so insertions and the
    // final removal always animate; the hint is a sibling overlay.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_items.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.s),
            child: Row(
              children: [
                Icon(
                  Icons.hourglass_top_rounded,
                  size: 13,
                  color: AppColors.onImageTertiary,
                ),
                SizedBox(width: AppSpacing.s),
                Expanded(
                  child: Text(
                    'No one is waiting to speak',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.meta,
                      color: AppColors.onImageTertiary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        AnimatedList(
          key: _listKey,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          initialItemCount: _items.length,
          itemBuilder: (context, index, animation) {
            if (index >= _items.length) return const SizedBox.shrink();
            final request = _items[index];
            return _QueueEntryTransition(
              key: ValueKey<String>(request.id),
              animation: animation,
              request: request,
              onApprove: () => widget.onApprove(request),
              onReject: () => widget.onReject(request),
            );
          },
        ),
      ],
    );
  }

  /// Syncs [_items] with the incoming [next] list, animating the diff.
  void _reconcile(List<SpeakerRequest> next) {
    final animating = _synced;
    _synced = true;
    if (_items.isEmpty && next.isEmpty) return;

    // Removals first (reverse index order keeps indices valid).
    final nextIds = {for (final r in next) r.id};
    for (var i = _items.length - 1; i >= 0; i--) {
      if (!nextIds.contains(_items[i].id)) {
        final removed = _items.removeAt(i);
        if (animating) {
          _listKey.currentState?.removeItem(
            i,
            (context, animation) => _QueueEntryTransition(
              key: ValueKey<String>(removed.id),
              animation: animation,
              request: removed,
              onApprove: () => widget.onApprove(removed),
              onReject: () => widget.onReject(removed),
            ),
            duration: AppAnimations.fadeIn,
          );
        }
      }
    }

    // Insertions in queue order (requests always append at the tail, so
    // any new id slots in at the current local cursor).
    var localIdx = 0;
    for (final request in next) {
      final found = _items.indexWhere((r) => r.id == request.id, localIdx);
      if (found < 0) {
        _items.insert(localIdx, request);
        if (animating) {
          _listKey.currentState?.insertItem(
            localIdx,
            duration: AppAnimations.fadeIn,
          );
        }
        localIdx++;
      } else {
        localIdx = found + 1;
      }
    }
  }
}

class _QueueEntryTransition extends StatelessWidget {
  const _QueueEntryTransition({
    super.key,
    required this.animation,
    required this.request,
    required this.onApprove,
    required this.onReject,
  });

  final Animation<double> animation;
  final SpeakerRequest request;
  final VoidCallback onApprove;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    return SizeTransition(
      sizeFactor: animation,
      child: FadeTransition(
        opacity: animation,
        child: _QueueRequestRow(
          request: request,
          onApprove: onApprove,
          onReject: onReject,
        ),
      ),
    );
  }
}

/// One queue entry: avatar, name + verified / creator badges, a live
/// waiting clock, and approve / reject actions.
class _QueueRequestRow extends StatelessWidget {
  const _QueueRequestRow({
    required this.request,
    required this.onApprove,
    required this.onReject,
  });

  final SpeakerRequest request;
  final VoidCallback onApprove;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.18),
              ),
            ),
            child: Avatar(photoId: request.avatar, size: 36),
          ),
          const SizedBox(width: AppSpacing.m),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        request.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: AppTypography.body,
                          fontWeight: FontWeight.w700,
                          color: AppColors.onImage,
                        ),
                      ),
                    ),
                    if (request.isVerified) ...[
                      const SizedBox(width: 4),
                      const Icon(
                        Icons.verified_rounded,
                        size: 12,
                        color: AppColors.ecoLight,
                      ),
                    ],
                    if (request.isCreator) ...[
                      const SizedBox(width: 4),
                      const _CreatorBadge(),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                _WaitingTime(timestamp: request.timestamp),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.s),
          _PillButton(
            label: 'Approve',
            color: AppColors.eco,
            onTap: onApprove,
          ),
          const SizedBox(width: AppSpacing.xs),
          _PillButton(
            label: 'Reject',
            color: AppColors.coral,
            onTap: onReject,
          ),
        ],
      ),
    );
  }
}

/// Tiny gold "CREATOR" chip shown next to creator-program members.
class _CreatorBadge extends StatelessWidget {
  const _CreatorBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      decoration: BoxDecoration(
        color: AppColors.gold.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(AppRadius.xs),
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.45)),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.workspace_premium_rounded,
            size: 8,
            color: AppColors.gold,
          ),
          SizedBox(width: 2),
          Text(
            'CREATOR',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: 8,
              fontWeight: FontWeight.w800,
              letterSpacing: AppTypography.trackingWide,
              color: AppColors.gold,
            ),
          ),
        ],
      ),
    );
  }
}

/// Live "waiting 0:42" clock that ticks every second (pauses under the
/// system "Reduce motion" setting, matching `LiveDurationTimer`).
class _WaitingTime extends StatefulWidget {
  const _WaitingTime({required this.timestamp});

  final DateTime timestamp;

  @override
  State<_WaitingTime> createState() => _WaitingTimeState();
}

class _WaitingTimeState extends State<_WaitingTime> {
  Timer? _timer;
  Duration _elapsed = Duration.zero;

  Duration get _elapsedSafe {
    final d = DateTime.now().difference(widget.timestamp);
    return d.isNegative ? Duration.zero : d;
  }

  @override
  void initState() {
    super.initState();
    _elapsed = _elapsedSafe;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.of(context).disableAnimations) {
      _timer?.cancel();
      _timer = null;
      if (_elapsed != _elapsedSafe) setState(() => _elapsed = _elapsedSafe);
    } else {
      _timer ??= Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() => _elapsed = _elapsedSafe);
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(
          Icons.schedule_rounded,
          size: 10,
          color: AppColors.onImageTertiary,
        ),
        const SizedBox(width: 4),
        Text(
          'waiting ${_format(_elapsed)}',
          style: const TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.micro,
            fontWeight: FontWeight.w600,
            color: AppColors.onImageTertiary,
          ),
        ),
      ],
    );
  }

  static String _format(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes % 60;
    final s = d.inSeconds % 60;
    if (h > 0) return '${h}h ${m}m';
    return '$m:${s.toString().padLeft(2, '0')}';
  }
}

/// "n / max" stage-capacity pill shown on the Speakers card header.
class _StageCapPill extends StatelessWidget {
  const _StageCapPill({required this.current, required this.max});

  final int current;
  final int max;

  @override
  Widget build(BuildContext context) {
    final full = current >= max;
    final color = full ? AppColors.coral : AppColors.ecoLight;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s,
        vertical: 2,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(AppRadius.circle),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.mic_rounded,
            size: 10,
            color: color,
          ),
          const SizedBox(width: 4),
          Text(
            '$current / $max on stage',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.micro,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

/// Animated "n waiting" pill shown on the Speakers card header.
class _QueueCountPill extends StatelessWidget {
  const _QueueCountPill({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: AppAnimations.toggle,
      transitionBuilder: (child, animation) => ScaleTransition(
        scale: animation,
        child: FadeTransition(opacity: animation, child: child),
      ),
      child: Container(
        key: ValueKey<int>(count),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.s,
          vertical: 2,
        ),
        decoration: BoxDecoration(
          color: AppColors.amber.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(AppRadius.circle),
          border: Border.all(color: AppColors.amber.withValues(alpha: 0.4)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.hourglass_top_rounded,
              size: 10,
              color: AppColors.amber,
            ),
            const SizedBox(width: 4),
            Text(
              '$count waiting',
              style: const TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.micro,
                fontWeight: FontWeight.w700,
                color: AppColors.amber,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Chat moderation card — pin, slow, followers, fan club members
// ═══════════════════════════════════════════════════════════════════

class _ChatCard extends ConsumerWidget {
  const _ChatCard({required this.mode, required this.locked});

  final ChatMode mode;
  final bool locked;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(liveCommentProvider.notifier);
    return _GlassCard(
      title: 'Chat moderation',
      icon: Icons.forum_rounded,
      iconColor: AppColors.sky,
      children: [
        _ActionRow(
          icon: Icons.push_pin_rounded,
          title: 'Pin comment',
          onTap: () => _showCommentPicker(context, ref),
        ),
        _SwitchRow(
          icon: Icons.speed_rounded,
          iconColor: AppColors.amber,
          title: 'Slow mode',
          subtitle: 'Limit chat to one message per 10s',
          value: mode == ChatMode.slow,
          onChanged: (v) =>
              notifier.setChatMode(v ? ChatMode.slow : ChatMode.normal),
        ),
        _SwitchRow(
          icon: Icons.people_alt_rounded,
          iconColor: AppColors.violet,
          title: 'Followers-only chat',
          subtitle: 'Only followers can send messages',
          value: mode == ChatMode.followersOnly,
          onChanged: (v) => notifier.setChatMode(
            v ? ChatMode.followersOnly : ChatMode.normal,
          ),
        ),
        _SwitchRow(
          icon: Icons.workspace_premium_rounded,
          iconColor: AppColors.gold,
          title: 'Fan Club members-only chat',
          subtitle: 'Only fan club members can send messages',
          value: mode == ChatMode.subscribersOnly,
          onChanged: (v) => notifier.setChatMode(
            v ? ChatMode.subscribersOnly : ChatMode.normal,
          ),
        ),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Room card — title editor, category selector, room lock
// ═══════════════════════════════════════════════════════════════════

class _RoomCard extends ConsumerWidget {
  const _RoomCard({required this.host});

  final LiveHostState host;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(liveHostProvider.notifier);
    return _GlassCard(
      title: 'Room',
      icon: Icons.campaign_rounded,
      iconColor: AppColors.indigo,
      children: [
        _ActionRow(
          icon: Icons.edit_rounded,
          title: 'Room title',
          subtitle: host.title,
          onTap: () => _showTitleEditor(context, ref, host.title),
        ),
        _ActionRow(
          icon: Icons.category_rounded,
          title: 'Category',
          subtitle: host.category,
          onTap: () => _showCategoryPicker(context, ref, host.category),
        ),
        _SwitchRow(
          icon: Icons.lock_rounded,
          iconColor: AppColors.amber,
          title: 'Room lock',
          subtitle: 'New listeners must be approved',
          value: host.locked,
          onChanged: (v) => notifier.setRoomLocked(v),
        ),
        _SwitchRow(
          icon: Icons.card_giftcard_rounded,
          iconColor: AppColors.gold,
          title: 'Allow gifts',
          subtitle: 'Viewers can send gifts in this room',
          value: host.giftsEnabled,
          onChanged: (v) => notifier.setGiftsEnabled(v),
        ),
        _SwitchRow(
          icon: Icons.back_hand_rounded,
          iconColor: AppColors.violet,
          title: 'Allow stage requests',
          subtitle: 'Listeners can raise their hand to speak',
          value: host.stageRequestsEnabled,
          onChanged: (v) => notifier.setStageRequestsEnabled(v),
        ),
        const SizedBox(height: AppSpacing.s),
        _GreetingRow(
          greeting: host.greetingMessage,
          onSet: (msg) => notifier.setGreetingMessage(msg),
        ),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Audience card — mute, remove, block
// ═══════════════════════════════════════════════════════════════════

class _AudienceCard extends ConsumerWidget {
  const _AudienceCard({required this.audience, required this.busy});

  final List<AudienceMember> audience;
  final bool busy;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(liveHostProvider.notifier);
    // Real roster only — never fake placeholder members.
    final members = audience;

    return _GlassCard(
      title: 'Audience',
      icon: Icons.groups_rounded,
      iconColor: AppColors.ecoLight,
      trailing: busy
          ? const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : null,
      children: [
        if (members.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.s),
            child: Text(
              'No audience connected yet',
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.meta,
                color: AppColors.onImageTertiary,
              ),
            ),
          ),
        for (final member in members) ...[
          _AudienceRow(
            member: member,
            onMute: () {
              if (member.muted) {
                notifier.unmuteAudienceMember(member.id);
                _toast(context, '${member.name} unmuted');
              } else {
                notifier.muteAudienceMember(member.id);
                _toast(context, '${member.name} muted');
              }
            },
            onRemove: () {
              notifier.removeAudienceMember(member.id);
              _toast(context, '${member.name} removed from room');
            },
            onBlock: () {
              notifier.blockUser(member.id);
              _toast(context, '${member.name} blocked');
            },
            onToggleCoHost: member.role == 'host'
                ? null
                : () {
                    if (member.role == 'co_host') {
                      notifier.setMemberRole(member.id, 'listener');
                      _toast(context, '${member.name} is no longer a co-host');
                    } else {
                      notifier.setMemberRole(member.id, 'co_host');
                      _toast(context, '${member.name} is now a co-host');
                    }
                  },
            onToggleModerator: member.role == 'host'
                ? null
                : () {
                    if (member.role == 'moderator') {
                      notifier.setMemberRole(member.id, 'listener');
                      _toast(context, '${member.name} is no longer a moderator');
                    } else {
                      notifier.setMemberRole(member.id, 'moderator');
                      _toast(context, '${member.name} is now a moderator');
                    }
                  },
          ),
          const SizedBox(height: AppSpacing.s),
        ],
      ],
    );
  }
}

class _AudienceRow extends StatelessWidget {
  const _AudienceRow({
    required this.member,
    required this.onMute,
    required this.onRemove,
    required this.onBlock,
    this.onToggleCoHost,
    this.onToggleModerator,
  });

  final AudienceMember member;
  final VoidCallback onMute;
  final VoidCallback onRemove;
  final VoidCallback onBlock;

  /// Promotes / demotes this member between co-host and listener.
  final VoidCallback? onToggleCoHost;

  /// Assigns / revokes the moderator role.
  final VoidCallback? onToggleModerator;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 32,
          height: 32,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: member.muted
                  ? AppColors.coral.withValues(alpha: 0.5)
                  : Colors.white.withValues(alpha: 0.16),
            ),
          ),
          child: Avatar(photoId: member.avatar, size: 32),
        ),
        const SizedBox(width: AppSpacing.m),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                member.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.body,
                  fontWeight: FontWeight.w600,
                  color: AppColors.onImage,
                ),
              ),
              Text(
                [
                  if (member.role == 'co_host') 'Co-host',
                  if (member.role == 'moderator') 'Moderator',
                  if (member.onStage && member.role != 'host') 'On stage',
                  if (member.muted) 'Muted',
                  if (member.following) 'Following',
                  if (member.joinedAt != null)
                    'joined ${_joinedLabel(member.joinedAt!)}',
                ].join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.micro,
                  color: AppColors.onImageTertiary,
                ),
              ),
            ],
          ),
        ),
        if (onToggleModerator != null) ...[
          _SmallIconButton(
            icon: member.role == 'moderator'
                ? Icons.shield_rounded
                : Icons.shield_outlined,
            color: member.role == 'moderator'
                ? AppColors.ecoLight
                : AppColors.eco,
            tooltip: member.role == 'moderator'
                ? 'Remove moderator'
                : 'Make moderator',
            onTap: onToggleModerator!,
          ),
          const SizedBox(width: AppSpacing.xs),
        ],
        if (onToggleCoHost != null) ...[
          _SmallIconButton(
            icon: member.role == 'co_host'
                ? Icons.workspace_premium_rounded
                : Icons.person_add_alt_1_rounded,
            color: member.role == 'co_host'
                ? AppColors.amber
                : AppColors.violet,
            tooltip: member.role == 'co_host'
                ? 'Remove co-host'
                : 'Make co-host',
            onTap: onToggleCoHost!,
          ),
          const SizedBox(width: AppSpacing.xs),
        ],
        _SmallIconButton(
          icon: member.muted ? Icons.mic_rounded : Icons.mic_off_rounded,
          color: member.muted ? AppColors.eco : AppColors.amber,
          tooltip: member.muted ? 'Unmute' : 'Mute',
          onTap: onMute,
        ),
        const SizedBox(width: AppSpacing.xs),
        _SmallIconButton(
          icon: Icons.person_remove_rounded,
          color: AppColors.coral,
          tooltip: 'Remove',
          onTap: onRemove,
        ),
        const SizedBox(width: AppSpacing.xs),
        _SmallIconButton(
          icon: Icons.block_rounded,
          color: AppColors.coralHot,
          tooltip: 'Block',
          onTap: onBlock,
        ),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Analytics card — live + session stats
// ═══════════════════════════════════════════════════════════════════

class _AnalyticsCard extends StatelessWidget {
  const _AnalyticsCard({
    required this.analytics,
    required this.liveListeners,
    required this.livePeak,
  });

  final LiveRoomAnalytics? analytics;
  final int? liveListeners;
  final int? livePeak;

  @override
  Widget build(BuildContext context) {
    final peak = livePeak ?? analytics?.peakListeners;
    return _GlassCard(
      title: 'Audience analytics',
      icon: Icons.insights_rounded,
      iconColor: AppColors.sky,
      children: [
        Row(
          children: [
            Expanded(
              child: _StatCell(
                label: 'LISTENING NOW',
                value: liveListeners != null
                    ? formatCompact(liveListeners!)
                    : '—',
              ),
            ),
            _StatDivider(),
            Expanded(
              child: _StatCell(
                label: 'PEAK',
                value: peak != null ? formatCompact(peak) : '—',
              ),
            ),
            _StatDivider(),
            Expanded(
              child: _StatCell(
                label: 'MESSAGES',
                value: analytics != null
                    ? formatCount(analytics!.chatMessages)
                    : '—',
              ),
            ),
            _StatDivider(),
            Expanded(
              child: _StatCell(
                label: 'REACTIONS',
                value: analytics != null
                    ? formatCount(analytics!.reactions)
                    : '—',
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.s),
        Row(
          children: [
            const Icon(
              Icons.schedule_rounded,
              size: 12,
              color: AppColors.onImageTertiary,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                analytics != null
                    ? 'Avg listen · '
                          '${_minutes(analytics!.averageListenSeconds)} · '
                          '${formatCount(analytics!.totalListeners)} total listeners'
                    : 'Loading session stats…',
                style: const TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.micro,
                  color: AppColors.onImageSecondary,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  static String _minutes(int seconds) {
    final m = seconds ~/ 60;
    return m >= 60 ? '${m ~/ 60}h ${m % 60}m' : '${m}m';
  }
}

// ═══════════════════════════════════════════════════════════════════
// Shared glass building blocks
// ═══════════════════════════════════════════════════════════════════

class _GlassCard extends StatelessWidget {
  const _GlassCard({
    required this.title,
    required this.icon,
    required this.iconColor,
    required this.children,
    this.trailing,
  });

  final String title;
  final IconData icon;
  final Color iconColor;
  final List<Widget> children;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return SolidPanel(
      borderRadius: BorderRadius.circular(AppRadius.l),
      padding: const EdgeInsets.all(AppSpacing.l),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: Icon(icon, size: 14, color: iconColor),
              ),
              const SizedBox(width: AppSpacing.sPlus),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.body,
                    fontWeight: FontWeight.w700,
                    color: AppColors.onImage,
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: AppSpacing.m),
          ...children,
        ],
      ),
    );
  }
}

/// Tappable row with an icon well, optional subtitle, and trailing widget.
class _ActionRow extends StatelessWidget {
  const _ActionRow({
    required this.icon,
    required this.title,
    required this.onTap,
    this.iconColor,
    this.subtitle,
  });

  final IconData icon;
  final Color? iconColor;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = iconColor ?? AppColors.onImageTertiary;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.s),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
              child: Icon(icon, size: 15, color: color),
            ),
            const SizedBox(width: AppSpacing.m),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.cardTitle,
                      fontWeight: FontWeight.w600,
                      color: AppColors.onImage,
                    ),
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.micro,
                        color: AppColors.onImageTertiary,
                      ),
                    ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: AppColors.onImageTertiary,
            ),
          ],
        ),
      ),
    );
  }
}

/// Row with a trailing switch.
class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
    this.trailingLeading,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String? subtitle;
  final Widget? trailingLeading;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.s),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: Icon(icon, size: 15, color: iconColor),
          ),
          const SizedBox(width: AppSpacing.m),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.cardTitle,
                    fontWeight: FontWeight.w600,
                    color: AppColors.onImage,
                  ),
                ),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.micro,
                      color: AppColors.onImageTertiary,
                    ),
                  ),
              ],
            ),
          ),
          if (trailingLeading != null) ...[
            trailingLeading!,
            const SizedBox(width: AppSpacing.s),
          ],
          Switch(
            value: value,
            onChanged: onChanged,
            activeTrackColor: AppColors.eco,
          ),
        ],
      ),
    );
  }
}

/// Greeting message row — host sets a welcome message shown to listeners on join.
class _GreetingRow extends StatefulWidget {
  const _GreetingRow({required this.greeting, required this.onSet});
  final String greeting;
  final ValueChanged<String> onSet;

  @override
  State<_GreetingRow> createState() => _GreetingRowState();
}

class _GreetingRowState extends State<_GreetingRow> {
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.greeting);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.m),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: AppColors.amber.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: const Icon(Icons.waving_hand_rounded, size: 15, color: AppColors.amber),
              ),
              const SizedBox(width: AppSpacing.m),
              const Expanded(
                child: Text(
                  'Welcome greeting',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.cardTitle,
                    fontWeight: FontWeight.w600,
                    color: AppColors.onImage,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s),
          Text(
            'Shown as a banner when new listeners join the room.',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.caption,
              color: AppColors.onImageTertiary,
            ),
          ),
          const SizedBox(height: AppSpacing.s),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _ctrl,
                  maxLength: 160,
                  style: const TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.body,
                    color: AppColors.onImage,
                  ),
                  decoration: InputDecoration(
                    hintText: 'e.g. Welcome! Glad you are here.',
                    hintStyle: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.body,
                      color: AppColors.onImageTertiary,
                    ),
                    isDense: true,
                    filled: true,
                    fillColor: Colors.white.withValues(alpha: 0.06),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                      borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                      borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                      borderSide: const BorderSide(color: AppColors.amber),
                    ),
                    counterText: '',
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.s),
              GestureDetector(
                onTap: () {
                  widget.onSet(_ctrl.text.trim());
                  ScaffoldMessenger.of(context)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(
                      const SnackBar(
                        content: Text('Greeting message saved'),
                        behavior: SnackBarBehavior.floating,
                        duration: Duration(seconds: 2),
                      ),
                    );
                },
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: AppColors.amber,
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                  ),
                  child: const Icon(Icons.check_rounded, size: 18, color: Colors.black),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Read-only info row.
class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.trailing,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.s),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: Icon(icon, size: 15, color: iconColor),
          ),
          const SizedBox(width: AppSpacing.m),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.cardTitle,
                fontWeight: FontWeight.w600,
                color: AppColors.onImage,
              ),
            ),
          ),
          trailing,
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontFamily: AppTypography.fontFamily,
        fontSize: AppTypography.micro,
        fontWeight: FontWeight.w700,
        letterSpacing: AppTypography.trackingWide,
        color: AppColors.onImageTertiary,
      ),
    );
  }
}

class _SmallIconButton extends StatelessWidget {
  const _SmallIconButton({
    required this.icon,
    required this.color,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(AppRadius.sm),
            border: Border.all(color: color.withValues(alpha: 0.3)),
          ),
          child: Icon(icon, size: 13, color: color),
        ),
      ),
    );
  }
}

class _PillButton extends StatelessWidget {
  const _PillButton({
    required this.label,
    required this.color,
    required this.onTap,
  });

  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.m,
          vertical: AppSpacing.xs,
        ),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(AppRadius.circle),
          border: Border.all(color: color.withValues(alpha: 0.4)),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.micro,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ),
    );
  }
}

class _LiveStatusChip extends StatelessWidget {
  const _LiveStatusChip({required this.isLive});

  final bool isLive;

  @override
  Widget build(BuildContext context) {
    final color = isLive ? AppColors.eco : AppColors.onImageTertiary;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s,
        vertical: AppSpacing.xxs,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(AppRadius.s),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color,
            ),
          ),
          const SizedBox(width: 5),
          Text(
            isLive ? 'LIVE' : 'OFFLINE',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.micro,
              fontWeight: FontWeight.w700,
              letterSpacing: AppTypography.trackingWide,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatCell extends StatelessWidget {
  const _StatCell({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          maxLines: 1,
          style: const TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.titleS,
            fontWeight: FontWeight.w800,
            color: AppColors.onImage,
            letterSpacing: -0.4,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.micro,
            fontWeight: FontWeight.w600,
            letterSpacing: AppTypography.trackingWide,
            color: AppColors.onImageTertiary,
          ),
        ),
      ],
    );
  }
}

class _StatDivider extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 30,
      margin: const EdgeInsets.symmetric(horizontal: AppSpacing.s),
      color: Colors.white.withValues(alpha: 0.08),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Pickers & dialogs
// ═══════════════════════════════════════════════════════════════════

void _showMemberPicker(
  BuildContext context,
  WidgetRef ref,
  List<AudienceMember> audience,
  List<LiveSpeaker> stage,
) {
  final stageIds = stage.map((s) => s.id).toSet();
  final candidates = audience.where((m) => !stageIds.contains(m.id)).toList();
  if (candidates.isEmpty) {
    _toast(context, 'No one available to invite');
    return;
  }
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) => _MemberPickerSheet(
      members: candidates,
      onPick: (member) {
        Navigator.of(sheetContext).pop();
        ref.read(liveHostProvider.notifier).inviteSpeaker(member.id);
        _toast(context, '${member.name} invited to the stage');
      },
    ),
  );
}

class _MemberPickerSheet extends StatelessWidget {
  const _MemberPickerSheet({required this.members, required this.onPick});

  final List<AudienceMember> members;
  final ValueChanged<AudienceMember> onPick;

  @override
  Widget build(BuildContext context) {
    return _DarkSheet(
      children: [
        const _SectionLabel('INVITE TO STAGE'),
        const SizedBox(height: AppSpacing.s),
        for (final member in members) ...[
          GestureDetector(
            onTap: () => onPick(member),
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.s),
              child: Row(
                children: [
                  Avatar(photoId: member.avatar, size: 34),
                  const SizedBox(width: AppSpacing.m),
                  Expanded(
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(
                            member.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: AppTypography.fontFamily,
                              fontSize: AppTypography.body,
                              fontWeight: FontWeight.w600,
                              color: AppColors.onImage,
                            ),
                          ),
                        ),
                        if (member.isVerified) ...[
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.verified_rounded,
                            size: 12,
                            color: AppColors.ecoLight,
                          ),
                        ],
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.person_add_alt_1_rounded,
                    size: 16,
                    color: AppColors.ecoLight,
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

void _showCommentPicker(BuildContext context, WidgetRef ref) {
  final comments = ref
      .read(liveCommentProvider)
      .visibleComments
      .where((c) => !c.isSystem && !c.isJoin)
      .take(8)
      .toList();
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) => _CommentPickerSheet(
      comments: comments,
      onPick: (comment) {
        Navigator.of(sheetContext).pop();
        ref.read(liveCommentProvider.notifier).pinComment(comment.id);
        _toast(context, 'Comment pinned');
      },
    ),
  );
}

class _CommentPickerSheet extends StatelessWidget {
  const _CommentPickerSheet({required this.comments, required this.onPick});

  final List<LiveComment> comments;
  final ValueChanged<LiveComment> onPick;

  @override
  Widget build(BuildContext context) {
    return _DarkSheet(
      children: [
        const _SectionLabel('PIN A COMMENT'),
        const SizedBox(height: AppSpacing.s),
        if (comments.isEmpty)
          const Padding(
            padding: EdgeInsets.all(AppSpacing.m),
            child: Text(
              'No comments yet — say something in chat first',
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.meta,
                color: AppColors.onImageTertiary,
              ),
            ),
          ),
        for (final comment in comments)
          GestureDetector(
            onTap: () => onPick(comment),
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.s),
              child: Row(
                children: [
                  Avatar(photoId: comment.authorAvatar, size: 30),
                  const SizedBox(width: AppSpacing.m),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          comment.authorName,
                          style: const TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: AppTypography.micro,
                            fontWeight: FontWeight.w700,
                            color: AppColors.ecoLight,
                          ),
                        ),
                        Text(
                          comment.text,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: AppTypography.meta,
                            color: AppColors.onImageSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.push_pin_rounded,
                    size: 15,
                    color: AppColors.ecoLight,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

Future<void> _showTitleEditor(
  BuildContext context,
  WidgetRef ref,
  String current,
) async {
  final controller = TextEditingController(text: current);
  final result = await showDialog<String>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: AppColors.glassSheetBackground,
      title: const Text(
        'Edit room title',
        style: TextStyle(fontFamily: AppTypography.fontFamily),
      ),
      content: TextField(
        controller: controller,
        maxLength: 60,
        autofocus: true,
        style: const TextStyle(fontFamily: AppTypography.fontFamily),
        decoration: const InputDecoration(
          hintText: 'Room title',
          counterText: '',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(controller.text.trim()),
          child: const Text('Save'),
        ),
      ],
    ),
  );
  if (result == null || result.isEmpty) return;
  if (!context.mounted) return;
  ref.read(liveHostProvider.notifier).setRoomTitle(result);
  _toast(context, 'Room title updated');
}

void _showCategoryPicker(BuildContext context, WidgetRef ref, String current) {
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) => OptionSheet(
      title: 'Category',
      options: liveCategories.where((c) => c != 'All').toList(),
      selected: current,
      onSelect: (category) {
        Navigator.of(sheetContext).pop();
        ref.read(liveHostProvider.notifier).setRoomCategory(category);
        _toast(context, 'Category updated');
      },
    ),
  );
}

// ═══════════════════════════════════════════════════════════════════
// Shared dark sheet chrome for nested pickers
// ═══════════════════════════════════════════════════════════════════

class _DarkSheet extends StatelessWidget {
  const _DarkSheet({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {    return ClipRRect(
      borderRadius: const BorderRadius.vertical(
        top: Radius.circular(AppRadius.xl),
      ),
      // No blur: flat opaque sheet (Podbean reference style).
      child: Container(
        decoration: BoxDecoration(
          color: Color.alphaBlend(
            AppColors.glassSheetBackground,
            AppColors.background,
          ),
          border: Border(top: BorderSide(color: AppColors.hairline)),
        ),
        padding: EdgeInsets.fromLTRB(
          AppSpacing.xl,
          AppSpacing.sPlus,
          AppSpacing.xl,
          MediaQuery.paddingOf(context).bottom + AppSpacing.l,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 32,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(AppRadius.micro),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.m),
            ...children,
          ],
        ),
        ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Helpers
// ═══════════════════════════════════════════════════════════════════

void _toast(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(milliseconds: 1400),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.m),
        ),
      ),
    );
}

String _joinedLabel(DateTime joinedAt) {
  final diff = DateTime.now().difference(joinedAt);
  if (diff.inMinutes < 1) return 'now';
  if (diff.inHours < 1) return '${diff.inMinutes}m ago';
  if (diff.inDays < 1) return '${diff.inHours}h ago';
  return '${diff.inDays}d ago';
}
