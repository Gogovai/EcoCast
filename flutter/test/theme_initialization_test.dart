import 'package:ecocast/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('light and dark ThemeData keep their own brightness-sensitive colors', () {
    // Build each theme under its intended brightness so neither singleton can
    // inherit the other's global token state (see main.dart bootstrap).
    AppColors.setBrightness(Brightness.light);
    final lightTheme = AppTheme.light;

    AppColors.setBrightness(Brightness.dark);
    final darkTheme = AppTheme.dark;

    expect(lightTheme.brightness, Brightness.light);
    expect(darkTheme.brightness, Brightness.dark);

    // Each theme uses its own brightness-correct surfaces.
    expect(lightTheme.scaffoldBackgroundColor, AppColors.lightBackground);
    expect(darkTheme.scaffoldBackgroundColor, AppColors.background);
    expect(
      lightTheme.scaffoldBackgroundColor,
      isNot(darkTheme.scaffoldBackgroundColor),
    );

    // Card surfaces must not leak across brightness either.
    expect(lightTheme.cardTheme.color, isNot(darkTheme.cardTheme.color));
  });
}
