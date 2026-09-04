import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/animations/app_animations.dart';
import '../../../core/icons/icon_sizes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_shadows.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/app_network_image.dart';
import '../home_data.dart';

/// Mirrors the React hero carousel (`src/App.tsx` `HomeScreen`):
/// - 220px-tall rounded stage with all hero items stacked
/// - 0.7s opacity cross-fade between items
/// - auto-advance every 4.2s (React `setInterval`)
/// - badge, title/subtitle, and a play (or mic) button per item
/// - animated pill dots (`dotsSpring`, active dot stretches to 20px)
class HeroCarousel extends StatefulWidget {
  const HeroCarousel({super.key, required this.items, required this.onPlay});

  final List<HeroItem> items;

  /// Called with the tapped item index (LIVE items open the live screen).
  final ValueChanged<int> onPlay;

  @override
  State<HeroCarousel> createState() => _HeroCarouselState();
}

class _HeroCarouselState extends State<HeroCarousel> {
  Timer? _timer;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(AppAnimations.carouselInterval, (_) {
      if (!mounted || widget.items.isEmpty) return;
      // Skip auto-advance while this tab is hidden — go_router disables
      // TickerMode for inactive shell branches, so no off-screen rebuilds.
      if (!TickerMode.valuesOf(context).enabled) return;
      setState(() => _index = (_index + 1) % widget.items.length);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // RepaintBoundary keeps the cross-fade (and its two image layers)
    // contained to the stage instead of leaking onto the page's layer.
    return RepaintBoundary(
      child: ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.xxl),
      child: SizedBox(
        height: 220,
        child: Stack(
          fit: StackFit.expand,
          children: [
            for (var i = 0; i < widget.items.length; i++)
              AnimatedOpacity(
                opacity: i == _index ? 1 : 0,
                duration: AppAnimations.carouselFade,
                curve: Curves.ease,
                child: _HeroCard(
                  item: widget.items[i],
                  isLive: widget.items[i].badge == 'LIVE',
                  onPlay: () => widget.onPlay(i),
                ),
              ),
            // ── Dots ─────────────────────────────────────────────
            Positioned(
              left: 0,
              right: 0,
              bottom: AppSpacing.mPlus,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < widget.items.length; i++) ...[
                    if (i > 0) const SizedBox(width: 6),
                    AnimatedContainer(
                      duration: AppAnimations.dotsSpring,
                      curve: AppAnimations.springOut,
                      width: i == _index ? 20 : 5,
                      height: 5,
                      decoration: BoxDecoration(
                        color: i == _index
                            ? Colors.white
                            : Colors.white.withValues(alpha: 0.4),
                        borderRadius: BorderRadius.circular(AppRadius.dot),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({
    required this.item,
    required this.isLive,
    required this.onPlay,
  });

  final HeroItem item;
  final bool isLive;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        // ── Image ───────────────────────────────────────────────
        AppNetworkImage(
          url:
              'https://images.unsplash.com/photo-${item.cover}?w=800&h=440&fit=crop&auto=format',
        ),
        // ── Gradient overlay (hero tint) ────────────────────────
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [item.gradientFrom, item.gradientTo],
            ),
          ),
        ),
        // ── Badge ───────────────────────────────────────────────
        Positioned(
          top: AppSpacing.mPlus,
          left: AppSpacing.mPlus,
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sPlus,
              vertical: AppSpacing.xs,
            ),
            decoration: BoxDecoration(
              color: item.badgeColor,
              borderRadius: BorderRadius.circular(AppRadius.s),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (isLive) ...[
                  Container(
                    width: 6,
                    height: 6,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 5),
                ],
                Text(
                  item.badge,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.micro,
                    fontWeight: FontWeight.w700,
                    letterSpacing: AppTypography.trackingWide,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ),
        // ── Title + subtitle + play ─────────────────────────────
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        item.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: AppTypography.titleS,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.5,
                          color: Colors.white,
                          shadows: const [
                            Shadow(
                              color: Color(0x80000000),
                              blurRadius: 8,
                              offset: Offset(0, 2),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        item.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: AppTypography.meta,
                          fontWeight: FontWeight.w500,
                          color: AppColors.onImageSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.m),
                // ── Play / mic button ────────────────────────────
                GestureDetector(
                  onTap: onPlay,
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isLive ? AppColors.coral : AppColors.accent,
                      boxShadow: AppShadows.heroPlay(
                        isLive ? AppColors.coral : AppColors.accent,
                      ),
                    ),
                    child: Icon(
                      isLive ? Icons.mic_rounded : Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: isLive ? AppIconSizes.nav : 18,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
