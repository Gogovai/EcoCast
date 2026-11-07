import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/auth_errors.dart';
import '../../../repositories/authentication_repository.dart';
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
  bool _obscurePassword = true;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (_loading) return;
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    if (email.isEmpty || password.isEmpty ||
        !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a valid email and password')),
      );
      return;
    }
    setState(() => _loading = true);
    try {
      await ref.read(authUserProvider.notifier).signInWithEmail(email: email, password: password);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Signed in — welcome back!')),
        );
      }
    } catch (e) {
      if (mounted) {
        final message = AuthErrors.map(e);
        if (message.isNotEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Sign in failed: $message')),
          );
        }
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AuthT.bg,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Back button
              Align(
                alignment: Alignment.centerLeft,
                child: GestureDetector(
                  onTap: () => context.pop(),
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: AuthT.circleBtnDec(),
                    child: const Icon(Icons.arrow_back, size: 20, color: AuthT.textPrimary),
                  ),
                ),
              ),
              const SizedBox(height: 32),
              // Title
              const Text('Welcome back', style: AuthT.headline),
              const SizedBox(height: 8),
              // Subtitle
              const Text('Log in to pick up where you left off.', style: AuthT.subtitle),
              const SizedBox(height: 32),
              // Email field
              const Text('Email', style: AuthT.label),
              const SizedBox(height: 8),
              TextField(
                controller: _emailController,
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
                obscureText: _obscurePassword,
                style: AuthT.inputText,
                decoration: AuthT.inputDec(hint: 'Your password').copyWith(
                  suffixIcon: IconButton(
                    icon: Icon(
                      _obscurePassword ? Icons.visibility_off : Icons.visibility,
                      size: 20,
                      color: AuthT.textSecondary,
                    ),
                    onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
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
                  child: Text('Forgot password?', style: AuthT.bodyBold.copyWith(color: AuthT.primaryText)),
                ),
              ),
              const SizedBox(height: AppSpacing.l),
              // Login button
              GestureDetector(
                onTap: _login,
                child: Container(
                  height: 48,
                  decoration: AuthT.primaryBtnDec(),
                  child: Center(
                    child: _loading
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2, color: AuthT.bg),
                          )
                        : Text('Log in', style: AuthT.bodyBold.copyWith(color: AuthT.bg)),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              // Footer
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text('New to EcoCast? ', style: AuthT.subtitle),
                  GestureDetector(
                    onTap: () => context.push(AppRoutes.register),
                    child: Text('Create account', style: AuthT.bodyBold.copyWith(color: AuthT.primaryText)),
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
).hasMatch(email)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a valid email and password')),
      );
      return;
    }
    setState(() => _loading = true);
    try {
      await ref.read(authUserProvider.notifier).signInWithEmail(email: email, password: password);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Signed in — welcome back!')),
        );
      }
    } catch (e) {
      if (mounted) {
        final message = AuthErrors.map(e);
        if (message.isNotEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Sign in failed: $message')),
          );
        }
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AuthT.bg,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Back button
              Align(
                alignment: Alignment.centerLeft,
                child: GestureDetector(
                  onTap: () => context.pop(),
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: AuthT.circleBtnDec(),
                    child: const Icon(Icons.arrow_back, size: 20, color: AuthT.textPrimary),
                  ),
                ),
              ),
              const SizedBox(height: 32),
              // Title
              const Text('Welcome back', style: AuthT.headline),
              const SizedBox(height: 8),
              // Subtitle
              const Text('Log in to pick up where you left off.', style: AuthT.subtitle),
              const SizedBox(height: 32),
              // Email field
              const Text('Email', style: AuthT.label),
              const SizedBox(height: 8),
              TextField(
                controller: _emailController,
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
                obscureText: _obscurePassword,
                style: AuthT.inputText,
                decoration: AuthT.inputDec(hint: 'Your password').copyWith(
                  suffixIcon: IconButton(
                    icon: Icon(
                      _obscurePassword ? Icons.visibility_off : Icons.visibility,
                      size: 20,
                      color: AuthT.textSecondary,
                    ),
                    onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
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
                  child: Text('Forgot password?', style: AuthT.bodyBold.copyWith(color: AuthT.primaryText)),
                ),
              ),
              const SizedBox(height: AppSpacing.l),
              // Login button
              GestureDetector(
                onTap: _login,
                child: Container(
                  height: 48,
                  decoration: AuthT.primaryBtnDec(),
                  child: Center(
                    child: _loading
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2, color: AuthT.bg),
                          )
                        : Text('Log in', style: AuthT.bodyBold.copyWith(color: AuthT.bg)),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              // Footer
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text('New to EcoCast? ', style: AuthT.subtitle),
                  GestureDetector(
                    onTap: () => context.push(AppRoutes.register),
                    child: Text('Create account', style: AuthT.bodyBold.copyWith(color: AuthT.primaryText)),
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
