/// ════════════════════════════════════════════════════════════════════════════
/// EcoCast Design System — Professional Design Tokens
///
/// Single source of truth for all visual design decisions.
/// No hardcoded values in components — everything references tokens.
/// ════════════════════════════════════════════════════════════════════════════

library;

import 'package:flutter/material.dart';

import 'breakpoint_tokens.dart';
import 'color_tokens.dart';
import 'component_tokens.dart';
import 'elevation_tokens.dart';
import 'icon_tokens.dart';
import 'motion_tokens.dart';
import 'radius_tokens.dart';
import 'semantic_tokens.dart';
import 'spacing_tokens.dart';
import 'typography_tokens.dart';

export 'color_tokens.dart';
export 'typography_tokens.dart';
export 'spacing_tokens.dart';
export 'radius_tokens.dart';
export 'elevation_tokens.dart';
export 'icon_tokens.dart';
export 'motion_tokens.dart';
export 'component_tokens.dart';
export 'semantic_tokens.dart';
export 'breakpoint_tokens.dart';

/// Concrete color constants for compile-time usage
export 'semantic_tokens.dart' show ColorTokensValues;

/// Central access point for all design tokens.
/// Usage: `DesignTokens.colors.primary`, `DesignTokens.typography.bodyLarge`, etc.
abstract final class DesignTokens {
  static const ColorTokens colors = ColorTokens();
  static const TypographyTokens typography = TypographyTokens();
  static const SpacingTokens spacing = SpacingTokens();
  static const RadiusTokens radius = RadiusTokens();
  static const ElevationTokens elevation = ElevationTokens();
  static const IconTokens icons = IconTokens();
  static const MotionTokens motion = MotionTokens();
  static const ComponentTokens components = ComponentTokens();
  static const SemanticTokens semantic = SemanticTokens();
  static const BreakpointTokens breakpoints = BreakpointTokens();
}