import 'package:ecocast/features/live/widgets/live_identity.dart';
import 'package:flutter/material.dart';

import '../../../core/animations/app_animations.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/app_network_image.dart';
import '../live_discovery_data.dart';
import 'live_hud_widgets.dart' show formatCompact;

/// FortifyCast-style discovery cards: large square artwork, floating LIVE and
/// category pills, then a dark bordered information panel. The same treatment
/// is used in horizontal rails and grids so every live room feels consistent.
const Color _cardSurface = Color(0xFF191B24);
const Color _cardBorder = Color(0xFF353744);
const Color _liveRed = Color(0xFFE73342);
const Color _purple = Color(0xFF9B68F4);

class LiveRoomCardMetrics {
  static const double width = 216;
  static const double border = 1.2;

  static double metadataHeight(BuildContext context) =>
      136 *
      (MediaQuery.textScalerOf(context).scale(11) / 11).clamp(
        1.0,
        double.infinity,
      );

  static double height(BuildContext context, double cardWidth) =>
      cardWidth + metadataHeight(context) + 2 * border;
  static const double radius = 18;
  static const double padding = 12;
}

class LiveRoomCard extends StatefulWidget {
  const LiveRoomCard({
    super.key,
    required this.room,
    required this.onTap,
    this.width = LiveRoomCardMetrics.width,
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
    final radius = BorderRadius.circular(LiveRoomCardMetrics.radius);
    final artHeight = widget.width;
    return Semantics(
      button: true,
      label:
          '${room.title}, live in ${room.category}, hosted by ${room.host.name}',
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) {
          setState(() => _pressed = false);
          widget.onTap();
        },
        onTapCancel: () => setState(() => _pressed = false),
        child: AnimatedScale(
          scale: _pressed ? 0.985 : 1,
          duration: AppAnimations.press,
          child: SizedBox(
            width: widget.width,
            child: Container(
              decoration: BoxDecoration(
                color: _cardSurface,
                borderRadius: radius,
                border: Border.all(
                  color: room.isTrending
                      ? _liveRed.withValues(alpha: .55)
                      : _cardBorder,
                  width: LiveRoomCardMetrics.border,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: widget.width,
                    height: artHeight,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (room.coverUrl?.isNotEmpty == true)
                          AppNetworkImage(
                            url: room.coverUrl!,
                            fit: BoxFit.cover,
                          )
                        else
                          _ArtworkFallback(title: room.title),
                        const DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              stops: [0, .52, 1],
                              colors: [
                                Color(0x22000000),
                                Colors.transparent,
                                Color(0x99000000),
                              ],
                            ),
                          ),
                        ),
                        Positioned(
                          top: 12,
                          left: 12,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: _liveRed,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.graphic_eq_rounded,
                                  size: 13,
                                  color: Colors.white,
                                ),
                                SizedBox(width: 4),
                                Text(
                                  'LIVE',
                                  style: TextStyle(
                                    fontSize: 11,
                                    letterSpacing: .9,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        Positioned(
                          left: 12,
                          bottom: 12,
                          child: Container(
                            constraints: BoxConstraints(
                              maxWidth: widget.width - 24,
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xE6101117),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: .12),
                              ),
                              borderRadius: BorderRadius.circular(7),
                            ),
                            child: Text(
                              room.category.toUpperCase(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                letterSpacing: .8,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                        if (room.isTrending &&
                            widget.width >= 200 &&
                            MediaQuery.textScalerOf(context).scale(11) <= 13)
                          Positioned(
                            top: 12,
                            right: 12,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xD92B2D35),
                                borderRadius: BorderRadius.circular(18),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.local_fire_department_rounded,
                                    color: Color(0xFFFFA34D),
                                    size: 15,
                                  ),
                                  SizedBox(width: 3),
                                  Text(
                                    'Trending',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  SizedBox(
                    height: LiveRoomCardMetrics.metadataHeight(context),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 14, 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.start,
                        children: [
                          Text(
                            room.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: AppTypography.fontFamily,
                              fontSize: 16,
                              height: 1.15,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFFF5F5F8),
                            ),
                          ),
                          if (room.description.trim().isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              room.description.trim(),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                height: 1.25,
                                color: Color(0xFFB0B5C4),
                              ),
                            ),
                          ],
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Expanded(
                                child: LiveIdentity(
                                  room.host.userId,
                                  Text(
                                    room.host.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFF9298AA),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 5),
                          Row(
                            children: [
                              const Icon(
                                Icons.people_alt_outlined,
                                size: 14,
                                color: Color(0xFF858B9D),
                              ),
                              const SizedBox(width: 5),
                              Text(
                                formatCompact(room.listeners),
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Color(0xFF858B9D),
                                ),
                              ),
                              const Spacer(),
                              const Icon(
                                Icons.schedule_rounded,
                                size: 14,
                                color: Color(0xFF858B9D),
                              ),
                              const SizedBox(width: 5),
                              Text(
                                room.duration,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Color(0xFF858B9D),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class LiveRoomGridCard extends StatelessWidget {
  const LiveRoomGridCard({super.key, required this.room, required this.onTap});

  final DiscoveryRoom room;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) =>
          LiveRoomCard(room: room, onTap: onTap, width: constraints.maxWidth),
    );
  }
}

class _ArtworkFallback extends StatelessWidget {
  const _ArtworkFallback({required this.title});
  final String title;

  @override
  Widget build(BuildContext context) => Container(
    color: const Color(0xFF282A35),
    alignment: Alignment.center,
    padding: const EdgeInsets.all(20),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(
          Icons.graphic_eq_rounded,
          size: 42,
          color: _purple.withValues(alpha: .9),
        ),
        const SizedBox(height: 12),
        Flexible(
          child: Text(
            title,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    ),
  );
}
