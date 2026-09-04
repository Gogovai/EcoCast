import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/router/app_routes.dart';
import '../repositories/authentication_repository.dart';
import '../responsive/responsive.dart';
import '../theme/app_theme.dart';
import '../widgets/brand_logo.dart';
import '../widgets/common.dart';

/// Sign In / Create Account screen in the EchoCast design language.
///
/// Wired to the shared Supabase auth repository — email/password sign-in and
/// sign-up, Google / Apple OAuth, and password reset. A successful sign-in
/// emits on the auth stream and the router redirects into the shell.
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

  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  String? _nameError;
  String? _emailError;
  String? _passwordError;
  String? _confirmError;

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  static final _emailRe = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  /// Validates every field and returns whether the form is valid. Inline
  /// errors are shown under each field so nothing can be submitted invalid.
  bool _validate() {
    final isSignUp = _mode == AuthMode.createAccount;
    final name = _nameController.text.trim();
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final confirm = _confirmController.text;

    setState(() {
      _nameError = isSignUp && name.isEmpty ? 'Please enter your name' : null;
      if (email.isEmpty) {
        _emailError = 'Email address is required';
      } else if (!_emailRe.hasMatch(email)) {
        _emailError = 'Enter a valid email address';
      } else {
        _emailError = null;
      }
      if (password.isEmpty) {
        _passwordError = 'Password is required';
      } else if (password.length < 6) {
        _passwordError = 'Password must be at least 6 characters';
      } else {
        _passwordError = null;
      }
      if (isSignUp) {
        _confirmError = confirm.isEmpty
            ? 'Please confirm your password'
            : (password != confirm
                ? 'Passwords do not match'
                : null);
      } else {
        _confirmError = null;
      }
    });

    return _nameError == null &&
        _emailError == null &&
        _passwordError == null &&
        _confirmError == null;
  }

  Future<void> _submit() async {
    if (!_validate()) return;

    final email = _emailController.text.trim();
    final password = _passwordController.text;

    setState(() => _busy = true);
    try {
      final notifier = ref.read(authUserProvider.notifier);
      if (_mode == AuthMode.createAccount) {
        await notifier.signUpWithEmail(
          email: email,
          password: password,
          fullName: _nameController.text.trim(),
        );
        _snack('Account created — welcome!');
      } else {
        await notifier.signInWithEmail(email: email, password: password);
        _snack('Signed in — welcome back!');
      }
      // The auth stream emission triggers the router redirect into the shell.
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
      _snack('Signed in with $provider');
    } catch (e) {
      _snack('$provider sign-in failed: '
          '${e.toString().replaceFirst('Exception: ', '')}');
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
          child: Stack(
            children: [
              // soft purple ambient glow at the top (echoes the room gradients)
              Positioned(
                top: -140,
                left: 0,
                right: 0,
                child: IgnorePointer(
                  child: Center(
                    child: Container(
                      width: 420,
                      height: 420,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            Color(0x339333EA), // purple-600/20
                            Color(0x0D9333EA), // purple-600/5
                            Colors.transparent,
                          ],
                          stops: [0.0, 0.6, 1.0],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                    child: Row(
                      children: [
                        GlassIconButton(
                          icon: Icons.chevron_left,
                          iconSize: 20,
                          color: AppColors.zinc300,
                          onTap: () => context.canPop()
                              ? context.pop()
                              : context.go(AppRoutes.home),
                        ),
                        const Spacer(),
                        Text(
                          'EchoCast',
                          style: TextStyle(
                            fontFamily: AppFonts.display,
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.3,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(width: 40), // balance the back button
                      ],
                    ),
                  ),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(24, 24, 24, 48),
                      children: [
                        // Brand mark — the same EcoCast logo as the splash.
                        const Center(child: BrandLogo(size: 72)),
                        const SizedBox(height: 24),
                        Text(
                          isSignIn ? 'Welcome back' : 'Create your account',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: AppFonts.display,
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.5,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          isSignIn
                              ? 'Sign in to continue listening to EchoCast'
                              : 'Join EchoCast and never miss an episode',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14,
                            color: AppColors.zinc400,
                          ),
                        ),
                        const SizedBox(height: 32),

                        // Mode switch
                        Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: AppColors.zinc900.withValues(alpha: 0.6),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: AppColors.glassBorder),
                          ),
                          child: Row(
                            children: [
                              _ModePill(
                                label: 'Sign In',
                                active: isSignIn,
                                onTap: () => setState(
                                  () => _mode = AuthMode.signIn,
                                ),
                              ),
                              _ModePill(
                                label: 'Create Account',
                                active: !isSignIn,
                                onTap: () => setState(
                                  () => _mode = AuthMode.createAccount,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 24),

                        // Continue with Google
                        _SocialButton(
                          icon: Icons.g_mobiledata,
                          iconColor: Colors.black,
                          label: 'Continue with Google',
                          background: Colors.white,
                          foreground: Colors.black,
                          onTap: _busy ? null : () => _social('Google'),
                        ),
                        const SizedBox(height: 12),

                        // Continue with Apple
                        _SocialButton(
                          icon: Icons.apple,
                          iconColor: Colors.white,
                          label: 'Continue with Apple',
                          background: AppColors.zinc900,
                          foreground: AppColors.textPrimary,
                          onTap: _busy ? null : () => _social('Apple'),
                        ),

                        // Divider
                        Padding(
                          padding: EdgeInsets.symmetric(vertical: 24),
                          child: Row(
                            children: [
                              Expanded(
                                child: Divider(
                                  thickness: 0.5,
                                  color: AppColors.zinc800,
                                ),
                              ),
                              Padding(
                                padding: EdgeInsets.symmetric(horizontal: 12),
                                child: Text(
                                  'OR',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 1.5,
                                    color: AppColors.zinc500,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Divider(
                                  thickness: 0.5,
                                  color: AppColors.zinc800,
                                ),
                              ),
                            ],
                          ),
                        ),

                        // Name (create account only)
                        if (!isSignIn) ...[
                          _AuthField(
                            controller: _nameController,
                            icon: Icons.person_outline_rounded,
                            hint: 'Full name',
                            errorText: _nameError,
                            textInputAction: TextInputAction.next,
                          ),
                          const SizedBox(height: 12),
                        ],

                        _AuthField(
                          controller: _emailController,
                          icon: Icons.mail_outline_rounded,
                          hint: 'Email address',
                          errorText: _emailError,
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.next,
                        ),
                        const SizedBox(height: 12),
                        _AuthField(
                          controller: _passwordController,
                          icon: Icons.lock_outline_rounded,
                          hint: 'Password',
                          obscure: _obscurePassword,
                          errorText: _passwordError,
                          textInputAction: isSignIn
                              ? TextInputAction.done
                              : TextInputAction.next,
                          trailing: IconButton(
                            icon: Icon(
                              _obscurePassword
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                              size: 18,
                              color: AppColors.zinc500,
                            ),
                            onPressed: () => setState(
                              () => _obscurePassword = !_obscurePassword,
                            ),
                          ),
                          onSubmitted: isSignIn ? (_) => _submit() : null,
                        ),
                        if (!isSignIn) ...[
                          const SizedBox(height: 12),
                          _AuthField(
                            controller: _confirmController,
                            icon: Icons.lock_outline_rounded,
                            hint: 'Confirm password',
                            obscure: _obscureConfirm,
                            errorText: _confirmError,
                            textInputAction: TextInputAction.done,
                            trailing: IconButton(
                              icon: Icon(
                                _obscureConfirm
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                                size: 18,
                                color: AppColors.zinc500,
                              ),
                              onPressed: () => setState(
                                () => _obscureConfirm = !_obscureConfirm,
                              ),
                            ),
                            onSubmitted: (_) => _submit(),
                          ),
                        ],

                        if (isSignIn) ...[
                          const SizedBox(height: 8),
                          Align(
                            alignment: Alignment.centerRight,
                            child: GestureDetector(
                              onTap: () => context.push(
                                AppRoutes.forgotPassword,
                              ),
                              child: const Text(
                                'Forgot password?',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.purpleLight,
                                ),
                              ),
                            ),
                          ),
                        ],

                        const SizedBox(height: 28),

                        // Primary CTA
                        GestureDetector(
                          onTap: _busy ? null : _submit,
                          child: Container(
                            height: 52,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                              gradient: const LinearGradient(
                                begin: Alignment.centerLeft,
                                end: Alignment.centerRight,
                                colors: [
                                  AppColors.purpleDark,
                                  AppColors.purple,
                                ],
                              ),
                            ),
                            child: Center(
                              child: _busy
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : Text(
                                      isSignIn ? 'Sign In' : 'Create Account',
                                      style: const TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.white,
                                      ),
                                    ),
                            ),
                          ),
                        ),

                        const SizedBox(height: 16),
                        Text(
                          'By continuing you agree to our Terms of Service and Privacy Policy',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 10,
                            height: 1.5,
                            color: AppColors.zinc600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ModePill extends StatelessWidget {
  const _ModePill({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: active ? AppColors.purpleDark : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: active ? Colors.white : AppColors.zinc500,
            ),
          ),
        ),
      ),
    );
  }
}

class _SocialButton extends StatelessWidget {
  const _SocialButton({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.background,
    required this.foreground,
    required this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final Color background;
  final Color foreground;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 52,
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.glassBorder),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 22, color: iconColor),
            const SizedBox(width: 10),
            Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: foreground,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AuthField extends StatelessWidget {
  const _AuthField({
    required this.controller,
    required this.icon,
    required this.hint,
    this.obscure = false,
    this.keyboardType,
    this.textInputAction,
    this.trailing,
    this.onSubmitted,
    this.errorText,
  });

  final TextEditingController controller;
  final IconData icon;
  final String hint;
  final bool obscure;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final Widget? trailing;
  final ValueChanged<String>? onSubmitted;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    final hasError = errorText != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          height: 52,
          decoration: BoxDecoration(
            color: AppColors.zinc900.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: hasError ? AppColors.red : AppColors.zinc800,
            ),
          ),
          child: Row(
            children: [
              const SizedBox(width: 16),
              Icon(icon, size: 18, color: AppColors.zinc500),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: controller,
                  obscureText: obscure,
                  keyboardType: keyboardType,
                  textInputAction: textInputAction,
                  onSubmitted: onSubmitted,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: AppColors.textPrimary,
                  ),
                  decoration: InputDecoration(
                    hintText: hint,
                    hintStyle: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: AppColors.zinc500,
                    ),
                    border: InputBorder.none,
                    isCollapsed: true,
                  ),
                ),
              ),
              ?trailing,
              const SizedBox(width: 4),
            ],
          ),
        ),
        if (hasError) ...[
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.only(left: 4),
            child: Text(
              errorText!,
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
