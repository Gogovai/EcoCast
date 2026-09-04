import 'package:ecocast/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('light and dark ThemeData keep their own brightness-sensitive colors', () {
    AppColors.setBrightness(Brightness.light);
    final lightTheme = AppTheme.light;

    AppColors.setBrightness(Brightness.dark);
    final darkTheme = AppTheme.dark;

    expect(lightTheme.brightness, Brightness.light);
    expect(darkTheme.brightness, Brightness.dark);
    expect(lightTheme.scaffoldBackgroundColor, const Color(0xFFF8F9FA));
    expect(darkTheme.scaffoldBackgroundColor, const Color(0xFF121212));
    expect(lightTheme.cardTheme.color, const Color(0xFFFFFFFF));
    expect(darkTheme.cardTheme.color, const Color(0xFF1A1A1A));
  });
}
