import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Shared, scalable brand artwork for every EcoCast share destination.
///
/// The SVG assets are bundled locally; no network fetch or raster fallback is
/// required. Labels belong to the parent share action for accessibility.
class ShareDestinationIcon extends StatelessWidget {
  const ShareDestinationIcon({
    super.key,
    required this.assetPath,
    required this.brandColor,
    this.size = 44,
    this.glyphSize = 23,
  });

  final String assetPath;
  final Color brandColor;
  final double size;
  final double glyphSize;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: brandColor,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white.withValues(alpha: 0.13)),
      ),
      alignment: Alignment.center,
      child: SvgPicture.asset(
        assetPath,
        width: glyphSize,
        height: glyphSize,
        fit: BoxFit.contain,
        colorFilter: const ColorFilter.mode(Colors.white, BlendMode.srcIn),
        semanticsLabel: null,
        excludeFromSemantics: true,
      ),
    );
  }
}
