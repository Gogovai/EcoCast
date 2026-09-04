import 'package:flutter/material.dart';

import '../icons/icon_sizes.dart';
import '../theme/app_blur.dart';
import '../theme/app_glass.dart';
import '../theme/app_radius.dart';
import 'glass_container.dart';

/// Frosted circular-square icon button for use over imagery (cover heroes).
///
/// Mirrors the React `rgba(0,0,0,0.4)` overlay chips, upgraded with the app's
/// glass blur recipe so it reads as a true glass control in both themes.
class GlassIconButton extends StatelessWidget {
  const GlassIconButton({
    super.key,
    required this.icon,
    required this.onTap,
    required this.semanticsLabel,
    this.size = 40,
    this.iconColor = Colors.white,
    this.tooltipMessage,
  });

  final IconData icon;
  final VoidCallback onTap;

  /// Screen-reader label (required — icon buttons must have accessible names).
  final String semanticsLabel;

  /// Box size (the icon renders at the nav size inside).
  final double size;
  final Color iconColor;

  /// Optional tooltip for long-press / hover on desktop.
  final String? tooltipMessage;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: semanticsLabel,
      button: true,
      child: GestureDetector(
        onTap: onTap,
        child: Tooltip(
          message: tooltipMessage ?? semanticsLabel,
          triggerMode: TooltipTriggerMode.longPress,
          child: GlassContainer(
            spec: const GlassSpec(
              background: Color(0x59000000), // rgba(0,0,0,0.35)
              blurSigma: AppBlur.glass,
              saturation: AppBlur.saturationGlass,
              borderColor: Color(0x2EFFFFFF), // rgba(255,255,255,0.18)
            ),
            borderRadius: BorderRadius.circular(AppRadius.control),
            child: SizedBox(
              width: size,
              height: size,
              child: Icon(icon, color: iconColor, size: AppIconSizes.nav),
            ),
          ),
        ),
      ),
    );
  }
}
