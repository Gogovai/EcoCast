import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/router/app_routes.dart';
import '../../repositories/authentication_repository.dart';
import '../../widgets/brand_logo.dart';
import '../onboarding/onboarding_page.dart';

/// Pixel-perfect recreation of the React `SplashScreen`.
///
/// Animation timings match the React CSS exactly:
/// - scale-in: 0.35s, delay 0.1s
/// - fade-in-up (waveform): 0.45s, delay 0.4s
/// - fade-in-up (tagline): 0.45s, delay 0.7s
/// - waveBar: 1.1s ease-in-out infinite per bar
/// - pulseGlow: 2s ease-in-out infinite
class SplashPage extends ConsumerStatefulWidget {
  const SplashPage({super.key});

  @override
  ConsumerState<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends ConsumerState<SplashPage>
    with TickerProviderStateMixin {
  // ── Entry animations (scale-in + fade-in-up) ──────────────────────
  late final AnimationController _entryController;
  late final Animation<double> _logoScale;
  late final Animation<double> _logoOpacity;
  late final Animation<double> _waveOpacity;
  late final Animation<double> _taglineOpacity;

  // ── Wave bar animation (looping) ──────────────────────────────────
  late final AnimationController _waveBarController;

  // ── Pulse glow animation (looping) ────────────────────────────────

  @override
  void initState() {
    super.initState();

    // ── Entry animation controller ────────────────────────────────────
    // React: scale-in 0.35s at delay 0.1s, fade-in-up 0.45s at delays 0.4s & 0.7s
    _entryController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );

    // Logo: scale-in starts at 0.1s (100ms)
    _logoScale = Tween<double>(begin: 0.9, end: 1.0).animate(
      CurvedAnimation(
        parent: _entryController,
        curve: const Interval(0.08, 0.38, curve: Curves.easeOutBack),
      ),
    );

    _logoOpacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _entryController,
        curve: const Interval(0.08, 0.28, curve: Curves.easeOut),
      ),
    );

    // Waveform: fade-in-up starts at 0.4s
    _waveOpacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _entryController,
        curve: const Interval(0.33, 0.70, curve: Curves.easeOut),
      ),
    );

    // Tagline: fade-in-up starts at 0.7s
    _taglineOpacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _entryController,
        curve: const Interval(0.58, 0.95, curve: Curves.easeOut),
      ),
    );

    // ── Wave bar controller (1.1s per cycle, matching React waveBar) ──
    _waveBarController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat();

    _entryController.forward();
    WidgetsBinding.instance.addPostFrameCallback((_) => _navigateWhenReady());
  }

  Future<void> _navigateWhenReady() async {
    if (!mounted) return;
    try {
      // A restored session can enter while optional profile data loads.
      if (ref.read(currentUserProvider) == null) {
        await ref.read(authUserProvider.future);
      }
    } catch (_) {
      // Route to the signed-out flow if session restoration failed.
    }
    if (!mounted) return;

    final isAuthenticated = ref.read(currentUserProvider) != null;
    if (isAuthenticated) {
      context.go(AppRoutes.home);
      return;
    }
    final seenOnboarding = await OnboardingPrefs.hasSeen();
    if (!mounted) return;
    context.go(seenOnboarding ? AppRoutes.welcome : AppRoutes.onboarding);
  }

  @override
  void dispose() {
    _entryController.dispose();
    _waveBarController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      // React: background solid — dark '#0A0A15', light '#FFFFFF'
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // ── Logo mark + name (scale-in, delay 0.1s) ─────────
                AnimatedBuilder(
                  animation: _entryController,
                  builder: (context, child) {
                    return Transform.scale(
                      scale: _logoScale.value,
                      child: Opacity(opacity: _logoOpacity.value, child: child),
                    );
                  },
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildLogoMark(isDark),
                      const SizedBox(height: 16), // React: gap 16
                      // React: fontSize 38, fontWeight 800, letterSpacing -2
                      RichText(
                        text: TextSpan(
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: AppTypography.display,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -2,
                          ),
                          children: [
                            TextSpan(
                              text: 'Eco',
                              style: TextStyle(color: AppColors.eco),
                            ),
                            TextSpan(
                              text: 'Cast',
                              style: TextStyle(
                                color: isDark
                                    ? AppColors
                                          .darkTextPrimary // #F0F0FF
                                    : AppColors.lightTextPrimary, // #0D0D1A
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 28), // React: gap 28
                // ── Waveform (fade-in-up, delay 0.4s) ──────────────────
                AnimatedBuilder(
                  animation: _entryController,
                  builder: (context, child) {
                    return Opacity(opacity: _waveOpacity.value, child: child);
                  },
                  child: _buildWaveform(),
                ),

                const SizedBox(height: 28), // React: gap 28
                // ── Tagline (fade-in-up, delay 0.7s) ───────────────────
                AnimatedBuilder(
                  animation: _entryController,
                  builder: (context, child) {
                    return Opacity(
                      opacity: _taglineOpacity.value,
                      child: child,
                    );
                  },
                  child: Text(
                    'LISTEN · CREATE · SHARE',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.cardTitle,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 2,
                      color: isDark
                          ? AppColors
                                .darkTextTertiary // #6666AA
                          : AppColors.lightTextDim, // #AAAACC
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Logo mark ────────────────────────────────────────────────────────
  // React: 80×80, borderRadius 24, gradient, boxShadow 0 20px 50px rgba(0,200,150,0.38)
  // + pulse-eco animation (pulseGlow 2s ease-in-out infinite). The tile
  // itself is the shared [BrandLogo] so splash and login render identically.
  Widget _buildLogoMark(bool isDark) {
    // Flat evergreen tile with a soft neutral drop shadow — identical to the
    // auth screens, no colored glow.
    return Container(
      decoration: const BoxDecoration(
        borderRadius: BorderRadius.all(Radius.circular(18)),
        boxShadow: [
          BoxShadow(
            color: Color(0x29000000),
            blurRadius: 40,
            offset: Offset(0, 16),
          ),
        ],
      ),
      child: const BrandLogo(size: 80),
    );
  }

  // ── Waveform bars ────────────────────────────────────────────────────
  // React: count=28, color=ECO, height=56, gap=3, bar width=3
  // Each bar: waveBar 1.1s ease-in-out infinite, transform-origin: bottom center
  // Height formula: 0.25 + 0.75 * abs(sin(t * PI * 1.7 + 0.3))
  // Delay: (i * 0.09) % 1.1 seconds
  // Opacity: 0.7 + hs[i] * 0.3
  Widget _buildWaveform() {
    const int count = 28;
    const double totalHeight = 56;
    const double barWidth = 3;
    const double barGap = 3;

    return AnimatedBuilder(
      animation: _waveBarController,
      builder: (context, _) {
        return SizedBox(
          height: totalHeight,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: List.generate(count, (i) {
              // React height formula: 0.25 + 0.75 * abs(sin(t * PI * 1.7 + 0.3))
              final t = i / count;
              final hs =
                  0.25 + 0.75 * (math.sin(t * math.pi * 1.7 + 0.3)).abs();

              // React delay: (i * 0.09) % 1.1
              final delay = (i * 0.09) % 1.1;

              // Current animation progress (0..1 over 1.1s)
              final progress = _waveBarController.value;

              // Simulate the waveBar keyframe: scaleY oscillates 0.15..1..0.15
              // with the per-bar delay offset
              final phase = (progress - delay / 1.1) % 1.0;
              final wave = (math.sin(phase * 2 * math.pi) + 1) / 2; // 0..1
              final scaleY = 0.15 + 0.85 * wave; // 0.15..1.0

              final barHeight = totalHeight * hs * scaleY;
              final opacity = 0.7 + hs * 0.3;

              return Container(
                width: barWidth,
                height: barHeight.clamp(2.0, totalHeight),
                margin: const EdgeInsets.symmetric(horizontal: barGap / 2),
                decoration: BoxDecoration(
                  color: AppColors.eco.withValues(alpha: opacity),
                  borderRadius: BorderRadius.circular(barWidth / 2),
                ),
              );
            }),
          ),
        );
      },
    );
  }
}
