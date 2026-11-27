import 'dart:math' as math;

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
///
/// Pass [cacheBuster] to force a cache refresh (e.g. after avatar update).
/// A timestamp or version string will be appended as `?v=<cacheBuster>`.
class AppNetworkImage extends StatelessWidget {
  const AppNetworkImage({
    super.key,
    required this.url,
    this.fit = BoxFit.cover,
    this.cacheBuster,
  });

  final String url;
  final BoxFit fit;
  final String? cacheBuster;

  String get _effectiveUrl {
    if (cacheBuster == null || cacheBuster!.isEmpty) return url;
    final uri = Uri.parse(url);
    return uri
        .replace(queryParameters: {...uri.queryParameters, 'v': cacheBuster})
        .toString();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cacheWidth =
            constraints.hasBoundedWidth && constraints.maxWidth > 0
            ? math.max(
                1,
                (constraints.maxWidth * MediaQuery.devicePixelRatioOf(context))
                    .round(),
              )
            : null;

        return Image.network(
          _effectiveUrl,
          fit: fit,
          gaplessPlayback: true,
          cacheWidth: cacheWidth,
          loadingBuilder: (context, child, progress) {
            if (progress == null) return child;
            return const _ImagePlaceholder();
          },
          errorBuilder: (context, error, stackTrace) => ColoredBox(
            color: AppColors.imagePlaceholder,
            child: const Center(child: _PlaceholderIcon()),
          ),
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
  late final Animation<double> _opacity = _pulse.drive(
    Tween<double>(
      begin: 0.35,
      end: 0.75,
    ).chain(CurveTween(curve: Curves.easeInOut)),
  );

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
          opacity: _opacity,
          child: const _PlaceholderIcon(),
        ),
      ),
    );
  }
}

class _PlaceholderIcon extends StatelessWidget {
  const _PlaceholderIcon();

  @override
  Widget build(BuildContext context) => Icon(
    Icons.graphic_eq_rounded,
    color: Colors.white.withValues(alpha: 0.5),
    size: 28,
  );
}
