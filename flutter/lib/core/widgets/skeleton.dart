import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';

/// A single pulsing skeleton block — the building block for all
/// skeleton loading placeholders across the app.
///
/// Matches the app's dark theme: white@8% base pulsing to white@14%
/// on a 900 ms cycle, with configurable radius.
class SkeletonBlock extends StatefulWidget {
  const SkeletonBlock({
    super.key,
    this.width,
    this.height = 16,
    this.radius = AppRadius.xs,
  });

  final double? width;
  final double height;
  final double radius;

  @override
  State<SkeletonBlock> createState() => _SkeletonBlockState();
}

class _SkeletonBlockState extends State<SkeletonBlock>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final base = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : Colors.black.withValues(alpha: 0.06);
    final highlight = isDark
        ? Colors.white.withValues(alpha: 0.14)
        : Colors.black.withValues(alpha: 0.10);

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            color: Color.lerp(base, highlight, _controller.value),
            borderRadius: BorderRadius.circular(widget.radius),
          ),
        );
      },
    );
  }
}

/// A pulsing skeleton circle — for avatars.
class SkeletonCircle extends StatelessWidget {
  const SkeletonCircle({super.key, this.size = 48});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SkeletonBlock(
      width: size,
      height: size,
      radius: 999,
    );
  }
}

/// A list-row skeleton: avatar circle + two text bars.
/// Replaces spinners on list-loading screens (profile, search, followers).
class SkeletonListRow extends StatelessWidget {
  const SkeletonListRow({
    super.key,
    this.avatarSize = 48,
    this.padding = const EdgeInsets.symmetric(vertical: 10),
  });

  final double avatarSize;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Row(
        children: [
          SkeletonCircle(size: avatarSize),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonBlock(width: 140, height: 14, radius: AppRadius.xs),
                const SizedBox(height: 6),
                SkeletonBlock(width: 200, height: 12, radius: AppRadius.xs),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A card skeleton: cover block + title bar + meta bar.
/// Replaces spinners on discovery/home screens.
class SkeletonCard extends StatelessWidget {
  const SkeletonCard({
    super.key,
    this.width = 160,
    this.height = 200,
    this.showCover = true,
  });

  final double width;
  final double height;
  final bool showCover;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.s),
      ),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (showCover) ...[
            Expanded(
              child: SkeletonBlock(
                width: double.infinity,
                height: double.infinity,
                radius: AppRadius.xs,
              ),
            ),
            const SizedBox(height: 8),
          ],
          SkeletonBlock(width: 80, height: 10, radius: AppRadius.xs),
          const SizedBox(height: 6),
          SkeletonBlock(width: width - 40, height: 14, radius: AppRadius.xs),
          const SizedBox(height: 6),
          SkeletonBlock(width: 100, height: 10, radius: AppRadius.xs),
        ],
      ),
    );
  }
}

/// A full-page skeleton scaffold — header block + content rows.
/// Replaces centered spinners on full-page loads.
class SkeletonPage extends StatelessWidget {
  const SkeletonPage({super.key, this.rows = 5});

  final int rows;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      itemCount: rows,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (_, _) => const SkeletonListRow(),
    );
  }
}

/// A horizontal row of skeleton cards — for discovery rails.
class SkeletonCardRow extends StatelessWidget {
  const SkeletonCardRow({super.key, this.count = 4, this.cardWidth = 160, this.cardHeight = 200});

  final int count;
  final double cardWidth;
  final double cardHeight;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: cardHeight + 20,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: count,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (_, _) => SkeletonCard(
          width: cardWidth,
          height: cardHeight,
        ),
      ),
    );
  }
}

/// A compact placeholder for controls waiting on an asynchronous action.
class SkeletonBusy extends StatelessWidget {
  const SkeletonBusy({super.key, this.label = 'Loading'});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      child: const Center(child: SkeletonBlock(width: 36, height: 8)),
    );
  }
}
