import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Shared EcoCast surface primitives. The visual language is intentionally
/// content-first: restrained borders, shallow hierarchy and strong artwork.
class GlassPanel extends StatelessWidget {
  const GlassPanel({super.key, required this.child, this.padding, this.radius = 16, this.borderColor, this.backgroundColor, this.margin});
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final double radius;
  final Color? borderColor;
  final Color? backgroundColor;
  final EdgeInsetsGeometry? margin;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: backgroundColor ?? AppColors.surface,
        borderRadius: BorderRadius.circular(radius),
        border: borderColor == null ? null : Border.all(color: borderColor!),
        boxShadow: AppColors.isLight
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 12,
                  offset: const Offset(0, 2),
                ),
              ]
            : null,
      ),
      child: child,
    );
  }
}

class GlassIconButton extends StatelessWidget {
  const GlassIconButton({super.key, required this.icon, this.onTap, this.size = 40, this.iconSize = 20, this.color, this.backgroundColor, this.radius, this.tooltip});
  final IconData icon;
  final VoidCallback? onTap;
  final double size;
  final double iconSize;
  final Color? color;
  final Color? backgroundColor;
  final double? radius;
  final String? tooltip;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: tooltip,
    child: Material(
      color: backgroundColor ?? AppColors.surfaceSubtle,
      borderRadius: BorderRadius.circular(radius ?? size / 2),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(radius ?? size / 2),
        child: SizedBox(width: size, height: size, child: Icon(icon, size: iconSize, color: color ?? AppColors.textSecondary)),
      ),
    ),
  );
}

class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.title, this.actionLabel, this.onAction, this.titleSize = 18});
  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;
  final double titleSize;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.center,
    children: [
      Expanded(child: Text(title, style: TextStyle(fontFamily: AppFonts.display, fontSize: titleSize, fontWeight: FontWeight.w800, letterSpacing: -0.45, color: AppColors.textPrimary))),
      if (actionLabel != null) TextButton(onPressed: onAction, child: Text(actionLabel!)),
    ],
  );
}

class ProgressBar extends StatelessWidget {
  const ProgressBar({super.key, required this.progress, this.height = 4, this.trackColor, this.fillColor = AppColors.purple});
  final double progress;
  final double height;
  final Color? trackColor;
  final Color fillColor;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(height / 2),
    child: LinearProgressIndicator(value: progress.clamp(0.0, 1.0), minHeight: height, backgroundColor: trackColor ?? AppColors.surfaceSubtle, color: fillColor),
  );
}

class PillBadge extends StatelessWidget {
  const PillBadge({super.key, required this.label, this.color, this.background, this.borderColor, this.fontSize = 10, this.icon, this.iconSize = 10, this.padding = const EdgeInsets.symmetric(horizontal: 10, vertical: 4)});
  final String label;
  final Color? color;
  final Color? background;
  final Color? borderColor;
  final double fontSize;
  final IconData? icon;
  final double iconSize;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final fg = color ?? AppColors.textSecondary;
    return Container(
      padding: padding,
      decoration: BoxDecoration(color: background ?? AppColors.surfaceSubtle, borderRadius: BorderRadius.circular(999), border: Border.all(color: borderColor ?? AppColors.cardBorder)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [if (icon != null) ...[Icon(icon, size: iconSize, color: fg), const SizedBox(width: 4)], Text(label, style: TextStyle(fontSize: fontSize, fontWeight: FontWeight.w700, letterSpacing: 0.5, color: fg))]),
    );
  }
}

class AvatarStack extends StatelessWidget {
  const AvatarStack({super.key, required this.urls, this.size = 32, this.extraCount, this.extraLabel, this.borderColor});
  final List<String> urls;
  final double size;
  final int? extraCount;
  final String? extraLabel;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final border = borderColor ?? AppColors.background;
    final children = <Widget>[for (final url in urls) Container(width: size, height: size, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: border, width: 2)), child: ClipOval(child: _netImage(url))), if (extraCount != null || extraLabel != null) Container(height: size, padding: EdgeInsets.symmetric(horizontal: size * .28), alignment: Alignment.center, decoration: BoxDecoration(color: AppColors.surfaceSubtle, shape: BoxShape.rectangle, borderRadius: BorderRadius.circular(size / 2), border: Border.all(color: border, width: 2)), child: Text(extraLabel ?? '+$extraCount', style: TextStyle(fontSize: size * .31, fontWeight: FontWeight.w700, color: AppColors.textPrimary)))];
    return Row(mainAxisSize: MainAxisSize.min, children: [for (var i = 0; i < children.length; i++) Transform.translate(offset: Offset(i == 0 ? 0 : -size * .35, 0), child: children[i])]);
  }
}

Widget _netImage(String url) => Image.network(url, fit: BoxFit.cover, loadingBuilder: (_, child, progress) => progress == null ? child : ColoredBox(color: AppColors.surfaceSubtle), errorBuilder: (_, _, _) => ColoredBox(color: AppColors.surfaceSubtle));

class ArtworkImage extends StatelessWidget {
  const ArtworkImage({super.key, required this.url, this.width, this.height, this.radius = 16, this.border = true, this.opacity = 1.0});
  final String url;
  final double? width;
  final double? height;
  final double radius;
  final bool border;
  final double opacity;

  @override
  Widget build(BuildContext context) => Opacity(opacity: opacity, child: Container(width: width, height: height, decoration: BoxDecoration(borderRadius: BorderRadius.circular(radius), border: border ? Border.all(color: AppColors.cardBorder) : null), child: ClipRRect(borderRadius: BorderRadius.circular(radius), child: _netImage(url))));
}

class VerifiedBadge extends StatelessWidget {
  const VerifiedBadge({super.key, this.size = 14});
  final double size;
  @override
  Widget build(BuildContext context) => Icon(Icons.verified, size: size, color: AppColors.evergreenBright);
}

class PulsingDot extends StatefulWidget {
  const PulsingDot({super.key, this.size = 8, this.color = AppColors.red});
  final double size;
  final Color color;
  @override
  State<PulsingDot> createState() => _PulsingDotState();
}

class _PulsingDotState extends State<PulsingDot> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat(reverse: true);
  @override
  void dispose() { _controller.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => FadeTransition(opacity: Tween(begin: 1.0, end: .25).animate(_controller), child: Container(width: widget.size, height: widget.size, decoration: BoxDecoration(color: widget.color, shape: BoxShape.circle)));
}

class SeeAllLink extends StatelessWidget {
  const SeeAllLink({super.key, required this.label, this.onTap});
  final String label;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => TextButton(onPressed: onTap, child: Text(label));
}
