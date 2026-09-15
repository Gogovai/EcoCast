import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../../../core/animations/app_animations.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_glass.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/avatar.dart';
import '../../../core/widgets/glass_container.dart';
import '../../../core/widgets/live_badge.dart';
import '../../../core/widgets/platform_icon.dart';
import '../live_discovery_data.dart';
import 'live_room_hud.dart' show formatCompact;

// ═══════════════════════════════════════════════════════════════════
// Premium glass room card — the building block for discovery sections.
//
// Displays: host avatar, verified badge, title, category, listeners,
// live duration, animated LIVE badge. Two variants:
//   • [LiveRoomCard] — horizontal scroll card (compact)
//   • [LiveRoomGridCard] — grid card (taller, more info)
// ═══════════════════════════════════════════════════════════════════

/// Glass spec for the room card (live dark theme).
const GlassSpec _cardGlass = GlassSpec(
  background: Color(0x18FFFFFF),
  blurSigma: 16,
  saturation: 1.6,
  borderColor: Color(0x1AFFFFFF),
);

/// Gold-tinted glass spec for trending cards.
const GlassSpec _trendingGlass = GlassSpec(
  background: Color(0x1FFFC400),
  blurSigma: 16,
  saturation: 1.8,
  borderColor: Color(0x2AFFC400),
);

/// Compact horizontal-scroll room card.
class LiveRoomCard extends StatefulWidget {
  const LiveRoomCard({
    super.key,
    required this.room,
    required this.onTap,
    this.width = 180,
  });

  final DiscoveryRoom room;
  final VoidCallback onTap;
  final double width;

  @override
  State<LiveRoomCard> createState() => _LiveRoomCardState();
}

class _LiveRoomCardState extends State<LiveRoomCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final room = widget.room;
    final glass = room.isTrending ? _trendingGlass : _cardGlass;

    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap();
      },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? 0.96 : 1.0,
        duration: AppAnimations.press,
        child: GlassContainer(
          spec: glass,
          borderRadius: BorderRadius.circular(AppRadius.l),
          padding: const EdgeInsets.all(AppSpacing.m),
          child: SizedBox(
            width: widget.width,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (room.coverUrl?.isNotEmpty == true) ...[
                  _RoomCover(url: room.coverUrl!),
                  const SizedBox(height: AppSpacing.s),
                ],
                // ── Top row: avatar + LIVE badge ───────────────
                _buildHeader(room),
                const SizedBox(height: AppSpacing.s),
                // ── Title ──────────────────────────────────────
                Text(
                  room.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.body,
                    fontWeight: FontWeight.w700,
                    color: AppColors.onImage,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                // ── Host name ──────────────────────────────────
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        room.host.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: AppTypography.caption,
                          fontWeight: FontWeight.w500,
                          color: AppColors.onImageSecondary,
                        ),
                      ),
                    ),
                    if (room.isVerified) ...[
                      const SizedBox(width: 3),
                      const Icon(
                        Icons.verified_rounded,
                        size: 12,
                        color: AppColors.eco,
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: AppSpacing.s),
                // ── Meta row: listeners + duration + category ──
                _buildMetaRow(room),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(DiscoveryRoom room) {
    return Row(
      children: [
        // ── Host avatar with gold ring ──────────────────────
        Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: AppColors.eco,
                  width: 1.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.eco.withValues(alpha: 0x20 / 255),
                    spreadRadius: 2,
                  ),
                ],
              ),
              child: Avatar(photoId: room.host.avatar, size: 36),
            ),
            // ── Mic badge ────────────────────────────────────
            Positioned(
              right: -2,
              bottom: -2,
              child: Container(
                width: 14,
                height: 14,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.eco,
                ),
                child: const Icon(
                  Icons.mic_rounded,
                  color: Colors.white,
                  size: 8,
                ),
              ),
            ),
          ],
        ),
        const Spacer(),
        // ── LIVE badge ───────────────────────────────────────
        const LiveBadge(),
      ],
    );
  }

  Widget _buildMetaRow(DiscoveryRoom room) {
    return Row(
      children: [
        // ── Listeners ────────────────────────────────────────
        PlatformIcon(
          icon: const AppIcon(
            Icons.people_outline_rounded,
            cupertino: CupertinoIcons.person_2,
          ),
          size: 11,
          color: AppColors.onImageTertiary,
        ),
        const SizedBox(width: 3),
        Flexible(
          child: Text(
            formatCompact(room.listeners),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.micro,
              fontWeight: FontWeight.w600,
              color: AppColors.onImageTertiary,
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.s),
        // ── Duration ─────────────────────────────────────────
        Icon(
          Icons.schedule_rounded,
          size: 11,
          color: AppColors.onImageTertiary,
        ),
        const SizedBox(width: 3),
        Flexible(
          child: Text(
            room.duration,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.micro,
              fontWeight: FontWeight.w600,
              color: AppColors.onImageTertiary,
            ),
          ),
        ),
        const Spacer(),
        // ── Category chip ────────────────────────────────────
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: 6,
            vertical: 2,
          ),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(AppRadius.xs),
          ),
          child: Text(
            room.category,
            style: const TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: 9,
              fontWeight: FontWeight.w600,
              color: AppColors.onImageSecondary,
            ),
          ),
        ),
      ],
    );
  }
}

/// Grid room card — taller variant for 2-column grids.
class LiveRoomGridCard extends StatefulWidget {
  const LiveRoomGridCard({
    super.key,
    required this.room,
    required this.onTap,
  });

  final DiscoveryRoom room;
  final VoidCallback onTap;

  @override
  State<LiveRoomGridCard> createState() => _LiveRoomGridCardState();
}

class _LiveRoomGridCardState extends State<LiveRoomGridCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final room = widget.room;
    final glass = room.isTrending ? _trendingGlass : _cardGlass;

    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap();
      },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? 0.96 : 1.0,
        duration: AppAnimations.press,
        child: GlassContainer(
          spec: glass,
          borderRadius: BorderRadius.circular(AppRadius.l),
          padding: const EdgeInsets.all(AppSpacing.m),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (room.coverUrl?.isNotEmpty == true) ...[
                _RoomCover(url: room.coverUrl!),
                const SizedBox(height: AppSpacing.s),
              ],
              // ── Header: avatar + LIVE ───────────────────────
              Row(
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppColors.eco,
                            width: 1.5,
                          ),
                        ),
                        child: Avatar(photoId: room.host.avatar, size: 40),
                      ),
                      Positioned(
                        right: -2,
                        bottom: -2,
                        child: Container(
                          width: 16,
                          height: 16,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: AppColors.eco,
                          ),
                          child: const Icon(
                            Icons.mic_rounded,
                            color: Colors.white,
                            size: 9,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const Spacer(),
                  const LiveBadge(),
                ],
              ),
              const SizedBox(height: AppSpacing.s),
              // ── Title ──────────────────────────────────────
              Text(
                room.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.body,
                  fontWeight: FontWeight.w700,
                  color: AppColors.onImage,
                  height: 1.3,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              // ── Host + verified ────────────────────────────
              Row(
                children: [
                  Flexible(
                    child: Text(
                      room.host.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.caption,
                        fontWeight: FontWeight.w500,
                        color: AppColors.onImageSecondary,
                      ),
                    ),
                  ),
                  if (room.isVerified) ...[
                    const SizedBox(width: 3),
                    const Icon(
                      Icons.verified_rounded,
                      size: 12,
                      color: AppColors.eco,
                    ),
                  ],
                ],
              ),
              const SizedBox(height: AppSpacing.s),
              // ── Category chip ──────────────────────────────
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: AppColors.eco.withValues(alpha: 0x15 / 255),
                  borderRadius: BorderRadius.circular(AppRadius.xs),
                ),
                child: Text(
                  room.category,
                  style: const TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.micro,
                    fontWeight: FontWeight.w600,
                    color: AppColors.eco,
                  ),
                ),
              ),
              const Spacer(),
              // ── Meta: listeners + duration ─────────────────
              Row(
                children: [
                  PlatformIcon(
                    icon: const AppIcon(
                      Icons.people_outline_rounded,
                      cupertino: CupertinoIcons.person_2,
                    ),
                    size: 11,
                    color: AppColors.onImageTertiary,
                  ),
                  const SizedBox(width: 3),
                  Text(
                    formatCompact(room.listeners),
                    style: const TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.micro,
                      fontWeight: FontWeight.w600,
                      color: AppColors.onImageTertiary,
                    ),
                  ),
                  const Spacer(),
                  Icon(
                    Icons.schedule_rounded,
                    size: 11,
                    color: AppColors.onImageTertiary,
                  ),
                  const SizedBox(width: 3),
                  Text(
                    room.duration,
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
          ),
        ),
      ),
    );
  }
}

class _RoomCover extends StatelessWidget {
  const _RoomCover({required this.url});

  final String url;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.m),
      child: AspectRatio(
        aspectRatio: 16 / 7,
        child: Image.network(
          url,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => ColoredBox(
            color: AppColors.surfaceSubtle,
            child: Center(
              child: Icon(Icons.image_not_supported_outlined,
                  color: AppColors.textTertiary),
            ),
          ),
        ),
      ),
    );
  }
}
