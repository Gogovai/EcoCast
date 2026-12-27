import '../../core/widgets/skeleton.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_gradients.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_shadows.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/auth_errors.dart';
import '../../repositories/authentication_repository.dart';

/// New-password step of the password reset flow.
///
/// Reachable only from a Supabase password-recovery session (the user tapped
/// the reset link in the recovery email). The router redirects every route to
/// this page while [passwordRecoveryProvider] is true, so the user cannot use
/// the app until they choose a new password.
class ResetPasswordPage extends ConsumerStatefulWidget {
  const ResetPasswordPage({super.key});

  @override
  ConsumerState<ResetPasswordPage> createState() => _ResetPasswordPageState();
}

class _ResetPasswordPageState extends ConsumerState<ResetPasswordPage> {
  final _formKey = GlobalKey<FormState>();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _isLoading = false;
  bool _obscurePassword = true;
  String? _errorMessage;

  /// Set once the new password is saved — keeps the form (instead of the
  /// "Link Expired" state) on the single frame between clearing the recovery
  /// flag and navigating away.
  bool _completed = false;

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _handleReset() async {
    if (_isLoading || !_formKey.currentState!.validate()) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      await ref
          .read(authUserProvider.notifier)
          .updatePassword(_passwordController.text);
      if (!mounted) return;
      // The new password is set — clear the recovery guard so the router
      // allows normal navigation again. (Done from the page, not the auth
      // notifier: the recovery provider depends on the auth stream, and a
      // notifier reading it would create a circular dependency.)
      setState(() => _completed = true);
      ref.read(passwordRecoveryProvider.notifier).complete();
      // Real mode keeps the recovery session (→ Home); demo mode has no
      // session, so the guard sends the user back to Login. Read the
      // repository synchronously — the auth stream emission is async and
      // could still be stale here.
      final isAuthenticated = ref
          .read(authenticationRepositoryProvider)
          .isAuthenticated;
      context.go(isAuthenticated ? AppRoutes.home : AppRoutes.login);
    } catch (e) {
      if (mounted) {
        setState(() => _errorMessage = AuthErrors.map(e));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final recoveryPending = ref.watch(passwordRecoveryProvider);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back_rounded,
            color: isDark
                ? AppColors.darkTextPrimary
                : AppColors.lightTextPrimary,
          ),
          onPressed: () => context.go(AppRoutes.login),
        ),
      ),
      body: Container(
        width: double.infinity,
        height: double.infinity,
        color: AppColors.background,
        child: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 408),
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
                child: recoveryPending || _completed
                    ? _buildForm(isDark)
                    : _buildExpiredState(isDark),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildForm(bool isDark) {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: AppSpacing.xxl),

          Text(
            'Set a New Password',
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

          Text(
            'Choose a strong password for your account.',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.bodyL,
              color: isDark
                  ? AppColors.darkTextSecondary
                  : AppColors.lightTextSecondary,
            ),
          ),

          const SizedBox(height: AppSpacing.heroL),

          if (_errorMessage != null) ...[
            _buildErrorBanner(),
            const SizedBox(height: AppSpacing.l),
          ],

          // New password
          TextFormField(
            controller: _passwordController,
            autofillHints: const [AutofillHints.newPassword],
            obscureText: _obscurePassword,
            validator: (v) {
              if (v == null || v.isEmpty) return 'Password is required';
              if (AuthErrors.tooShort(v)) return AuthErrors.passwordMessage;
              return null;
            },
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.bodyL,
              color: isDark
                  ? AppColors.darkTextPrimary
                  : AppColors.lightTextPrimary,
            ),
            decoration: InputDecoration(
              labelText: 'New Password',
              helperText: AuthErrors.passwordHint,
              labelStyle: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.body,
                color: isDark
                    ? AppColors.darkTextTertiary
                    : AppColors.lightTextTertiary,
              ),
              prefixIcon: Icon(
                Icons.lock_outline_rounded,
                color: isDark
                    ? AppColors.darkTextTertiary
                    : AppColors.lightTextTertiary,
                size: 20,
              ),
              suffixIcon: Semantics(
                label: _obscurePassword ? 'Show password' : 'Hide password',
                button: true,
                child: IconButton(
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility_off_rounded
                        : Icons.visibility_rounded,
                    color: isDark
                        ? AppColors.darkTextTertiary
                        : AppColors.lightTextTertiary,
                    size: 20,
                  ),
                  onPressed: () =>
                      setState(() => _obscurePassword = !_obscurePassword),
                ),
              ),
              filled: true,
              fillColor: AppColors.surface,
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppRadius.m),
                borderSide: BorderSide(
                  color: isDark
                      ? AppColors.darkTextPrimary.withValues(alpha: 0.08)
                      : AppColors.lightTextPrimary.withValues(alpha: 0.08),
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppRadius.m),
                borderSide: const BorderSide(color: AppColors.eco, width: 1.5),
              ),
              errorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppRadius.m),
                borderSide: const BorderSide(color: AppColors.coral),
              ),
              focusedErrorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppRadius.m),
                borderSide: const BorderSide(
                  color: AppColors.coral,
                  width: 1.5,
                ),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.l,
                vertical: AppSpacing.m,
              ),
            ),
          ),

          const SizedBox(height: AppSpacing.m),

          // Confirm password
          TextFormField(
            controller: _confirmController,
            obscureText: true,
            validator: (v) {
              if (v == null || v.isEmpty) return 'Please confirm password';
              if (v != _passwordController.text) {
                return 'Passwords do not match';
              }
              return null;
            },
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.bodyL,
              color: isDark
                  ? AppColors.darkTextPrimary
                  : AppColors.lightTextPrimary,
            ),
            decoration: InputDecoration(
              labelText: 'Confirm Password',
              labelStyle: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.body,
                color: isDark
                    ? AppColors.darkTextTertiary
                    : AppColors.lightTextTertiary,
              ),
              prefixIcon: Icon(
                Icons.lock_outline_rounded,
                color: isDark
                    ? AppColors.darkTextTertiary
                    : AppColors.lightTextTertiary,
                size: 20,
              ),
              filled: true,
              fillColor: AppColors.surface,
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppRadius.m),
                borderSide: BorderSide(
                  color: isDark
                      ? AppColors.darkTextPrimary.withValues(alpha: 0.08)
                      : AppColors.lightTextPrimary.withValues(alpha: 0.08),
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppRadius.m),
                borderSide: const BorderSide(color: AppColors.eco, width: 1.5),
              ),
              errorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppRadius.m),
                borderSide: const BorderSide(color: AppColors.coral),
              ),
              focusedErrorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppRadius.m),
                borderSide: const BorderSide(
                  color: AppColors.coral,
                  width: 1.5,
                ),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.l,
                vertical: AppSpacing.m,
              ),
            ),
          ),

          const SizedBox(height: AppSpacing.heroL),

          // Save button
          SizedBox(
            width: double.infinity,
            height: 46,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: AppGradients.primary,
                borderRadius: BorderRadius.circular(AppRadius.button),
                boxShadow: AppShadows.buttonPrimary(AppColors.eco),
              ),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: _isLoading ? null : _handleReset,
                  borderRadius: BorderRadius.circular(AppRadius.button),
                  child: Center(
                    child: _isLoading
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: SkeletonBusy(),
                          )
                        : Text(
                            'Update Password',
                            style: TextStyle(
                              fontFamily: AppTypography.fontFamily,
                              fontSize: AppTypography.button,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Defensive state for direct visits without a recovery session (the router
  /// normally redirects these away; this handles stale or expired links).
  Widget _buildExpiredState(bool isDark) {
    return Column(
      children: [
        const SizedBox(height: AppSpacing.heroL * 2),
        Container(
          width: 80,
          height: 80,
          decoration: BoxDecoration(
            color: AppColors.coral.withValues(alpha: 0.1),
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.link_off_rounded,
            color: AppColors.coral,
            size: 40,
          ),
        ),
        const SizedBox(height: AppSpacing.xxl),
        Text(
          'Link Expired',
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.titleL,
            fontWeight: FontWeight.w800,
            color: isDark
                ? AppColors.darkTextPrimary
                : AppColors.lightTextPrimary,
          ),
        ),
        const SizedBox(height: AppSpacing.m),
        Text(
          'This password reset link is invalid or has expired.\n'
          'Please request a new one from the Sign In screen.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.bodyL,
            color: isDark
                ? AppColors.darkTextSecondary
                : AppColors.lightTextSecondary,
            height: 1.6,
          ),
        ),
        const SizedBox(height: AppSpacing.xxl),
        SizedBox(
          width: double.infinity,
          height: 46,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: AppGradients.primary,
              borderRadius: BorderRadius.circular(AppRadius.button),
              boxShadow: AppShadows.buttonPrimary(AppColors.eco),
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () => context.go(AppRoutes.login),
                borderRadius: BorderRadius.circular(AppRadius.button),
                child: const Center(
                  child: Text(
                    'Back to Sign In',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.button,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildErrorBanner() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.m),
      decoration: BoxDecoration(
        color: AppColors.coral.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(AppRadius.m),
        border: Border.all(color: AppColors.coral.withValues(alpha: 0.3)),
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
              style: const TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.body,
                color: AppColors.coral,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
