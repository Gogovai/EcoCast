import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_gradients.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_shadows.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/router/app_routes.dart';
import '../../core/utils/auth_errors.dart';
import '../../repositories/authentication_repository.dart';
import 'oauth_widgets.dart';

/// Unified authentication page — the single entry point for all auth flows.
///
/// Contains: Google, Apple (iOS), Create Account, Sign In, Forgot Password,
/// and Terms & Privacy links.
class AuthPage extends ConsumerStatefulWidget {
  const AuthPage({super.key});

  @override
  ConsumerState<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends ConsumerState<AuthPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _entryController;
  late final Animation<double> _fadeIn;
  late final Animation<Offset> _slideUp;

  bool _isLoading = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _entryController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );

    _fadeIn = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _entryController,
        curve: const Interval(0.0, 0.6, curve: Curves.easeOut),
      ),
    );

    _slideUp = Tween<Offset>(
      begin: const Offset(0, 0.15),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _entryController,
        curve: const Interval(0.2, 0.8, curve: Curves.easeOutCubic),
      ),
    );

    _entryController.forward();
  }

  @override
  void dispose() {
    _entryController.dispose();
    super.dispose();
  }

  void _setLoading(bool loading) {
    if (mounted) setState(() => _isLoading = loading);
  }

  void _setError(String? error) {
    if (mounted) setState(() => _errorMessage = error);
  }

  bool get _isApplePlatform => !kIsWeb && Platform.isIOS;

  Future<void> _signInWithGoogle() async {
    _setLoading(true);
    _setError(null);
    try {
      await ref.read(authUserProvider.notifier).signInWithGoogle();
      if (mounted) context.go(AppRoutes.home);
    } catch (e) {
      final msg = AuthErrors.map(e);
      if (msg.isNotEmpty) _setError(msg);
    } finally {
      _setLoading(false);
    }
  }

  Future<void> _signInWithApple() async {
    _setLoading(true);
    _setError(null);
    try {
      await ref.read(authUserProvider.notifier).signInWithApple();
      if (mounted) context.go(AppRoutes.home);
    } catch (e) {
      final msg = AuthErrors.map(e);
      if (msg.isNotEmpty) _setError(msg);
    } finally {
      _setLoading(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: isDark
                ? [AppColors.darkBackground, AppColors.darkFrame]
                : [AppColors.lightBackground, AppColors.lightSurface],
          ),
        ),
        child: SafeArea(
          child: FadeTransition(
            opacity: _fadeIn,
            child: SlideTransition(
              position: _slideUp,
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.xl,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    const SizedBox(height: AppSpacing.heroL),

                    // ── Logo tile ──────────────────────────────────
                    _buildLogo(isDark),

                    const SizedBox(height: AppSpacing.xxl),

                    // ── Headline ───────────────────────────────────
                    Text(
                      'Welcome to EchoCast',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.headlineL,
                        fontWeight: FontWeight.w800,
                        letterSpacing: AppTypography.trackingTightSmall,
                        color: isDark
                            ? AppColors.darkTextPrimary
                            : AppColors.lightTextPrimary,
                      ),
                    ),

                    const SizedBox(height: AppSpacing.s),

                    // ── Subtitle ───────────────────────────────────
                    Text(
                      'Listen, Create and Earn.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.bodyL,
                        fontWeight: FontWeight.w500,
                        color: isDark
                            ? AppColors.darkTextSecondary
                            : AppColors.lightTextSecondary,
                      ),
                    ),

                    const SizedBox(height: AppSpacing.heroL),

                    // ── Error banner ───────────────────────────────
                    if (_errorMessage != null && _errorMessage!.isNotEmpty)
                      _buildErrorBanner(isDark),

                    if (_errorMessage != null &&
                        _errorMessage!.isNotEmpty)
                      const SizedBox(height: AppSpacing.l),

                    // ── Google / Apple OAuth ───────────────────────
                    OAuthButtons(
                      isDark: isDark,
                      isLoading: _isLoading,
                      showApple: _isApplePlatform,
                      onGooglePressed: _signInWithGoogle,
                      onApplePressed: _signInWithApple,
                    ),

                    // ── Email: Create Account ──────────────────────
                    _buildCreateAccountButton(isDark),

                    const SizedBox(height: AppSpacing.s),

                    // ── Email: Sign In ─────────────────────────────
                    _buildSignInButton(isDark),

                    const SizedBox(height: AppSpacing.heroL),

                    // ── Terms & Privacy ────────────────────────────
                    _buildTermsAndPrivacy(isDark),

                    const SizedBox(height: AppSpacing.xl),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ── Widget builders ──────────────────────────────────────────────────

  Widget _buildLogo(bool isDark) {
    return Container(
      width: 88,
      height: 88,
      decoration: BoxDecoration(
        gradient: AppGradients.primary,
        borderRadius: BorderRadius.circular(AppRadius.xxl),
        boxShadow: AppShadows.logoLarge,
      ),
      child: const Icon(
        Icons.podcasts_rounded,
        size: 46,
        color: Colors.white,
      ),
    );
  }

  Widget _buildErrorBanner(bool isDark) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.m),
      decoration: BoxDecoration(
        color: AppColors.coral.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(AppRadius.m),
        border: Border.all(
          color: AppColors.coral.withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.error_outline_rounded,
            color: AppColors.coral,
            size: 20,
          ),
          const SizedBox(width: AppSpacing.s),
          Expanded(
            child: Text(
              _errorMessage!,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.body,
                color: AppColors.coral,
              ),
            ),
          ),
          GestureDetector(
            onTap: () => _setError(null),
            child: const Icon(
              Icons.close_rounded,
              color: AppColors.coral,
              size: 18,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCreateAccountButton(bool isDark) {
    return AuthActionButton(
      label: 'Create Account',
      icon: Icon(
        Icons.person_add_outlined,
        color: isDark ? AppColors.ecoLight : AppColors.eco,
        size: 22,
      ),
      isLoading: _isLoading,
      onPressed: () => context.push(AppRoutes.register),
      variant: AuthButtonVariant.tertiary,
      isDark: isDark,
    );
  }

  Widget _buildSignInButton(bool isDark) {
    return AuthActionButton(
      label: 'Sign In',
      icon: Icon(
        Icons.login_rounded,
        color: isDark ? AppColors.ecoLight : AppColors.eco,
        size: 22,
      ),
      isLoading: _isLoading,
      onPressed: () => context.push(AppRoutes.login),
      variant: AuthButtonVariant.tertiary,
      isDark: isDark,
    );
  }

  Widget _buildTermsAndPrivacy(bool isDark) {
    final textColor = isDark
        ? AppColors.darkTextTertiary
        : AppColors.lightTextTertiary;

    return RichText(
      textAlign: TextAlign.center,
      text: TextSpan(
        style: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: AppTypography.caption,
          color: textColor,
          height: 1.6,
        ),
        children: [
          const TextSpan(text: 'By continuing, you agree to our '),
          TextSpan(
            text: 'Terms of Service',
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: isDark
                  ? AppColors.darkTextSecondary
                  : AppColors.lightTextExtra,
            ),
          ),
          const TextSpan(text: ' and '),
          TextSpan(
            text: 'Privacy Policy',
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: isDark
                  ? AppColors.darkTextSecondary
                  : AppColors.lightTextExtra,
            ),
          ),
        ],
      ),
    );
  }
}
