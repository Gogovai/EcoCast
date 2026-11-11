import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/router/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../widgets/brand_logo.dart';

/// First-launch onboarding — three swipeable pages shown once, before the
/// welcome / auth flow (Podbean: Splash → Onboarding → Welcome).
///
/// The "seen" flag is persisted locally so returning signed-out users
/// reach the welcome screen with all authentication choices.
class OnboardingPage extends ConsumerStatefulWidget {
  const OnboardingPage({super.key});

  @override
  ConsumerState<OnboardingPage> createState() => _OnboardingPageState();
}

/// Local persistence for the "onboarding completed" flag.
abstract final class OnboardingPrefs {
  static const String key = 'ecocast.onboarding_complete';

  static Future<bool> hasSeen() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(key) ?? false;
  }

  static Future<void> markSeen() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(key, true);
  }
}

class _OnboardingPageState extends ConsumerState<OnboardingPage> {
  final PageController _controller = PageController();
  int _index = 0;

  static const List<_OnboardingSlide> _slides = [
    _OnboardingSlide(
      icon: Icons.headphones_rounded,
      title: 'A world of podcasts',
      body:
          'Stream millions of episodes, follow the shows you love and '
          'pick up right where you left off.',
    ),
    _OnboardingSlide(
      icon: Icons.podcasts_rounded,
      title: 'Go live with your listeners',
      body:
          'Host live audio rooms, invite callers on stage and talk to your '
          'audience in real time.',
    ),
    _OnboardingSlide(
      icon: Icons.card_giftcard_rounded,
      title: 'Support the creators',
      body:
          'Send gifts, join fan clubs and help the creators you love keep '
          'creating.',
    ),
  ];

  bool get _isLast => _index == _slides.length - 1;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    await OnboardingPrefs.markSeen();
    if (mounted) context.go(AppRoutes.welcome);
  }

  void _next() {
    if (_isLast) {
      _finish();
      return;
    }
    _controller.nextPage(
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            // ── Skip ───────────────────────────────────────────────
            Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.s),
                child: TextButton(
                  onPressed: _finish,
                  child: const Text(
                    'Skip',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.body,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textTertiary,
                    ),
                  ),
                ),
              ),
            ),

            // ── Slides ─────────────────────────────────────────────
            Expanded(
              child: PageView.builder(
                controller: _controller,
                itemCount: _slides.length,
                onPageChanged: (i) => setState(() => _index = i),
                itemBuilder: (context, i) => _SlideView(slide: _slides[i]),
              ),
            ),

            // ── Dots ───────────────────────────────────────────────
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < _slides.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.xs,
                    ),
                    width: i == _index ? 20 : 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: i == _index
                          ? AppColors.amber
                          : AppColors.surfaceSubtle,
                      borderRadius: BorderRadius.circular(AppRadius.circle),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.xxl),

            // ── Primary action ─────────────────────────────────────
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.l),
              child: SizedBox(
                width: double.infinity,
                height: AppSpacing.authButtonHeight,
                child: FilledButton(
                  onPressed: _next,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.amber,
                    foregroundColor: AppColors.onAccent,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.button),
                    ),
                  ),
                  child: Text(
                    _isLast ? 'Get Started' : 'Next',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.button,
                      fontWeight: FontWeight.w800,
                      color: AppColors.onAccent,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.xxl),
          ],
        ),
      ),
    );
  }
}

class _SlideView extends StatelessWidget {
  const _SlideView({required this.slide});

  final _OnboardingSlide slide;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxHeight < 320;
        final artworkSize = compact ? 64.0 : 112.0;
        return SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxl),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (slide.icon == Icons.headphones_rounded)
                    BrandLogo(size: compact ? 64 : 96)
                  else
                    Container(
                      width: artworkSize,
                      height: artworkSize,
                      decoration: BoxDecoration(
                        color: AppColors.evergreenSoft,
                        borderRadius: BorderRadius.circular(compact ? 20 : 32),
                      ),
                      child: Icon(
                        slide.icon,
                        size: compact ? 32 : 52,
                        color: AppColors.amber,
                      ),
                    ),
                  SizedBox(height: compact ? AppSpacing.s : AppSpacing.xxl),
                  Text(
                    slide.title,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: compact
                          ? AppTypography.titleM
                          : AppTypography.headlineM,
                      fontWeight: FontWeight.w800,
                      letterSpacing: AppTypography.trackingTightSmall,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  SizedBox(height: compact ? AppSpacing.xs : AppSpacing.m),
                  Text(
                    slide.body,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: compact
                          ? AppTypography.caption
                          : AppTypography.bodyL,
                      height: compact ? 1.35 : 1.6,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _OnboardingSlide {
  const _OnboardingSlide({
    required this.icon,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final String title;
  final String body;
}
