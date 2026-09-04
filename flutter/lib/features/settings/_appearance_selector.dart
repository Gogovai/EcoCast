import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/animations/app_animations.dart';
import '../../core/icons/icon_sizes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../providers/theme_mode_provider.dart';

/// Appearance selector: Light / Dark / System — persisted via
/// [themeModeProvider] (SharedPreferences). The selected mode applies
/// app-wide through [MaterialApp.router]'s `themeMode` parameter.
class AppearanceSelector extends ConsumerWidget {
  const AppearanceSelector({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(themeModeProvider);
    final notifier = ref.read(themeModeProvider.notifier);
    final text = AppColors.textPrimary;
    final muted = AppColors.textSecondary;

    final options = <(IconData, String, ThemeMode)>[
      (Icons.light_mode_rounded, 'Light', ThemeMode.light),
      (Icons.dark_mode_rounded, 'Dark', ThemeMode.dark),
      (Icons.brightness_auto_rounded, 'System', ThemeMode.system),
    ];

    return Padding(
      padding: const EdgeInsets.all(AppSpacing.m),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Theme',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.body,
              fontWeight: FontWeight.w600,
              color: text,
            ),
          ),
          const SizedBox(height: AppSpacing.m),
          Container(
            height: 44,
            decoration: BoxDecoration(
              color: AppColors.surfaceSoft,
              borderRadius: BorderRadius.circular(AppRadius.thumb),
            ),
            padding: const EdgeInsets.all(AppSpacing.xxs),
            child: Row(
              children: [
                for (final (icon, label, value) in options)
                  Expanded(
                    child: GestureDetector(
                      onTap: () => switch (value) {
                        ThemeMode.light => notifier.setLight(),
                        ThemeMode.dark => notifier.setDark(),
                        ThemeMode.system => notifier.setSystem(),
                      },
                      child: AnimatedContainer(
                        duration: AppAnimations.toggle,
                        curve: Curves.easeOutCubic,
                        decoration: BoxDecoration(
                          gradient: mode == value
                              ? const LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [
                                    AppColors.purple,
                                    AppColors.accent,
                                  ],
                                )
                              : null,
                          borderRadius: BorderRadius.circular(
                            AppRadius.thumb - 3,
                          ),
                          boxShadow: mode == value
                              ? [
                                  BoxShadow(
                                    color: AppColors.accent
                                        .withValues(alpha: 0.35),
                                    blurRadius: 12,
                                    offset: const Offset(0, 3),
                                  ),
                                ]
                              : null,
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              icon,
                              size: AppIconSizes.compact,
                              color: mode == value
                                  ? AppColors.onImage
                                  : muted,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              label,
                              style: TextStyle(
                                fontFamily: AppTypography.fontFamily,
                                fontSize: AppTypography.meta,
                                fontWeight: FontWeight.w700,
                                color: mode == value
                                    ? AppColors.onImage
                                    : muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
