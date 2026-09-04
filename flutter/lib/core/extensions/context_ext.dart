import 'package:flutter/material.dart';

/// Convenience accessors for the centralized theme.
extension BuildContextX on BuildContext {
  ThemeData get appTheme => Theme.of(this);

  ColorScheme get appColors => Theme.of(this).colorScheme;

  TextTheme get appText => Theme.of(this).textTheme;
}
