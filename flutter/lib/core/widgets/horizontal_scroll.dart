import 'package:flutter/material.dart';

import '../theme/app_spacing.dart';

/// Mirrors the React `HorizontalScroll` (`src/App.tsx`): a horizontal
/// overflow scroll with 20px side padding and a 14px gap between children.
class HorizontalScroll extends StatelessWidget {
  const HorizontalScroll({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
      child: Row(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const SizedBox(width: AppSpacing.mPlus),
            children[i],
          ],
        ],
      ),
    );
  }
}
