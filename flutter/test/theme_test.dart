import 'package:ecocast/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('app colors match the centralized design tokens', () {
    // AppColors defaults to dark mode (_appLightMode = false).
    // Background is warm charcoal #16161A.
    expect(AppColors.background, const Color(0xFF16161A));
    expect(AppColors.textPrimary, const Color(0xFFF4F3EF));
    expect(AppColors.purple, const Color(0xFF14532D));
    expect(AppColors.purpleDark, const Color(0xFF14532D));
    expect(AppColors.purpleLight, const Color(0xFF2E9E5B));
    expect(AppColors.miniPlayerBg, const Color(0xFF1C1C21));
    expect(AppColors.surface, const Color(0xFF1F1F24));
  });

  test('dark theme uses the EcoCast scaffold background', () {
    final theme = AppTheme.dark;
    expect(theme.scaffoldBackgroundColor, AppColors.background);
    expect(theme.brightness, Brightness.dark);
    expect(theme.textTheme.bodyMedium?.fontFamily, 'Satoshi');
  });

  test('light mode tokens resolve correctly', () {
    AppColors.setBrightness(Brightness.light);
    expect(AppColors.isLight, isTrue);
    expect(AppColors.background, const Color(0xFFFAF9F6));
    expect(AppColors.surface, const Color(0xFFFFFFFF));
    expect(AppColors.textPrimary, const Color(0xFF1C1B18));
    expect(AppColors.textSecondary, const Color(0xFF57544E));
    expect(AppColors.border, const Color(0xFFE5E3DC));
    // Reset for other tests.
    AppColors.setBrightness(Brightness.dark);
  });

  test('brand accent colors are mode-independent', () {
    AppColors.setBrightness(Brightness.light);
    final lightPurple = AppColors.purple;
    final lightEco = AppColors.eco;
    final lightRed = AppColors.red;
    AppColors.setBrightness(Brightness.dark);
    expect(AppColors.purple, lightPurple);
    expect(AppColors.eco, lightEco);
    expect(AppColors.red, lightRed);
  });
}
