import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_glass.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/glass_container.dart';
import '../live_data.dart';
import '../live_host_provider.dart';
import '../live_recorder.dart';
import '../live_voice_service.dart';

/// The creator's bottom control dock — the live-studio control row:
///
/// ```text
/// [ mic ]   [ ● Record / ■ Stop ]   [ call-ins (2) ]   [ chat ]
/// ```
///
/// Every control is backed by the real stack: the mic writes to LiveKit
/// (`setMicrophoneEnabled`) and mirrors to the host panel (`setMicMuted`),
/// the pill drives the real [LiveRecorder] capture that feeds the automatic
/// live-to-podcast episode, the call-ins button opens the spotlight queue
/// (pending speaker requests) and the chat button toggles the live chat.
///
/// The primary pill deliberately controls *recording*, not the session — the
/// session ends from the header's power control, exactly like the reference
/// (the studio keeps timing while the pill shows Stop/Pause).
class CreatorBottomDock extends ConsumerWidget {
  const CreatorBottomDock({
    super.key,
    required this.room,
    required this.chatOpen,
    required this.onToggleChat,
    required this.onOpenControls,
    this.onUploadRecording,
  });

  final LiveRoom room;

  /// Whether the live chat composer is currently open above the dock.
  final bool chatOpen;

  /// Toggles the chat composer.
  final VoidCallback onToggleChat;

  /// Opens the creator control panel (guests, call-ins, room, audience).
  final VoidCallback onOpenControls;

  /// Uploads a finished recording and publishes the resulting episode.
  final Future<void> Function(List<int> bytes, int duration, String mimeType)?
      onUploadRecording;

  /// Mirrors the LiveKit mic track into the host panel and the local state.
  Future<void> _toggleMic(BuildContext context, WidgetRef ref) async {
    final voice = ref.read(liveVoiceProvider);
    final next = !voice.micEnabled;
    await ref.read(liveVoiceProvider.notifier).setMicrophoneEnabled(next);
    await ref.read(liveHostProvider.notifier).setMicMuted(!next);
    if (next && !ref.read(liveVoiceProvider).micEnabled && context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              'Your microphone connected, but audio could not be published. '
              'Check your browser microphone permission and try again.',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
    }
  }

  /// Starts / stops the real recording that becomes the podcast episode.
  Future<void> _toggleRecording(
    BuildContext context,
    WidgetRef ref,
    bool isRecording,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final recorder = LiveRecorder.instance;

    if (isRecording) {
      final result = await recorder.stop();
      if (result == null) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text(
                'The recording could not be finalized. Please try again.',
              ),
              behavior: SnackBarBehavior.floating,
            ),
          );
        return;
      }
      await ref.read(liveHostProvider.notifier).setRecording(false);
      if (onUploadRecording != null) {
        await onUploadRecording!(
          result.bytes,
          result.durationSeconds,
          result.mimeType,
        );
      }
      return;
    }

    final liveKitRoom = ref.read(liveVoiceProvider.notifier).room;
    if (liveKitRoom == null) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              'Unable to connect to the live audio service — recording '
              'cannot start yet.',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      return;
    }
    final started = await recorder.start(liveKitRoom);
    if (!started) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Live audio is active, but recording could not start.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      return;
    }
    await ref.read(liveHostProvider.notifier).setRecording(true);
  }

  /// Pauses / resumes the capture without ending the session.
  Future<void> _togglePause(BuildContext context, WidgetRef ref) async {
    final recorder = LiveRecorder.instance;
    final messenger = ScaffoldMessenger.of(context);
    if (recorder.isPaused) {
      final ok = await recorder.resume();
      if (!ok) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text('Recording could not be resumed.'),
              behavior: SnackBarBehavior.floating,
            ),
          );
      }
      return;
    }
    final ok = await recorder.pause();
    if (!ok) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Recording could not be paused.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
    }
  }

  /// Flags the current position so the host can find it while editing the
  /// published episode.
  void _markMoment(BuildContext context) {
    final marker = LiveRecorder.instance.addMarker('Marked moment');
    final seconds = marker.offset.inSeconds;
    final stamp = '${(seconds ~/ 60).toString().padLeft(2, '0')}:'
        '${(seconds % 60).toString().padLeft(2, '0')}';
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Moment marked at $stamp'),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(milliseconds: 1400),
        ),
      );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final voice = ref.watch(liveVoiceProvider);
    final hostState = ref.watch(liveHostProvider);
    final isRecording =
        hostState.host?.isRecording ?? LiveRecorder.instance.isRecording;
    final isPaused = LiveRecorder.instance.isPaused;
    final markerCount = LiveRecorder.instance.markers.length;
    final pendingRequests = hostState.requests.length;
    final micOn = voice.micEnabled;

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
            // ── 1. Microphone toggle ────────────────────────────────
            _DockCircleButton(
              icon: micOn ? Icons.mic_rounded : Icons.mic_off_rounded,
              label: micOn ? 'Mute microphone' : 'Unmute microphone',
              active: micOn,
              activeColor: AppColors.eco,
              idleColor: AppColors.coral,
              onTap: () => _toggleMic(context, ref),
            ),
            const SizedBox(width: AppSpacing.s),

            // ── 2. Primary pill: Record / Stop ──────────────────────
            Expanded(
              child: _DockPrimaryPill(
                label: isRecording ? 'Stop' : 'Record',
                icon: isRecording
                    ? Icons.stop_rounded
                    : Icons.fiber_manual_record_rounded,
                active: isRecording,
                onTap: () => _toggleRecording(context, ref, isRecording),
              ),
            ),

            // ── 3. Pause / resume (only while capturing) ────────────
            if (isRecording) ...[
              const SizedBox(width: AppSpacing.s),
              _DockCircleButton(
                icon: isPaused
                    ? Icons.play_arrow_rounded
                    : Icons.pause_rounded,
                label: isPaused ? 'Resume recording' : 'Pause recording',
                active: isPaused,
                activeColor: AppColors.amber,
                onTap: () => _togglePause(context, ref),
              ),
            ],
            const SizedBox(width: AppSpacing.s),

            // ── 4. Mark a moment for editing ────────────────────────
            _DockCircleButton(
              icon: Icons.flag_rounded,
              label: 'Mark this moment',
              active: markerCount > 0,
              activeColor: AppColors.ecoLight,
              badge: markerCount,
              onTap: () => _markMoment(context),
            ),
            const SizedBox(width: AppSpacing.s),

            // ── 5. Call-in / spotlight queue ────────────────────────
            _DockCircleButton(
              icon: Icons.groups_rounded,
              label: pendingRequests > 0
                  ? '$pendingRequests call-in requests waiting'
                  : 'Call-ins and guests',
              active: pendingRequests > 0,
              activeColor: AppColors.amber,
              badge: pendingRequests,
              onTap: onOpenControls,
            ),
            const SizedBox(width: AppSpacing.s),

            // ── 6. Chat toggle ──────────────────────────────────────
            _DockCircleButton(
              icon: chatOpen
                  ? Icons.forum_rounded
                  : Icons.chat_bubble_outline_rounded,
              label: chatOpen ? 'Hide live chat' : 'Show live chat',
              active: chatOpen,
              activeColor: AppColors.sky,
              onTap: onToggleChat,
            ),
          ],
        ),
      ),
    );
  }
}

/// Circular glass dock control with an optional notification badge.
class _DockCircleButton extends StatelessWidget {
  const _DockCircleButton({
    required this.icon,
    required this.label,
    required this.onTap,
    required this.active,
    required this.activeColor,
    this.idleColor,
    this.badge = 0,

  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;
  final Color activeColor;
  final Color? idleColor;
  final int badge;
  /// Diameter of the circular control.
  static const double size = 46;

  @override
  Widget build(BuildContext context) {
    final color = active
        ? activeColor
        : (idleColor ?? AppColors.onImageSecondary);
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          width: size,
          height: size,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              GlassContainer(
                spec: GlassSpec(
                  background: active
                      ? activeColor.withValues(alpha: 0.18)
                      : Colors.white.withValues(alpha: 0.08),
                  blurSigma: 20,
                  saturation: 1.5,
                  borderColor: active
                      ? activeColor.withValues(alpha: 0.45)
                      : Colors.white.withValues(alpha: 0.12),
                ),
                borderRadius: BorderRadius.circular(AppRadius.circle),
                child: SizedBox(
                  width: size,
                  height: size,
                  child: Icon(icon, size: 20, color: color),
                ),
              ),
              if (badge > 0)
                Positioned(
                  right: -2,
                  top: -2,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1,
                    ),
                    constraints: const BoxConstraints(minWidth: 18),
                    decoration: BoxDecoration(
                      color: AppColors.red,
                      borderRadius: BorderRadius.circular(AppRadius.circle),
                      border: Border.all(
                        color: const Color(0xFF15151A),
                        width: 1.5,
                      ),
                    ),
                    child: Text(
                      badge > 9 ? '9+' : '$badge',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.micro,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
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

/// The big primary pill — the wide stop/pause control in EcoCast colors.
class _DockPrimaryPill extends StatelessWidget {
  const _DockPrimaryPill({
    required this.label,
    required this.icon,
    required this.active,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = active ? AppColors.red : AppColors.eco;
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          height: 56,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(AppRadius.circle),
            boxShadow: [
              BoxShadow(
                color: color.withValues(alpha: 0.28),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 20, color: Colors.white),
              const SizedBox(width: AppSpacing.s),
              Text(
                label,
                style: const TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.body,
                  fontWeight: FontWeight.w800,
                  letterSpacing: AppTypography.trackingWide,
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
