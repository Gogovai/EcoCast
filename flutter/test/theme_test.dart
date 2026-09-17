import 'package:ecocast/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('app colors match the centralized design tokens', () {
    // AppColors defaults to dark mode (_appLightMode = false).
    // Background is warm charcoal #16161A.
    expect(AppColors.background, const Color(0xFF0B0B0B));
    expect(AppColors.textPrimary, const Color(0xFFF7F7F7));
    expect(AppColors.purple, const Color(0xFFFFA800));
    expect(AppColors.purpleDark, const Color(0xFFFFA800));
    expect(AppColors.purpleLight, const Color(0xFFFFB52E));
    expect(AppColors.miniPlayerBg, const Color(0xFF1A1A1A));
    expect(AppColors.surface, const Color(0xFF151515));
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
    expect(AppColors.background, const Color(0xFFF7F7F7));
    expect(AppColors.surface, const Color(0xFFFFFFFF));
    expect(AppColors.textPrimary, const Color(0xFF151515));
    expect(AppColors.textSecondary, const Color(0xFF5F5F5F));
    expect(AppColors.border, const Color(0xFFE0E0E0));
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
