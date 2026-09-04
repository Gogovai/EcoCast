import 'package:flutter/material.dart';

/// A single app icon as a platform pair: a Material Symbols glyph plus an
/// optional Cupertino/SF-style equivalent.
///
/// Replaces the emoji glyphs that used to stand in for UI icons across the
/// app. Data models carry an [AppIcon] and screens render it through
/// [PlatformIcon], which picks the Cupertino glyph on iOS/macOS and the
/// Material glyph everywhere else (Android, web, desktop).
class AppIcon {
  const AppIcon(this.material, {this.cupertino});

  /// Material Symbols glyph (Android / web / desktop).
  final IconData material;

  /// SF-symbols-style Cupertino glyph; falls back to [material] on Apple
  /// platforms when the symbol has no clean SF equivalent.
  final IconData? cupertino;
}

/// Renders an [AppIcon] with the platform-appropriate glyph.
class PlatformIcon extends StatelessWidget {
  const PlatformIcon({
    super.key,
    required this.icon,
    this.size,
    this.color,
  });

  final AppIcon icon;
  final double? size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final platform = Theme.of(context).platform;
    final isApple =
        platform == TargetPlatform.iOS || platform == TargetPlatform.macOS;
    final glyph = isApple && icon.cupertino != null ? icon.cupertino! : icon.material;

    return Icon(glyph, size: size, color: color);
  }
}
