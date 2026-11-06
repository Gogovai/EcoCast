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
    final isInstagram = assetPath.endsWith('/share_instagram.svg');
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: isInstagram ? null : brandColor,
        gradient: isInstagram
            ? const LinearGradient(
                begin: Alignment.bottomLeft,
                end: Alignment.topRight,
                colors: [
                  Color(0xFFFFDC80),
                  Color(0xFFFCAF45),
                  Color(0xFFFD1D1D),
                  Color(0xFFC13584),
                  Color(0xFF833AB4),
                  Color(0xFF405DE6),
                ],
              )
            : null,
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
