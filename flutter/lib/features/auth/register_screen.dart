import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../repositories/authentication_repository.dart';
import '../../../core/utils/auth_errors.dart';
import 'auth_design_tokens.dart';

/// Create Account screen — UXMagic layout with EcoCast theme.
class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _loading = false;
  bool _obscurePassword = true;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _register() async {
    if (_loading) return;
    final name = _nameController.text.trim();
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    if (name.isEmpty || email.isEmpty || password.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please fill in all fields')),
      );
      return;
    }
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a valid email address')),
      );
      return;
    }
    if (password.length < 8) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Password must be at least 8 characters')),
      );
      return;
    }
    setState(() => _loading = true);
    try {
      await ref.read(authUserProvider.notifier).signUpWithEmail(email: email, password: password, fullName: name);
      if (mounted) {
        context.push(AppRoutes.emailVerification, extra: email);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Sign up failed: ${AuthErrors.map(e)}')),
        );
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
              const Text('Create your account', style: AuthT.headline),
              const SizedBox(height: 8),
              // Subtitle
              const Text('Make your place in the EcoCast community.', style: AuthT.subtitle),
              const SizedBox(height: 28),
              // Name field
              const Text('Name', style: AuthT.label),
              const SizedBox(height: 8),
              TextField(
                controller: _nameController,
                style: AuthT.inputText,
                decoration: AuthT.inputDec(hint: 'Alex Rivera'),
              ),
              const SizedBox(height: AppSpacing.m),
              // Email field
              const Text('Email', style: AuthT.label),
              const SizedBox(height: 8),
              TextField(
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                style: AuthT.inputText,
                decoration: AuthT.inputDec(hint: 'alex@example.com'),
              ),
              const SizedBox(height: AppSpacing.m),
              // Password field
              const Text('Password', style: AuthT.label),
              const SizedBox(height: 8),
              TextField(
                controller: _passwordController,
                obscureText: _obscurePassword,
                style: AuthT.inputText,
                decoration: AuthT.inputDec(hint: 'At least 8 characters').copyWith(
                  suffixIcon: IconButton(
                    icon: Icon(
                      _obscurePassword ? Icons.visibility_off : Icons.visibility,
                      size: 20,
                      color: AuthT.textSecondary,
                    ),
                    onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                  ),
                ),
                onSubmitted: (_) => _register(),
              ),
              const SizedBox(height: 28),
              // Create account button
              GestureDetector(
                onTap: _register,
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
                        : Text('Create account', style: AuthT.bodyBold.copyWith(color: AuthT.bg)),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.l),
              // Legal footer
              const Text(
                "By creating an account, you agree to EcoCast's Terms and Privacy Policy.",
                textAlign: TextAlign.center,
                style: AuthT.caption,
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
        const SnackBar(content: Text('Enter a valid email address')),
      );
      return;
    }
    if (password.length < 8) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Password must be at least 8 characters')),
      );
      return;
    }
    setState(() => _loading = true);
    try {
      await ref.read(authUserProvider.notifier).signUpWithEmail(email: email, password: password, fullName: name);
      if (mounted) {
        context.push(AppRoutes.emailVerification, extra: email);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Sign up failed: ${AuthErrors.map(e)}')),
        );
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
              const Text('Create your account', style: AuthT.headline),
              const SizedBox(height: 8),
              // Subtitle
              const Text('Make your place in the EcoCast community.', style: AuthT.subtitle),
              const SizedBox(height: 28),
              // Name field
              const Text('Name', style: AuthT.label),
              const SizedBox(height: 8),
              TextField(
                controller: _nameController,
                style: AuthT.inputText,
                decoration: AuthT.inputDec(hint: 'Alex Rivera'),
              ),
              const SizedBox(height: AppSpacing.m),
              // Email field
              const Text('Email', style: AuthT.label),
              const SizedBox(height: 8),
              TextField(
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                style: AuthT.inputText,
                decoration: AuthT.inputDec(hint: 'alex@example.com'),
              ),
              const SizedBox(height: AppSpacing.m),
              // Password field
              const Text('Password', style: AuthT.label),
              const SizedBox(height: 8),
              TextField(
                controller: _passwordController,
                obscureText: _obscurePassword,
                style: AuthT.inputText,
                decoration: AuthT.inputDec(hint: 'At least 8 characters').copyWith(
                  suffixIcon: IconButton(
                    icon: Icon(
                      _obscurePassword ? Icons.visibility_off : Icons.visibility,
                      size: 20,
                      color: AuthT.textSecondary,
                    ),
                    onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                  ),
                ),
                onSubmitted: (_) => _register(),
              ),
              const SizedBox(height: 28),
              // Create account button
              GestureDetector(
                onTap: _register,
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
                        : Text('Create account', style: AuthT.bodyBold.copyWith(color: AuthT.bg)),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.l),
              // Legal footer
              const Text(
                "By creating an account, you agree to EcoCast's Terms and Privacy Policy.",
                textAlign: TextAlign.center,
                style: AuthT.caption,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
