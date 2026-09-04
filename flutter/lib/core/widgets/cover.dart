import 'package:flutter/material.dart';

import '../theme/app_radius.dart';
import 'app_network_image.dart';

/// Mirrors the React `Cover` (`src/App.tsx`): a rounded square network image
/// tile with the `#1a1a2e` placeholder background.
class Cover extends StatelessWidget {
  const Cover({
    super.key,
    required this.photoId,
    required this.size,
    this.radius = AppRadius.m,
  });

  final String photoId;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: SizedBox(
          width: size,
          height: size,
          child: AppNetworkImage(url: _resolveUrl()),
        ),
      ),
    );
  }

  /// Real cover URLs (Supabase Storage objects, full http(s) links) pass
  /// through untouched; bare Unsplash ids are expanded to the photo URL.
  String _resolveUrl() {
    if (photoId.startsWith('http://') || photoId.startsWith('https://')) {
      return photoId;
    }
    return 'https://images.unsplash.com/photo-$photoId'
        '?w=${(size * 2).round()}&h=${(size * 2).round()}'
        '&fit=crop&auto=format';
  }
}
