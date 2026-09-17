import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/router/app_routes.dart';
import '../repositories/authentication_repository.dart';
import '../responsive/responsive.dart';
import '../theme/app_theme.dart';
import '../widgets/auth_provider_icon.dart';
import '../widgets/brand_logo.dart';
import '../widgets/common.dart';

/// Sign In / Create Account screen in the EcoCast design language.
///
/// Uses the shared Supabase auth repository for email/password and OAuth.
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
          : (password.length < 6 ? 'Password must be at least 6 characters' : null);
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
        _snack('Account created — welcome!');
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
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                child: Row(
                  children: [
                    GlassIconButton(
                      icon: Icons.chevron_left,
                      iconSize: 20,
                      color: AppColors.textSecondary,
                      onTap: () => context.canPop()
                          ? context.pop()
                          : context.go(AppRoutes.home),
                    ),
                    const Spacer(),
                    Text(
                      'EcoCast',
                      style: TextStyle(
                        fontFamily: AppFonts.display,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(width: 40),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(24, 28, 24, 48),
                  children: [
                    const Center(child: BrandLogo(size: 64)),
                    const SizedBox(height: 20),
                    Text(
                      isSignIn ? 'Welcome back' : 'Create your account',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: AppFonts.display,
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.6,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 7),
                    Text(
                      isSignIn
                          ? 'Sign in to continue listening to EcoCast'
                          : 'Join EcoCast and never miss an episode',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.4,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 28),
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceSubtle,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.cardBorder),
                      ),
                      child: Row(
                        children: [
                          _ModePill(
                            label: 'Sign In',
                            active: isSignIn,
                            onTap: () => setState(() => _mode = AuthMode.signIn),
                          ),
                          _ModePill(
                            label: 'Create Account',
                            active: !isSignIn,
                            onTap: () => setState(() => _mode = AuthMode.createAccount),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    _SocialButton(
                      provider: AuthProvider.google,
                      label: 'Continue with Google',
                      onTap: _busy ? null : () => _social('Google'),
                    ),
                    const SizedBox(height: 10),
                    _SocialButton(
                      provider: AuthProvider.apple,
                      label: 'Continue with Apple',
                      onTap: _busy ? null : () => _social('Apple'),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 22),
                      child: Row(
                        children: [
                          Expanded(child: Divider(color: AppColors.divider, height: 1)),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: Text(
                              'OR',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.5,
                                color: AppColors.textTertiary,
                              ),
                            ),
                          ),
                          Expanded(child: Divider(color: AppColors.divider, height: 1)),
                        ],
                      ),
                    ),
                    if (!isSignIn) ...[
                      _AuthField(
                        controller: _nameController,
                        icon: Icons.person_outline_rounded,
                        label: 'Full name',
                        errorText: _nameError,
                        textInputAction: TextInputAction.next,
                      ),
                      const SizedBox(height: 13),
                    ],
                    _AuthField(
                      controller: _emailController,
                      icon: Icons.mail_outline_rounded,
                      label: 'Email address',
                      errorText: _emailError,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                    ),
                    const SizedBox(height: 13),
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
                    if (!isSignIn) ...[
                      const SizedBox(height: 13),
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
                    if (isSignIn) ...[
                      const SizedBox(height: 10),
                      Align(
                        alignment: Alignment.centerRight,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () => context.push(AppRoutes.forgotPassword),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 2),
                            child: Text(
                              'Forgot password?',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: AppColors.evergreen,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                    SizedBox(
                      height: 54,
                      child: FilledButton(
                        onPressed: _busy ? null : _submit,
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.evergreen,
                          disabledBackgroundColor: AppColors.evergreen.withValues(alpha: 0.55),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(15),
                          ),
                          elevation: 0,
                        ),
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

class _ModePill extends StatelessWidget {
  const _ModePill({required this.label, required this.active, required this.onTap});

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            padding: const EdgeInsets.symmetric(vertical: 11),
            decoration: BoxDecoration(
              color: active ? AppColors.evergreen : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: active ? Colors.white : AppColors.textTertiary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SocialButton extends StatelessWidget {
  const _SocialButton({required this.provider, required this.label, required this.onTap});

  final AuthProvider provider;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final foreground = AppColors.textPrimary;
    return SizedBox(
      height: 56,
      child: OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          foregroundColor: foreground,
          backgroundColor: AppColors.surface,
          side: BorderSide(color: AppColors.border, width: 1),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
          padding: const EdgeInsets.symmetric(horizontal: 20),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: AuthProviderIcon(provider, size: 21),
            ),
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
        ? AppColors.red
        : focused
            ? AppColors.evergreen
            : AppColors.border;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          height: 58,
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(15),
            border: Border.all(
              color: borderColor,
              width: focused || hasError ? 1.25 : 1,
            ),
            boxShadow: focused && !hasError
                ? [
                    BoxShadow(
                      color: AppColors.evergreen.withValues(alpha: 0.10),
                      blurRadius: 12,
                      spreadRadius: 1,
                    ),
                  ]
                : null,
          ),
          child: Row(
            children: [
              const SizedBox(width: 15),
              AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: (focused ? AppColors.evergreen : AppColors.textTertiary)
                      .withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  widget.icon,
                  size: 17,
                  color: focused ? AppColors.evergreen : AppColors.textTertiary,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: TextField(
                  controller: widget.controller,
                  focusNode: _focusNode,
                  obscureText: widget.obscure,
                  keyboardType: widget.keyboardType,
                  textInputAction: widget.textInputAction,
                  onSubmitted: widget.onSubmitted,
                  style: TextStyle(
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
                      color: focused ? AppColors.evergreen : AppColors.textTertiary,
                    ),
                    floatingLabelStyle: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: focused ? AppColors.evergreen : AppColors.textSecondary,
                    ),
                    hintText: focused || hasText ? null : 'Enter ${widget.label.toLowerCase()}',
                    hintStyle: TextStyle(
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
