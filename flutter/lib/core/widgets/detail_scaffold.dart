import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../router/app_routes.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import 'ecocast_icon.dart';

/// Standard scaffold for pushed detail screens.
///
/// Keeps title hierarchy and navigation controls consistent across podcast,
/// player, notifications, wallet, settings and creator surfaces.
class DetailScaffold extends StatelessWidget {
  const DetailScaffold({super.key, required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final textColor = AppColors.textPrimary;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: Padding(
          padding: const EdgeInsets.only(left: 8),
          child: IconButton(
            icon: EcoCastIcon(
              EcoCastIconType.back,
              size: 21,
              color: textColor,
            ),
            // Deep links can open a detail route without a previous page.
            // Never leave the back control throwing on an empty stack.
            onPressed: () {
              if (context.canPop()) {
                context.pop();
              } else {
                context.go(AppRoutes.home);
              }
            },
            tooltip: 'Back',
          ),
        ),
        titleSpacing: 4,
        title: Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.titleS,
            fontWeight: FontWeight.w800,
            letterSpacing: AppTypography.trackingTightSmall,
            color: textColor,
          ),
        ),
      ),
      body: child,
    );
  }
}
