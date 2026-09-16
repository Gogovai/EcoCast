import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/animations/app_animations.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_glass.dart';
import '../../../core/theme/app_gradients.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_shadows.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/avatar.dart';
import '../../../core/widgets/glass_container.dart';
import '../../../../repositories/authentication_repository.dart';
import '../comments/comments.dart';
import '../live_data.dart';
import '../live_host_data.dart';
import '../live_host_provider.dart';
import '../live_voice_service.dart';

/// Podbean-style unified bottom control dock for the creator live room.
///
/// Combines all creator controls into a single flush dock at the bottom:
/// [Comment Input] [Mic Toggle] [Sound FX/Mixer] [Call-In Queue] [End Stream]
/// 
/// Replaces the old floating action rail and separate comment input.
class CreatorBottomDock extends ConsumerStatefulWidget {
  const CreatorBottomDock({
    super.key,
    required this.room,
    required this.onEndRoom,
    required this.onUploadRecording,
    required this.onOpenShareSheet,
    required this.onOpenControls,
  });

  final LiveRoom room;
  final VoidCallback onEndRoom;
  final Future<void> Function(List<int> bytes, int duration, String mimeType)? onUploadRecording;
  final VoidCallback onOpenShareSheet;
  final VoidCallback onOpenControls;

  @override
  ConsumerState<CreatorBottomDock> createState() => _CreatorBottomDockState();
}

class _CreatorBottomDockState extends ConsumerState<CreatorBottomDock> {
  Timer? _recordingTimer;
  Duration _recordingDuration = Duration.zero;

  @override
  void initState() {
    super.initState();
    _startRecordingTimer();
  }

  @override
  void dispose() {
    _recordingTimer?.cancel();
    super.dispose();
  }

  void _startRecordingTimer() {
    _recordingTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      final hostState = ref.read(liveHostProvider);
      if (hostState.host?.isRecording == true && hostState.host?.recordingStartedAt != null) {
        if (mounted) {
          setState(() {
            _recordingDuration = DateTime.now().difference(hostState.host!.recordingStartedAt!);
          });
        }
      } else {
        if (mounted && _recordingDuration != Duration.zero) {
          setState(() => _recordingDuration = Duration.zero);
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final voice = ref.watch(liveVoiceProvider);
    final hostState = ref.watch(liveHostProvider);
    final pendingRequests = hostState.requests.length;
    final canPublish = voice.canPublish;
    final micEnabled = voice.micEnabled;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.m,
          AppSpacing.s,
          AppSpacing.m,
          AppSpacing.m,
        ),
        child: GlassContainer(
          spec: GlassSpec(
            background: Colors.white.withValues(alpha: 0.06),
            blurSigma: 20,
            saturation: 1.5,
            borderColor: Colors.white.withValues(alpha: 0.12),
          ),
          borderRadius: BorderRadius.circular(AppRadius.xxl),
          padding: const EdgeInsets.fromLTRB(AppSpacing.m, AppSpacing.s, AppSpacing.m, AppSpacing.s),
          child: Row(
            children: [
              // 1. Comment Input (flexible width)
              Expanded(
                child: CommentInputWidget(
                  roomId: widget.room.id,
                  currentUserId: ref.read(currentUserProvider)?.id ?? 'demo-user',
                  currentUserName: ref.read(currentUserProvider)?.displayName ?? 'Host',
                  currentUserAvatar: ref.read(currentUserProvider)?.avatarUrl ?? '',
                  currentUserRole: CommentAuthorRole.host,
                  onCancelReply: () {},
                ),
              ),
              const SizedBox(width: AppSpacing.s),

              // 2. Mic Toggle Button
              _MicToggleButton(
                canPublish: canPublish,
                micEnabled: micEnabled,
                onTap: () => ref.read(liveVoiceProvider.notifier).setMicrophoneEnabled(!micEnabled),
              ),
              const SizedBox(width: AppSpacing.s),

              // 3. Sound FX / Mixer Button
              _SoundFxButton(
                onTap: () => _showSoundFxSheet(context),
              ),
              const SizedBox(width: AppSpacing.s),

              // 4. Call-In / Request Queue Button
              _CallInButton(
                pendingCount: pendingRequests,
                onTap: () => _showCallInQueueSheet(context),
              ),
              const SizedBox(width: AppSpacing.s),

              // 5. End Stream Button (far right, isolated)
              _EndStreamButton(
                onTap: () => _showEndStreamConfirmation(context),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showSoundFxSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.55),
      builder: (sheetContext) => const _SoundFxSheet(),
    );
  }

  void _showCallInQueueSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.55),
      builder: (sheetContext) => _CallInQueueSheet(roomId: widget.room.id),
    );
  }

  void _showEndStreamConfirmation(BuildContext context) {
    showDialog<bool>(
      context: context,
      builder: (dialogContext) => const _EndStreamDialog(),
    ).then((confirmed) {
      if (confirmed == true && mounted) {
        widget.onEndRoom();
      }
    });
  }
}

/// Mic toggle button with clear visual states (Active Gold / Muted Red with Slash)
class _MicToggleButton extends StatelessWidget {
  const _MicToggleButton({
    required this.canPublish,
    required this.micEnabled,
    required this.onTap,
  });

  final bool canPublish;
  final bool micEnabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isActive = canPublish && micEnabled;
    final isMuted = canPublish && !micEnabled;

    return Semantics(
      label: isActive ? 'Mute microphone' : 'Unmute microphone',
      button: true,
      child: GestureDetector(
        onTap: canPublish ? onTap : null,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: AppAnimations.toggle,
          curve: AppAnimations.springOut,
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: isActive
                ? AppGradients.liveButton
                : LinearGradient(
                    colors: [Colors.white.withValues(alpha: 0.1), Colors.white.withValues(alpha: 0.04)],
                  ),
            boxShadow: isActive
                ? AppShadows.buttonMedium(AppColors.eco)
                : null,
            border: Border.all(
              color: isActive
                  ? AppColors.eco.withValues(alpha: 0.5)
                  : Colors.white.withValues(alpha: 0.1),
              width: 1.5,
            ),
          ),
          child: Icon(
            isMuted ? Icons.mic_off_rounded : Icons.mic_rounded,
            size: 22,
            color: isActive
                ? Colors.white
                : (isMuted ? AppColors.coral : AppColors.onImageTertiary),
          ),
        ),
      ),
    );
  }
}

/// Sound FX / Mixer trigger button
class _SoundFxButton extends StatelessWidget {
  const _SoundFxButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Sound effects and mixer',
      button: true,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white.withValues(alpha: 0.08),
            border: Border.all(color: Colors.white.withValues(alpha: 0.12), width: 1.5),
          ),
          child: const Icon(
            Icons.tune_rounded,
            size: 22,
            color: AppColors.sky,
          ),
        ),
      ),
    );
  }
}

/// Call-In / Request Queue button with pending count badge
class _CallInButton extends StatelessWidget {
  const _CallInButton({
    required this.pendingCount,
    required this.onTap,
  });

  final int pendingCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final hasPending = pendingCount > 0;

    return Semantics(
      label: hasPending ? '$pendingCount speaker requests pending' : 'Speaker queue',
      button: true,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: hasPending
                    ? LinearGradient(
                        colors: [AppColors.amber.withValues(alpha: 0.3), AppColors.amber.withValues(alpha: 0.1)],
                      )
                    : null,
                color: hasPending ? null : Colors.white.withValues(alpha: 0.08),
                border: Border.all(
                  color: hasPending
                      ? AppColors.amber.withValues(alpha: 0.5)
                      : Colors.white.withValues(alpha: 0.12),
                  width: 1.5,
                ),
              ),
              child: Icon(
                Icons.person_add_alt_1_rounded,
                size: 22,
                color: hasPending ? AppColors.amber : AppColors.onImageSecondary,
              ),
            ),
            if (hasPending)
              Positioned(
                right: -2,
                top: -2,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  decoration: BoxDecoration(
                    color: AppColors.coral,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.black, width: 1.5),
                  ),
                  constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
                  child: Center(
                    child: Text(
                      '$pendingCount',
                      style: const TextStyle(
                        fontFamily: 'SF Pro',
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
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

/// End Stream button - isolated on far right, requires confirmation
class _EndStreamButton extends StatelessWidget {
  const _EndStreamButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'End live stream',
      button: true,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: AppAnimations.toggle,
          curve: AppAnimations.springOut,
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.red.withValues(alpha: 0.15),
            border: Border.all(color: AppColors.red.withValues(alpha: 0.4), width: 1.5),
            boxShadow: [
              BoxShadow(
                color: AppColors.red.withValues(alpha: 0.2),
                blurRadius: 8,
                spreadRadius: 1,
              ),
            ],
          ),
          child: const Icon(
            Icons.stop_rounded,
            size: 22,
            color: AppColors.red,
          ),
        ),
      ),
    );
  }
}

/// Sound FX / Mixer bottom sheet
class _SoundFxSheet extends ConsumerStatefulWidget {
  const _SoundFxSheet({super.key});

  @override
  ConsumerState<_SoundFxSheet> createState() => _SoundFxSheetState();
}

class _SoundFxSheetState extends ConsumerState<_SoundFxSheet> {
  double _micVolume = 1.0;
  double _bgMusicVolume = 0.5;

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.55,
      minChildSize: 0.3,
      maxChildSize: 0.85,
      builder: (context, scrollController) => Container(
        decoration: BoxDecoration(
          color: const Color(0xFF15151A),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadius.xxl)),
          border: Border(top: BorderSide(color: Colors.white.withValues(alpha: 0.1))),
        ),
        child: ListView(
          controller: scrollController,
          padding: const EdgeInsets.fromLTRB(AppSpacing.xl, AppSpacing.l, AppSpacing.xl, AppSpacing.xl),
          children: [
            // Handle
            Center(
              child: Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: AppSpacing.l),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(AppRadius.micro),
                ),
              ),
            ),
            // Title
            Text(
              'Sound FX & Mixer',
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.section,
                fontWeight: FontWeight.w800,
                color: AppColors.onImage,
              ),
            ),
            const SizedBox(height: AppSpacing.l),

            // Sound Effects
            _SectionLabel('SOUND EFFECTS'),
            const SizedBox(height: AppSpacing.m),
            _SoundFxGrid(),
            const SizedBox(height: AppSpacing.xl),

            // Volume Mixer
            _SectionLabel('VOLUME MIXER'),
            const SizedBox(height: AppSpacing.m),
            _VolumeSlider(
              label: 'Host Mic',
              value: _micVolume,
              onChanged: (v) => setState(() => _micVolume = v),
              icon: Icons.mic_rounded,
              iconColor: AppColors.eco,
            ),
            const SizedBox(height: AppSpacing.m),
            _VolumeSlider(
              label: 'Background Music',
              value: _bgMusicVolume,
              onChanged: (v) => setState(() => _bgMusicVolume = v),
              icon: Icons.music_note_rounded,
              iconColor: AppColors.violet,
            ),
            const SizedBox(height: AppSpacing.xl),

            // Test buttons
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      // TODO: Play test sound
                    },
                    icon: const Icon(Icons.volume_up_rounded, size: 18),
                    label: const Text('Test Mic'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.onImage,
                      side: BorderSide(color: Colors.white.withValues(alpha: 0.2)),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.m),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      // TODO: Play test background music
                    },
                    icon: const Icon(Icons.music_note_rounded, size: 18),
                    label: const Text('Test Music'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.onImage,
                      side: BorderSide(color: Colors.white.withValues(alpha: 0.2)),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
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

class _SoundFxGrid extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final effects = [
      ('Applause', Icons.celebration_rounded, AppColors.amber),
      ('Laughter', Icons.emoji_emotions_rounded, AppColors.violet),
      ('Drumroll', Icons.music_note_rounded, AppColors.sky),
      ('Cheer', Icons.sports_esports_rounded, AppColors.coral),
      ('Gasp', Icons.emoji_events_rounded, AppColors.indigo),
      ('Boo', Icons.thumb_down_rounded, AppColors.red),
    ];

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: AppSpacing.m,
        crossAxisSpacing: AppSpacing.m,
        childAspectRatio: 1.1,
      ),
      itemCount: effects.length,
      itemBuilder: (context, index) {
        final (label, icon, color) = effects[index];
        return _SoundFxGridButton(label: label, icon: icon, color: color);
      },
    );
  }
}

class _SoundFxGridButton extends StatelessWidget {
  const _SoundFxGridButton({
    required this.label,
    required this.icon,
    required this.color,
  });

  final String label;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          // TODO: Play sound effect
        },
        borderRadius: BorderRadius.circular(AppRadius.m),
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.m),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(AppRadius.m),
            border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.2),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 22, color: color),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.micro,
                  fontWeight: FontWeight.w600,
                  color: AppColors.onImage,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _VolumeSlider extends ConsumerStatefulWidget {
  const _VolumeSlider({
    required this.label,
    required this.value,
    required this.onChanged,
    required this.icon,
    required this.iconColor,
  });

  final String label;
  final double value;
  final ValueChanged<double> onChanged;
  final IconData icon;
  final Color iconColor;

  @override
  ConsumerState<_VolumeSlider> createState() => _VolumeSliderState();
}

class _VolumeSliderState extends ConsumerState<_VolumeSlider> {
  late double _localValue;

  @override
  void initState() {
    super.initState();
    _localValue = widget.value;
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(widget.icon, size: 16, color: widget.iconColor),
            const SizedBox(width: AppSpacing.s),
            Text(
              widget.label,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.body,
                fontWeight: FontWeight.w600,
                color: AppColors.onImage,
              ),
            ),
            const Spacer(),
            Text(
              '${(_localValue * 100).round()}%',
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.micro,
                fontWeight: FontWeight.w600,
                color: AppColors.onImageTertiary,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            activeTrackColor: widget.iconColor,
            inactiveTrackColor: Colors.white.withValues(alpha: 0.1),
            thumbColor: widget.iconColor,
            overlayColor: widget.iconColor.withValues(alpha: 0.2),
            trackHeight: 4,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 10),
          ),
          child: Slider(
            value: _localValue,
            onChanged: (v) {
              setState(() => _localValue = v);
              widget.onChanged(v);
            },
            min: 0,
            max: 1,
          ),
        ),
      ],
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
      style: TextStyle(
        fontFamily: AppTypography.fontFamily,
        fontSize: AppTypography.micro,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.5,
        color: AppColors.onImageTertiary,
      ),
    );
  }
}

/// Call-In / Speaker Queue sheet
class _CallInQueueSheet extends ConsumerWidget {
  const _CallInQueueSheet({super.key, required this.roomId});

  final int roomId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hostState = ref.watch(liveHostProvider);
    final requests = hostState.requests;
    final audience = hostState.audience;

    return DraggableScrollableSheet(
      initialChildSize: 0.65,
      minChildSize: 0.4,
      maxChildSize: 0.9,
      builder: (context, scrollController) => Container(
        decoration: BoxDecoration(
          color: const Color(0xFF15151A),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadius.xxl)),
          border: Border(top: BorderSide(color: Colors.white.withValues(alpha: 0.1))),
        ),
        child: ListView(
          controller: scrollController,
          padding: const EdgeInsets.fromLTRB(AppSpacing.xl, AppSpacing.l, AppSpacing.xl, AppSpacing.xl),
          children: [
            // Handle
            Center(
              child: Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: AppSpacing.l),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(AppRadius.micro),
                ),
              ),
            ),
            // Header with count badge
            Row(
              children: [
                Text(
                  'Speaker Queue',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.section,
                    fontWeight: FontWeight.w800,
                    color: AppColors.onImage,
                  ),
                ),
                const Spacer(),
                if (requests.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.amber.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(AppRadius.xs),
                      border: Border.all(color: AppColors.amber.withValues(alpha: 0.4)),
                    ),
                    child: Text(
                      '${requests.length} pending',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.micro,
                        fontWeight: FontWeight.w700,
                        color: AppColors.amber,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.l),

            // Pending requests
            if (requests.isEmpty) ...[
              _EmptyState(
                icon: Icons.person_add_alt_1_rounded,
                title: 'No pending requests',
                subtitle: 'Listeners who request to speak will appear here.',
              ),
            ] else ...[
              _SectionLabel('PENDING REQUESTS'),
              const SizedBox(height: AppSpacing.m),
              ...requests.map((request) => _RequestTile(
                request: request,
                onApprove: () {
                  ref.read(liveHostProvider.notifier).approveSpeakerRequest(request.id);
                  Navigator.of(context).pop();
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('${request.name} joined the stage'),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                },
                onReject: () {
                  ref.read(liveHostProvider.notifier).rejectSpeakerRequest(request.id);
                },
              )),
            ],
            if (requests.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.xl),
            ],

            // Invite speaker section
            _SectionLabel('INVITE SPEAKER'),
            const SizedBox(height: AppSpacing.m),
            _InviteSpeakerGrid(audience: audience),
          ],
        ),
      ),
    );
  }
}

class _RequestTile extends StatelessWidget {
  const _RequestTile({
    required this.request,
    required this.onApprove,
    required this.onReject,
  });

  final SpeakerRequest request;
  final VoidCallback onApprove;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.s),
      padding: const EdgeInsets.all(AppSpacing.m),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(AppRadius.m),
        border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
      ),
      child: Row(
        children: [
          // Avatar
          Avatar(photoId: request.avatar, size: 44),
          const SizedBox(width: AppSpacing.m),
          // Name + status
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  request.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.body,
                    fontWeight: FontWeight.w700,
                    color: AppColors.onImage,
                  ),
                ),
                const SizedBox(height: 2),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppColors.amber.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(AppRadius.xs),
                    border: Border.all(color: AppColors.amber.withValues(alpha: 0.4)),
                  ),
                  child: Text(
                    'Waiting for approval',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.micro,
                      fontWeight: FontWeight.w600,
                      color: AppColors.amber,
                    ),
                  ),
                ),
              ],
            ),
          ),
          // Actions
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                onPressed: onReject,
                icon: const Icon(Icons.close_rounded, size: 18),
                color: AppColors.coral,
                tooltip: 'Reject',
                style: IconButton.styleFrom(
                  backgroundColor: AppColors.coral.withValues(alpha: 0.15),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              FilledButton.icon(
                onPressed: onApprove,
                icon: const Icon(Icons.check_rounded, size: 16),
                label: const Text('Accept'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.eco,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _InviteSpeakerGrid extends StatelessWidget {
  const _InviteSpeakerGrid({required this.audience});

  final List<AudienceMember> audience;

  @override
  Widget build(BuildContext context) {
    final available = audience
        .where((m) => m.role == 'listener' && !m.onStage)
        .take(12)
        .toList();

    if (available.isEmpty) {
      return _EmptyState(
        icon: Icons.person_search_rounded,
        title: 'No available listeners',
        subtitle: 'All listeners are already on stage or muted.',
      );
    }

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 4,
        mainAxisSpacing: AppSpacing.s,
        crossAxisSpacing: AppSpacing.s,
        childAspectRatio: 0.85,
      ),
      itemCount: available.length,
      itemBuilder: (context, index) {
        final member = available[index];
        return _InviteSpeakerTile(member: member);
      },
    );
  }
}

class _InviteSpeakerTile extends ConsumerWidget {
  const _InviteSpeakerTile({required this.member});

  final AudienceMember member;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          ref.read(liveHostProvider.notifier).inviteSpeaker(member.id);
          Navigator.of(context).pop();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('${member.name} invited to the stage'),
              behavior: SnackBarBehavior.floating,
            ),
          );
        },
        borderRadius: BorderRadius.circular(AppRadius.m),
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.s),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(AppRadius.m),
            border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Avatar(photoId: member.avatar, size: 36),
              const SizedBox(height: AppSpacing.xs),
              Text(
                member.name,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: AppColors.onImage,
                ),
              ),
              if (member.isVerified) ...[
                const SizedBox(height: 2),
                Icon(Icons.verified_rounded, size: 10, color: AppColors.sky),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
      child: Column(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.06),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 28, color: AppColors.onImageTertiary),
          ),
          const SizedBox(height: AppSpacing.m),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.body,
              fontWeight: FontWeight.w700,
              color: AppColors.onImage,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.meta,
              color: AppColors.onImageTertiary,
            ),
          ),
        ],
      ),
    );
  }
}

/// End Stream confirmation dialog
class _EndStreamDialog extends StatelessWidget {
  const _EndStreamDialog({super.key});

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFF1E1E26),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.xl)),
      title: Text(
        'End Live Broadcast?',
        style: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: AppTypography.section,
          fontWeight: FontWeight.w800,
          color: AppColors.onImage,
        ),
      ),
      content: Text(
        'This will end the live session for all listeners. The recording will be processed and saved as a podcast episode.',
        style: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: AppTypography.body,
          color: AppColors.onImageSecondary,
        ),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(AppSpacing.m, 0, AppSpacing.m, AppSpacing.m),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(
            'Cancel',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.button,
              fontWeight: FontWeight.w700,
              color: AppColors.onImageSecondary,
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.m),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.red,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.m)),
          ),
          child: Text(
            'End Stream',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.button,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}