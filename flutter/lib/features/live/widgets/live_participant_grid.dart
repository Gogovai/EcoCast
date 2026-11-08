import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/avatar.dart';
import '../live_data.dart';

/// Four-column speaker grid.
///
/// Shows filled speaker slots (avatar + name + mic badge + gift count) and
/// free co-host slots ("#N Co-host") the creator can tap to invite someone
/// onto the stage.
class LiveParticipantGrid extends StatelessWidget {
  const LiveParticipantGrid({
    super.key,
    required this.speakers,
    this.maxSlots = 8,
    this.onTapSpeaker,
    this.onTapEmptySlot,
  });

  final List<LiveSpeaker> speakers;
  final int maxSlots;

  /// Optional tap handler for filled cells — the creator uses it to open
  /// per-speaker moderation (mute / remove / promote).
  final ValueChanged<LiveSpeaker>? onTapSpeaker;

  /// Optional tap handler for the free co-host slots — the creator uses it to
  /// invite someone onto the stage.
  final VoidCallback? onTapEmptySlot;

  @override
  Widget build(BuildContext context) {
    // LayoutBuilder measures the actual stage panel, not the browser window.
    // Four cells fit on 320dp phones while wider rooms keep compact avatars.
    return LayoutBuilder(
      builder: (context, constraints) {
        final panelWidth = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        const horizontalPadding = AppSpacing.m;
        const gap = AppSpacing.s;
        final availableWidth = (panelWidth - horizontalPadding * 2).clamp(
          0.0,
          double.infinity,
        );
        final cellWidth = ((availableWidth - gap * 3) / 4)
            .clamp(48.0, 90.0)
            .toDouble();
        final avatarSize = (cellWidth - 6).clamp(42.0, 64.0).toDouble();
        // A centered stage is always four seats wide, even on desktop.
        // Without this bound Wrap places five to eight seats on one row.
        final gridWidth = cellWidth * 4 + gap * 3;

        // Build the grid cells: filled slots for speakers, empty for the rest.
        final cells = <Widget>[];
        for (var i = 0; i < maxSlots; i++) {
          if (i < speakers.length) {
            final callingNumber = speakers
                .take(i + 1)
                .where((speaker) => !speaker.isHost)
                .length;
            cells.add(
              SizedBox(
                width: cellWidth,
                child: _FilledSpeakerCell(
                  speaker: speakers[i],
                  callingNumber: callingNumber,
                  cellWidth: cellWidth,
                  avatarSize: avatarSize,
                  onTap: onTapSpeaker == null
                      ? null
                      : () => onTapSpeaker!(speakers[i]),
                ),
              ),
            );
          } else {
            final callingNumber =
                speakers.where((speaker) => !speaker.isHost).length +
                (i - speakers.length) +
                1;
            final slot = SizedBox(
              width: cellWidth,
              child: _EmptyCoHostCell(
                position: callingNumber,
                cellWidth: cellWidth,
                avatarSize: avatarSize,
              ),
            );
            cells.add(
              onTapEmptySlot == null
                  ? slot
                  : Semantics(
                      button: true,
                      label: 'Invite a co-host into slot ${i + 1}',
                      child: GestureDetector(
                        onTap: onTapEmptySlot,
                        behavior: HitTestBehavior.opaque,
                        child: slot,
                      ),
                    ),
            );
          }
        }

        return RepaintBoundary(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: horizontalPadding),
            child: Align(
              alignment: Alignment.topCenter,
              heightFactor: 1,
              child: SizedBox(
                width: gridWidth,
                child: Wrap(
                  spacing: gap,
                  runSpacing: AppSpacing.s,
                  alignment: WrapAlignment.center,
                  children: cells,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// A filled speaker cell: circular avatar with mic badge, name, and gift count.
class _FilledSpeakerCell extends StatelessWidget {
  const _FilledSpeakerCell({
    required this.speaker,
    required this.callingNumber,
    required this.cellWidth,
    required this.avatarSize,
    this.onTap,
  });

  final LiveSpeaker speaker;
  final int callingNumber;
  final double cellWidth;
  final double avatarSize;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final cell = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // ── Avatar with mic badge ────────────────────────────────
        SizedBox(
          width: avatarSize + 6,
          height: avatarSize + 6,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              // Circular avatar with border
              Container(
                width: avatarSize,
                height: avatarSize,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color:
                        speaker.speaking &&
                            !speaker.isMuted &&
                            !speaker.isForceMuted
                        ? const Color(0xFFE63946).withValues(alpha: 0.7)
                        : Colors.white.withValues(alpha: 0.12),
                    width: speaker.speaking ? 2.5 : 1,
                  ),
                ),
                child: Avatar(photoId: speaker.avatar, size: avatarSize),
              ),

              // ── Host badge (top-left) ───────────────────────────
              if (speaker.isHost)
                Positioned(
                  left: 0,
                  top: 0,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE63946),
                      borderRadius: BorderRadius.circular(AppRadius.xs),
                    ),
                    child: const Text(
                      'HOST',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: 8,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.4,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),

              // ── Mic state badge (bottom-right) ──────────────────
              Positioned(
                right: 0,
                bottom: 0,
                child: _MicBadge(
                  muted: speaker.isMuted || speaker.isForceMuted,
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 5),

        // ── Stage label with dark vignette for contrast ───────────
        Container(
          width: cellWidth,
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(AppRadius.xs),
          ),
          child: Text(
            speaker.isHost ? 'Host' : 'Calling #$callingNumber',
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

    if (onTap == null) return cell;
    return Semantics(
      button: true,
      label: '${speaker.name} — host controls',
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: cell,
      ),
    );
  }
}

/// An empty calling slot: gray circle with "+" icon and position label.
/// Includes a dark vignette behind the label for WCAG contrast against
/// busy background artwork.
class _EmptyCoHostCell extends StatelessWidget {
  const _EmptyCoHostCell({
    required this.position,
    required this.cellWidth,
    required this.avatarSize,
  });

  final int position;
  final double cellWidth;
  final double avatarSize;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // ── Empty slot circle with + icon ────────────────────────
        Container(
          width: avatarSize,
          height: avatarSize,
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

        // ── "Calling #N" label with dark vignette for contrast ───
        Container(
          width: cellWidth,
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(AppRadius.xs),
          ),
          child: Text(
            'Calling #$position',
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
            : const Color(0xFFE63946).withValues(alpha: 0.9),
        border: Border.all(color: AppColors.background, width: 1.5),
      ),
      child: Icon(
        muted ? Icons.mic_off_rounded : Icons.mic_rounded,
        size: 11,
        color: Colors.white,
      ),
    );
  }
}
