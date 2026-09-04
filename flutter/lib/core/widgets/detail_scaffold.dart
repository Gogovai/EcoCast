import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../theme/app_colors.dart';
import '../theme/app_typography.dart';

/// Standard scaffold for pushed detail screens (podcast, player,
/// notifications, wallet, settings, dashboard).
///
/// Gives non-tab pages the "appropriate back navigation": a transparent app
/// bar with a back button that pops the current route (works for the Android
/// system back button and the browser back button alike). Mirrors the back
/// button styling already used by the auth pages.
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
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded, color: textColor),
          onPressed: () => context.pop(),
          tooltip: 'Back',
        ),
        title: Text(
          title,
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
