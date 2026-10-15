import 'package:flutter/material.dart';

import '../theme/app_borders.dart';
import '../theme/app_colors.dart';
import '../theme/app_shadows.dart';
import 'app_network_image.dart';

/// Mirrors the React `Avatar` (`src/App.tsx`): a circular network photo with
/// an optional eco ring (`2.5px #00C896` + `0 0 0 3px rgba(0,200,150,0.2)`).
class Avatar extends StatelessWidget {
  const Avatar({
    super.key,
    required this.photoId,
    this.size = 44,
    this.ring = false,
    this.cacheBuster,
  });

  final String photoId;
  final double size;
  final bool ring;
  final String? cacheBuster;

  @override
  Widget build(BuildContext context) {
    final resolved = _resolveUrl();
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: ring
            ? Border.all(color: AppColors.eco, width: AppBorders.avatarRing)
            : null,
        boxShadow: ring ? AppShadows.avatarRing : null,
      ),
      child: resolved.isEmpty
          ? _FallbackIcon(size: size)
          : AppNetworkImage(url: resolved, cacheBuster: cacheBuster),
    );
  }

  /// Real avatar URLs (Supabase Storage objects, OAuth `picture` values,
  /// full http(s) links) pass through untouched; bare Unsplash ids are
  /// expanded to the standard photo URL.  Empty / blank photoIds return
  /// an empty string so the caller can show a placeholder icon.
  String _resolveUrl() {
    if (photoId.isEmpty) return '';
    if (photoId.startsWith('http://') || photoId.startsWith('https://')) {
      return photoId;
    }
    return 'https://images.unsplash.com/photo-$photoId'
        '?w=${(size * 2).round()}&h=${(size * 2).round()}'
        '&fit=crop&crop=face&auto=format';
  }
}

class _FallbackIcon extends StatelessWidget {
  const _FallbackIcon({required this.size});
  final double size;
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        color: AppColors.surfaceSubtle,
        child: Icon(Icons.person, size: size * 0.55, color: Colors.white38),
      );
}
