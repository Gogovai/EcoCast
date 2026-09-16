import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/avatar.dart';
import '../live_data.dart';

/// Podbean-style 4-column speaker grid.
///
/// Shows filled speaker slots (avatar + name + mic badge + gift count)
/// and empty co-host invite slots ("+ #N Co-host"). Matches Podbean's
/// exact layout from the reference screenshots.
class LiveParticipantGrid extends StatelessWidget {
  const LiveParticipantGrid({
    super.key,
    required this.speakers,
    this.maxSlots = 8,
  });

  final List<LiveSpeaker> speakers;
  final int maxSlots;

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final cellWidth = ((screenWidth - AppSpacing.xl * 2) / 4)
        .clamp(70.0, 90.0);

    // Build the grid cells: filled slots for speakers, empty for the rest.
    final cells = <Widget>[];
    for (var i = 0; i < maxSlots; i++) {
      if (i < speakers.length) {
        cells.add(
          SizedBox(
            width: cellWidth,
            child: _FilledSpeakerCell(speaker: speakers[i]),
          ),
        );
      } else {
        cells.add(
          SizedBox(
            width: cellWidth,
            child: _EmptyCoHostCell(position: i + 1),
          ),
        );
      }
    }

    return RepaintBoundary(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.m),
        child: Wrap(
          spacing: AppSpacing.m,
          runSpacing: AppSpacing.s,
          alignment: WrapAlignment.center,
          children: cells,
        ),
      ),
    );
  }
}

/// A filled speaker cell: circular avatar with mic badge, name, and gift count.
class _FilledSpeakerCell extends StatelessWidget {
  const _FilledSpeakerCell({required this.speaker});

  final LiveSpeaker speaker;

  static const double _avatarSize = 64;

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
              // Circular avatar with border
              Container(
                width: _avatarSize,
                height: _avatarSize,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: speaker.speaking
                        ? AppColors.eco.withValues(alpha: 0.7)
                        : Colors.white.withValues(alpha: 0.12),
                    width: speaker.speaking ? 2.5 : 1,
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

        // ── Name (truncated) with dark vignette for contrast ───────
        Container(
          width: cellWidth,
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(AppRadius.xs),
          ),
          child: Text(
            speaker.name,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: speaker.speaking
                  ? AppColors.onImage
                  : AppColors.onImageSecondary,
            ),
          ),
        ),

        const SizedBox(height: 2),

        // ── Gift count (gem icon + count) with dark vignette ───────
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(AppRadius.xs),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.diamond_rounded,
                size: 10,
                color: AppColors.sky.withValues(alpha: 0.8),
              ),
              const SizedBox(width: 2),
              Text(
                '${speaker.giftCount}',
                style: const TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: AppColors.onImageTertiary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  double get cellWidth => 76;
}

/// An empty co-host slot: gray circle with "+" icon and position label.
/// Includes a dark vignette behind the label for WCAG contrast against
/// busy background artwork (Podbean-style).
class _EmptyCoHostCell extends StatelessWidget {
  const _EmptyCoHostCell({required this.position});

  final int position;

  static const double _avatarSize = 64;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // ── Empty slot circle with + icon ────────────────────────
        Container(
          width: _avatarSize,
          height: _avatarSize,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white.withValues(alpha: 0.08),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.12),
              width: 1,
            ),
          ),
          child: Icon(
            Icons.person_outline_rounded,
            size: 24,
            color: Colors.white.withValues(alpha: 0.35),
          ),
        ),

        const SizedBox(height: 5),

        // ── "#N Co-host" label with dark vignette for contrast ────
        Container(
          width: 80,
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(AppRadius.xs),
          ),
          child: Text(
            '#$position Co-host',
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: Colors.white.withValues(alpha: 0.9),
            ),
          ),
        ),
      ],
    );
  }
}

/// Small circular badge indicating microphone state.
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
            ? AppColors.coral.withValues(alpha: 0.9)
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
