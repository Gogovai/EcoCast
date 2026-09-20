import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/router/app_routes.dart';
import '../core/theme/app_colors.dart';
import '../core/theme/app_inputs.dart';
import '../core/theme/app_radius.dart';
import '../core/theme/app_spacing.dart';
import '../core/theme/app_typography.dart';
import '../repositories/authentication_repository.dart';
import '../responsive/responsive.dart';
import '../widgets/auth_provider_icon.dart';
import '../widgets/brand_logo.dart';

/// ═══════════════════════════════════════════════════════════════════════
/// Podbean-style Auth Screen — Sign In / Create Account combined.
///
/// Fixes from previous version:
/// - Social buttons: #282828 bg, 52px height, pill radius (26px)
/// - Primary CTA: #F5A623 amber, 52px height, pill radius
/// - Password min length: 8 characters
/// - Password requirements checklist (live)
/// - Name helper text: "Name shown to others"
/// - Terms checkbox (required for create account)
/// - Top-bar links: [← Back] [Sign Up] / [← Back] [Log In]
/// - "or" divider style: thin #2A2A2A line
/// ═══════════════════════════════════════════════════════════════════════

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key, this.initialMode = AuthMode.signIn});

  final AuthMode initialMode;

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

enum AuthMode { signIn, createAccount }

class _AuthScreenState extends ConsumerState<AuthScreen> {
  late AuthMode _mode = widget.initialMode;
  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  bool _busy = false;
  bool _termsAccepted = false;

  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();

  String? _nameError;
  String? _emailError;
  String? _passwordError;
  String? _confirmError;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  static final _emailRe = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  bool _validate() {
    final isSignUp = _mode == AuthMode.createAccount;
    final name = _nameController.text.trim();
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final confirm = _confirmController.text;

    setState(() {
      _nameError = isSignUp && name.isEmpty ? 'Please enter your name' : null;
      _emailError = email.isEmpty
          ? 'Email address is required'
          : (!_emailRe.hasMatch(email) ? 'Enter a valid email address' : null);
      _passwordError = password.isEmpty
          ? 'Password is required'
          : (password.length < 8 ? 'Password must be at least 8 characters' : null);
      _confirmError = isSignUp
          ? (confirm.isEmpty
              ? 'Please confirm your password'
              : (password != confirm ? 'Passwords do not match' : null))
          : null;
    });

    return _nameError == null &&
        _emailError == null &&
        _passwordError == null &&
        _confirmError == null;
  }

  Future<void> _submit() async {
    if (!_validate()) return;
    if (_mode == AuthMode.createAccount && !_termsAccepted) {
      _snack('Please accept the Terms of Use and Privacy Policy');
      return;
    }
    setState(() => _busy = true);
    try {
      final notifier = ref.read(authUserProvider.notifier);
      final email = _emailController.text.trim();
      final password = _passwordController.text;
      if (_mode == AuthMode.createAccount) {
        await notifier.signUpWithEmail(
          email: email,
          password: password,
          fullName: _nameController.text.trim(),
        );
        if (mounted) {
          context.push(AppRoutes.emailVerification, extra: email);
        }
      } else {
        await notifier.signInWithEmail(email: email, password: password);
        _snack('Signed in — welcome back!');
      }
    } catch (e) {
      _snack(
        '${_mode == AuthMode.createAccount ? 'Sign up' : 'Sign in'} failed: '
        '${e.toString().replaceFirst('Exception: ', '').replaceFirst('AuthException: ', '')}',
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _social(String provider) async {
    setState(() => _busy = true);
    try {
      final notifier = ref.read(authUserProvider.notifier);
      if (provider == 'Google') {
        await notifier.signInWithGoogle();
      } else {
        await notifier.signInWithApple();
      }
    } catch (e) {
      _snack('$provider sign-in failed: ${e.toString().replaceFirst('Exception: ', '')}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isSignIn = _mode == AuthMode.signIn;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        child: ResponsiveFrame(
          maxWidth: AppResponsive.maxColumnWidth,
          child: Column(
            children: [
              // ── Top bar: Back + Sign Up/Log In link ──────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.chevron_left, size: 22),
                      color: AppColors.textSecondary,
                      onPressed: () => context.canPop()
                          ? context.pop()
                          : context.go(AppRoutes.home),
                    ),
                    const Spacer(),
                    GestureDetector(
                      onTap: () => setState(() => _mode = isSignIn
                          ? AuthMode.createAccount
                          : AuthMode.signIn),
                      child: Text(
                        isSignIn ? 'Sign Up' : 'Log In',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AppColors.amber,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // ── Scrollable content ──────────────────────────────────
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 48),
                  children: [
                    // Logo
                    const Center(child: BrandLogo(size: 80)),
                    const SizedBox(height: 24),

                    // Title
                    Text(
                      isSignIn ? 'Sign in to Your Account' : 'Create Your Account',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      isSignIn
                          ? 'Welcome back! Sign in to continue.'
                          : 'Join EcoCast and start your journey.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 14,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 28),

                    // ── Social buttons ─────────────────────────────────
                    _SocialButton(
                      provider: AuthProvider.google,
                      label: 'Continue with Google',
                      onTap: _busy ? null : () => _social('Google'),
                    ),
                    const SizedBox(height: 12),
                    _SocialButton(
                      provider: AuthProvider.apple,
                      label: 'Continue with Apple',
                      onTap: _busy ? null : () => _social('Apple'),
                    ),

                    // ── OR divider ────────────────────────────────────
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Row(
                        children: [
                          const Expanded(child: Divider(color: AppColors.divider, height: 1)),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: Text(
                              'or',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textTertiary,
                              ),
                            ),
                          ),
                          const Expanded(child: Divider(color: AppColors.divider, height: 1)),
                        ],
                      ),
                    ),

                    // ── Name field (create mode) ──────────────────────
                    if (!isSignIn) ...[
                      _AuthField(
                        controller: _nameController,
                        icon: Icons.person_outline_rounded,
                        label: 'Full name',
                        errorText: _nameError,
                        textInputAction: TextInputAction.next,
                      ),
                      const SizedBox(height: 4),
                      Padding(
                        padding: const EdgeInsets.only(left: 4),
                        child: Text(
                          'Name shown to others',
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.textTertiary,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],

                    // ── Email field ───────────────────────────────────
                    _AuthField(
                      controller: _emailController,
                      icon: Icons.mail_outline_rounded,
                      label: 'Email address',
                      errorText: _emailError,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                    ),
                    const SizedBox(height: 12),

                    // ── Password field ────────────────────────────────
                    _AuthField(
                      controller: _passwordController,
                      icon: Icons.lock_outline_rounded,
                      label: 'Password',
                      obscure: _obscurePassword,
                      errorText: _passwordError,
                      textInputAction: isSignIn ? TextInputAction.done : TextInputAction.next,
                      trailing: _PasswordToggle(
                        obscure: _obscurePassword,
                        onTap: () => setState(() => _obscurePassword = !_obscurePassword),
                      ),
                      onSubmitted: isSignIn ? (_) => _submit() : null,
                    ),

                    // ── Password requirements (create mode) ───────────
                    if (!isSignIn) ...[
                      const SizedBox(height: 8),
                      _PasswordRequirements(password: _passwordController.text),
                    ],

                    // ── Confirm password (create mode) ────────────────
                    if (!isSignIn) ...[
                      const SizedBox(height: 12),
                      _AuthField(
                        controller: _confirmController,
                        icon: Icons.lock_outline_rounded,
                        label: 'Confirm password',
                        obscure: _obscureConfirm,
                        errorText: _confirmError,
                        textInputAction: TextInputAction.done,
                        trailing: _PasswordToggle(
                          obscure: _obscureConfirm,
                          onTap: () => setState(() => _obscureConfirm = !_obscureConfirm),
                        ),
                        onSubmitted: (_) => _submit(),
                      ),
                    ],

                    // ── Forgot password (sign-in mode) ────────────────
                    if (isSignIn) ...[
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerRight,
                        child: GestureDetector(
                          onTap: () => context.push(AppRoutes.forgotPassword),
                          child: const Padding(
                            padding: EdgeInsets.symmetric(vertical: 4),
                            child: Text(
                              'Forgot password?',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: AppColors.amber,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],

                    const SizedBox(height: 24),

                    // ── Terms checkbox (create mode) ──────────────────
                    if (!isSignIn) ...[
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: 20,
                            height: 20,
                            child: Checkbox(
                              value: _termsAccepted,
                              onChanged: (v) => setState(() => _termsAccepted = v ?? false),
                              activeColor: AppColors.amber,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(4),
                              ),
                              side: BorderSide(
                                color: _termsAccepted ? AppColors.amber : AppColors.border,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: RichText(
                              text: TextSpan(
                                style: TextStyle(
                                  fontSize: 12,
                                  height: 1.4,
                                  color: AppColors.textTertiary,
                                ),
                                children: [
                                  const TextSpan(text: 'I agree to the '),
                                  TextSpan(
                                    text: 'Terms of Use',
                                    style: TextStyle(color: AppColors.amber, fontWeight: FontWeight.w600),
                                  ),
                                  const TextSpan(text: ' and '),
                                  TextSpan(
                                    text: 'Privacy Policy',
                                    style: TextStyle(color: AppColors.amber, fontWeight: FontWeight.w600),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                    ],

                    // ── Primary CTA ───────────────────────────────────
                    SizedBox(
                      height: AppSpacing.authButtonHeight,
                      child: FilledButton(
                        onPressed: _busy ? null : _submit,
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.amber,
                          disabledBackgroundColor: AppColors.amber.withValues(alpha: 0.5),
                          foregroundColor: AppColors.onAccent,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(AppRadius.button),
                          ),
                          elevation: 0,
                        ),
                        child: _busy
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AppColors.onAccent,
                                ),
                              )
                            : Text(
                                isSignIn ? 'Sign In' : 'Create Account',
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                      ),
                    ),

                    const SizedBox(height: 16),

                    // ── Terms text (sign-in mode) ─────────────────────
                    if (isSignIn)
                      Text(
                        'By continuing you agree to our Terms of Service and Privacy Policy',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 10,
                          height: 1.5,
                          color: AppColors.textDim,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════
// Private widgets
// ═══════════════════════════════════════════════════════════════════════

class _SocialButton extends StatelessWidget {
  const _SocialButton({required this.provider, required this.label, required this.onTap});

  final AuthProvider provider;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: AppSpacing.authButtonHeight,
      child: OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.textPrimary,
          backgroundColor: AppColors.surfaceSubtle,
          side: const BorderSide(color: AppColors.border, width: 1),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.button),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 20),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: AuthProviderIcon(provider, size: 22),
            ),
            Text(
              label,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PasswordToggle extends StatelessWidget {
  const _PasswordToggle({required this.obscure, required this.onTap});

  final bool obscure;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: obscure ? 'Show password' : 'Hide password',
      onPressed: onTap,
      icon: Icon(
        obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
        size: 19,
        color: AppColors.textTertiary,
      ),
    );
  }
}

class _PasswordRequirements extends StatelessWidget {
  const _PasswordRequirements({required this.password});

  final String password;

  @override
  Widget build(BuildContext context) {
    final hasMinLength = password.length >= 8;
    final hasNumber = RegExp(r'[0-9]').hasMatch(password);
    final hasUppercase = RegExp(r'[A-Z]').hasMatch(password);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _RequirementRow(met: hasMinLength, text: 'At least 8 characters'),
        const SizedBox(height: 4),
        _RequirementRow(met: hasNumber, text: 'Contains a number'),
        const SizedBox(height: 4),
        _RequirementRow(met: hasUppercase, text: 'Contains uppercase letter'),
      ],
    );
  }
}

class _RequirementRow extends StatelessWidget {
  const _RequirementRow({required this.met, required this.text});

  final bool met;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(
          met ? Icons.check_circle : Icons.circle_outlined,
          size: 14,
          color: met ? AppColors.green : AppColors.textDim,
        ),
        const SizedBox(width: 6),
        Text(
          text,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w500,
            color: met ? AppColors.green : AppColors.textDim,
          ),
        ),
      ],
    );
  }
}

class _AuthField extends StatefulWidget {
  const _AuthField({
    required this.controller,
    required this.icon,
    required this.label,
    this.obscure = false,
    this.keyboardType,
    this.textInputAction,
    this.trailing,
    this.onSubmitted,
    this.errorText,
  });

  final TextEditingController controller;
  final IconData icon;
  final String label;
  final bool obscure;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final Widget? trailing;
  final ValueChanged<String>? onSubmitted;
  final String? errorText;

  @override
  State<_AuthField> createState() => _AuthFieldState();
}

class _AuthFieldState extends State<_AuthField> {
  late final FocusNode _focusNode;

  @override
  void initState() {
    super.initState();
    _focusNode = FocusNode()..addListener(_onFocusChanged);
    widget.controller.addListener(_onTextChanged);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onTextChanged);
    _focusNode
      ..removeListener(_onFocusChanged)
      ..dispose();
    super.dispose();
  }

  void _onFocusChanged() => setState(() {});
  void _onTextChanged() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final hasText = widget.controller.text.isNotEmpty;
    final focused = _focusNode.hasFocus;
    final hasError = widget.errorText != null;

    final borderColor = hasError
        ? AppInputs.borderColorError
        : focused
            ? AppInputs.borderColorFocused
            : AppInputs.borderColorDefault;

    final borderWidth = focused || hasError
        ? AppInputs.borderWidthFocused
        : AppInputs.borderWidthDefault;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AnimatedContainer(
          duration: AppInputs.transitionDuration,
          curve: AppInputs.transitionCurve,
          height: AppInputs.heightDefault,
          decoration: BoxDecoration(
            color: AppInputs.fillDefault,
            borderRadius: BorderRadius.circular(AppRadius.m),
            border: Border.all(color: borderColor, width: borderWidth),
            boxShadow: focused && !hasError ? AppInputs.focusRing : null,
          ),
          child: Row(
            children: [
              const SizedBox(width: 14),
              Icon(
                widget.icon,
                size: 18,
                color: focused ? AppColors.amber : AppColors.textTertiary,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: widget.controller,
                  focusNode: _focusNode,
                  obscureText: widget.obscure,
                  keyboardType: widget.keyboardType,
                  textInputAction: widget.textInputAction,
                  onSubmitted: widget.onSubmitted,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                  decoration: InputDecoration(
                    labelText: widget.label,
                    floatingLabelBehavior: FloatingLabelBehavior.auto,
                    labelStyle: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: focused ? AppColors.amber : AppColors.textTertiary,
                    ),
                    floatingLabelStyle: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: AppColors.amber,
                    ),
                    hintText: focused || hasText ? null : 'Enter ${widget.label.toLowerCase()}',
                    hintStyle: const TextStyle(
                      fontSize: 14,
                      color: AppColors.textDim,
                    ),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: const EdgeInsets.only(top: 4, bottom: 2),
                  ),
                ),
              ),
              if (widget.trailing != null) widget.trailing!,
              const SizedBox(width: 4),
            ],
          ),
        ),
        if (hasError) ...[
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.only(left: 4),
            child: Text(
              widget.errorText!,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: AppColors.red,
              ),
            ),
          ),
        ],
      ],
    );
  }
}
