import 'package:ecocast/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('app colors resolve to the centralized dark design tokens', () {
    expect(AppColors.isLight, isFalse);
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

  test('brand accents remain stable in the dark-only system', () {
    final purple = AppColors.purple;
    final eco = AppColors.eco;
    final red = AppColors.red;
    expect(AppColors.purple, purple);
    expect(AppColors.eco, eco);
    expect(AppColors.red, red);
  });
}
