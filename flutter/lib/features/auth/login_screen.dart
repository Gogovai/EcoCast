import '../../core/widgets/skeleton.dart';

import 'package:flutter/material.dart';
import '../../widgets/brand_logo.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/app_routes.dart';
import '../../core/widgets/google_logo.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/auth_errors.dart';
import '../../repositories/authentication_repository.dart';
import 'auth_design_tokens.dart';

/// Log In screen — UXMagic layout with EcoCast theme.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _loading = false;
  bool _googleLoading = false;
  bool _obscurePassword = true;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (_loading || _googleLoading) return;
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    if (email.isEmpty ||
        password.isEmpty ||
        !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a valid email and password')),
      );
      return;
    }
    setState(() => _loading = true);
    try {
      await ref
          .read(authUserProvider.notifier)
          .signInWithEmail(email: email, password: password);
    } catch (e) {
      if (mounted) {
        final message = AuthErrors.map(e);
        if (message.isNotEmpty) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text('Sign in failed: $message')));
        }
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _signInWithGoogle() async {
    if (_googleLoading || _loading) return;
    setState(() => _googleLoading = true);
    try {
      await ref.read(authUserProvider.notifier).signInWithGoogle();
    } catch (error) {
      if (mounted) {
        final message = AuthErrors.map(error);
        if (message.isNotEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Google sign-in failed: $message')),
          );
        }
      }
    } finally {
      if (mounted) setState(() => _googleLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AuthT.bg,
      body: SafeArea(
        child: Align(
          alignment: MediaQuery.sizeOf(context).width >= 700
              ? Alignment.center
              : Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 408),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 28, 24, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Back button
                  Stack(
                    alignment: Alignment.center,
                    children: [
                      const BrandLogo(size: 40),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: IconButton(
                          tooltip: 'Back',
                          icon: const Icon(Icons.arrow_back, size: 20, color: AuthT.textPrimary),
                          onPressed: () => context.canPop() ? context.pop() : context.go(AppRoutes.welcome),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  // Title
                  const Text('Welcome back', style: AuthT.headline),
                  const SizedBox(height: 8),
                  // Subtitle
                  const Text(
                    'Log in to pick up where you left off.',
                    style: AuthT.subtitle,
                  ),
                  const SizedBox(height: 24),
                  // Email field
                  const Text('Email', style: AuthT.label),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _emailController,
                    autofillHints: const [AutofillHints.email],
                    textInputAction: TextInputAction.next,
                    keyboardType: TextInputType.emailAddress,
                    style: AuthT.inputText,
                    decoration: AuthT.inputDec(hint: 'alex@example.com'),
                  ),
                  const SizedBox(height: AppSpacing.l),
                  // Password field
                  const Text('Password', style: AuthT.label),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _passwordController,
                    autofillHints: const [AutofillHints.password],
                    obscureText: _obscurePassword,
                    style: AuthT.inputText,
                    decoration: AuthT.inputDec(hint: 'Your password').copyWith(
                      suffixIcon: IconButton(
                        tooltip: _obscurePassword
                            ? 'Show password'
                            : 'Hide password',
                        icon: Icon(
                          _obscurePassword
                              ? Icons.visibility_off
                              : Icons.visibility,
                          size: 20,
                          color: AuthT.textSecondary,
                        ),
                        onPressed: () => setState(
                          () => _obscurePassword = !_obscurePassword,
                        ),
                      ),
                    ),
                    onSubmitted: (_) => _login(),
                  ),
                  const SizedBox(height: AppSpacing.m),
                  // Forgot password
                  Align(
                    alignment: Alignment.centerLeft,
                    child: GestureDetector(
                      onTap: () => context.push(AppRoutes.forgotPassword),
                      child: Text(
                        'Forgot password?',
                        style: AuthT.bodyBold.copyWith(
                          color: AuthT.primaryText,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.l),
                  // Login button
                  Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: _loading || _googleLoading ? null : _login,
                      borderRadius: BorderRadius.circular(10),
                      child: Ink(
                        height: 46,
                        decoration: AuthT.primaryBtnDec(),
                        child: Center(
                          child: _loading
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: SkeletonBusy(),
                                )
                              : Text(
                                  'Log in',
                                  style: AuthT.bodyBold.copyWith(
                                    color: AuthT.bg,
                                  ),
                                ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.l),
                  const Center(
                    child: Text('Or continue with', style: AuthT.subtitle),
                  ),
                  const SizedBox(height: AppSpacing.m),
                  Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: _loading || _googleLoading
                          ? null
                          : _signInWithGoogle,
                      borderRadius: BorderRadius.circular(10),
                      child: Ink(
                        height: 46,
                        decoration: AuthT.googleBtnDec(),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const GoogleLogo(size: 20),
                            const SizedBox(width: AppSpacing.m),
                            Flexible(
                              child: Text(
                                _googleLoading
                                    ? 'Connecting…'
                                    : 'Continue with Google',
                                style: AuthT.bodyBold,
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  // Footer
                  Wrap(
                    alignment: WrapAlignment.center,
                    children: [
                      const Text('New to EcoCast? ', style: AuthT.subtitle),
                      GestureDetector(
                        onTap: () => context.push(AppRoutes.register),
                        child: Text(
                          'Create account',
                          style: AuthT.bodyBold.copyWith(
                            color: AuthT.primaryText,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
