import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/avatar.dart';
import '../live_data.dart';

/// A compact 4-column grid of live room participants (speakers on stage).
///
/// Each participant shows a circular avatar, truncated name, microphone
/// state indicator, and optional gift count. Replaces the horizontal
/// SpeakerStrip with a grid layout matching the reference composition.
///
/// Uses real [LiveSpeaker] data from the telemetry provider — no mock data.
class LiveParticipantGrid extends StatelessWidget {
  const LiveParticipantGrid({
    super.key,
    required this.speakers,
    this.maxVisible = 8,
  });

  /// The speakers on stage (host first, then guests).
  final List<LiveSpeaker> speakers;

  /// Maximum number of participants visible in the grid.
  final int maxVisible;

  @override
  Widget build(BuildContext context) {
    if (speakers.isEmpty) return const SizedBox.shrink();

    final visible = speakers.take(maxVisible).toList();
    final screenWidth = MediaQuery.sizeOf(context).width;

    // Responsive column width: 4 columns with consistent spacing.
    // On wider screens, cap the cell width so the grid doesn't stretch.
    final cellWidth = ((screenWidth - AppSpacing.xl * 2) / 4)
        .clamp(70.0, 90.0);

    return RepaintBoundary(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.m),
        child: Wrap(
          spacing: AppSpacing.m,
          runSpacing: AppSpacing.mPlus,
          alignment: WrapAlignment.center,
          children: [
            for (final speaker in visible)
              SizedBox(
                width: cellWidth,
                child: _ParticipantCell(speaker: speaker),
              ),
          ],
        ),
      ),
    );
  }
}

/// A single participant cell: avatar + name + mic badge + gift count.
class _ParticipantCell extends StatelessWidget {
  const _ParticipantCell({required this.speaker});

  final LiveSpeaker speaker;

  static const double _avatarSize = 56;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // ── Avatar with mic badge ────────────────────────────────
        SizedBox(
          width: _avatarSize + 6,
          height: _avatarSize + 6,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              // Circular avatar with subtle border
              Container(
                width: _avatarSize,
                height: _avatarSize,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: speaker.speaking
                        ? AppColors.eco.withValues(alpha: 0.6)
                        : Colors.white.withValues(alpha: 0.15),
                    width: speaker.speaking ? 2 : 1,
                  ),
                ),
                child: Avatar(photoId: speaker.avatar, size: _avatarSize),
              ),

              // ── Mic state badge (bottom-right) ──────────────────
              Positioned(
                right: 0,
                bottom: 0,
                child: _MicBadge(muted: !speaker.speaking),
              ),
            ],
          ),
        ),

        const SizedBox(height: 5),

        // ── Name (truncated) ─────────────────────────────────────
        SizedBox(
          width: cellWidth,
          child: Text(
            speaker.name,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.caption,
              fontWeight: FontWeight.w600,
              color: speaker.speaking
                  ? AppColors.onImage
                  : AppColors.onImageSecondary,
            ),
          ),
        ),

        const SizedBox(height: 2),

        // ── Gift count row (real count; hidden when zero, as the
        // reference only shows the badge for users who have gifted) ──
        if (speaker.giftCount > 0)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const _OnlineDot(),
              const SizedBox(width: 3),
              Text(
                '${speaker.giftCount}',
                style: const TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.micro,
                  fontWeight: FontWeight.w600,
                  color: AppColors.onImageTertiary,
                ),
              ),
            ],
          ),
      ],
    );
  }

  /// Width constraint for the name text — matches the cell width.
  double get cellWidth => 76;
}

/// Small circular badge indicating microphone state.
/// Blue background with mic-off icon when muted.
class _MicBadge extends StatelessWidget {
  const _MicBadge({required this.muted});

  final bool muted;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 20,
      height: 20,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: muted
            ? AppColors.sky.withValues(alpha: 0.9)
            : AppColors.eco.withValues(alpha: 0.9),
        border: Border.all(
          color: const Color(0xFF0A0A15),
          width: 1.5,
        ),
      ),
      child: Icon(
        muted ? Icons.mic_off_rounded : Icons.mic_rounded,
        size: 11,
        color: Colors.white,
      ),
    );
  }
}

/// Softly glowing green dot — the online/status cue.
class _OnlineDot extends StatelessWidget {
  const _OnlineDot();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 6,
      height: 6,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.sky,
        boxShadow: [
          BoxShadow(
            color: AppColors.sky.withValues(alpha: 0.4),
            blurRadius: 3,
          ),
        ],
      ),
    );
  }
}
