import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Network image with the React placeholder color (`#1a1a2e`) while loading
/// and a graceful fallback when the request fails (offline, or in widget
/// tests where HTTP is blocked).
///
/// The placeholder breathes gently while loading so imagery feels alive
/// instead of frozen.
///
/// Decode optimization: the image is decoded at the widget's laid-out size
/// × device-pixel-ratio ([Image.cacheWidth]) instead of the full source
/// resolution, which cuts decode time and memory while scrolling lists of
/// covers/avatars on mid-range devices. Flutter's global [ImageCache] keeps
/// decoded frames in memory, so revisiting the same URL is a cache hit.
class AppNetworkImage extends StatelessWidget {
  const AppNetworkImage({super.key, required this.url, this.fit = BoxFit.cover});

  final String url;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // Only downsample when the layout gives a positive bounded width
        // (fixed-size tiles, hero fills). Unbounded contexts (e.g. inside a
        // horizontal Row) and zero-size tiles fall back to the natural
        // source resolution (ResizeImage also asserts cacheWidth > 0).
        final cacheWidth = constraints.hasBoundedWidth &&
                constraints.maxWidth > 0
            ? (constraints.maxWidth * MediaQuery.devicePixelRatioOf(context))
                .round()
            : null;

        return Image.network(
          url,
          fit: fit,
          gaplessPlayback: true,
          cacheWidth: cacheWidth,
          loadingBuilder: (context, child, progress) {
            if (progress == null) return child;
            return const _ImagePlaceholder();
          },
          errorBuilder: (context, error, stackTrace) => const _ImagePlaceholder(),
        );
      },
    );
  }
}

class _ImagePlaceholder extends StatefulWidget {
  const _ImagePlaceholder();

  @override
  State<_ImagePlaceholder> createState() => _ImagePlaceholderState();
}

class _ImagePlaceholderState extends State<_ImagePlaceholder>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppColors.imagePlaceholder,
      child: Center(
        child: FadeTransition(
          opacity: Tween<double>(begin: 0.35, end: 0.75).animate(
            CurvedAnimation(parent: _pulse, curve: Curves.easeInOut),
          ),
          child: Icon(
            Icons.graphic_eq_rounded,
            color: Colors.white.withValues(alpha: 0.5),
            size: 28,
          ),
        ),
      ),
    );
  }
}
