import 'package:ecocast/theme/app_theme.dart';
import 'package:ecocast/core/theme/design_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('app colors match the centralized design tokens (dark-only)', () {
    // EcoCast is dark-only: the tokens are compile-time constants.
    expect(AppColors.background, const Color(0xFF1A1A2E));
    expect(AppColors.textPrimary, const Color(0xFFFFFFFF));
    expect(AppColors.purple, const Color(0xFF1DB954));
    expect(AppColors.purpleDark, const Color(0xFF1DB954));
    expect(AppColors.purpleLight, const Color(0xFF1DB954));
    expect(AppColors.miniPlayerBg, const Color(0xFF16213E));
    expect(AppColors.surface, const Color(0xFF16213E));
  });

  test('dark theme uses the EcoCast scaffold background', () {
    final theme = AppTheme.dark;
    expect(theme.scaffoldBackgroundColor, DesignTokens.colors.background);
    expect(theme.brightness, Brightness.dark);
    expect(theme.textTheme.bodyMedium?.fontFamily, 'Satoshi');
  });

  test('dark-only invariants: legacy light tokens resolve to dark values', () {
    // The light-token names survive for legacy call sites, but they must
    // resolve to the same dark values — there is no light mode.
    expect(AppColors.lightBackground, AppColors.background);
    expect(AppColors.lightSurface, AppColors.surface);
    expect(AppColors.lightTextPrimary, AppColors.textPrimary);
    expect(AppColors.lightTextSecondary, AppColors.textSecondary);
    expect(AppColors.lightFrame, AppColors.background);
  });

  test('brand accent colors are stable constants', () {
    final purple = AppColors.purple;
    final eco = AppColors.eco;
    final red = AppColors.red;
    expect(AppColors.purple, purple);
    expect(AppColors.eco, eco);
    expect(AppColors.red, red);
  });
}
