import '../../core/widgets/skeleton.dart';

import 'package:flutter/material.dart';
import '../../widgets/brand_logo.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/app_routes.dart';
import '../../core/theme/app_spacing.dart';
import '../../repositories/authentication_repository.dart';
import '../../core/utils/auth_errors.dart';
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
      await ref
          .read(authUserProvider.notifier)
          .signUpWithEmail(email: email, password: password, fullName: name);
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
                  const Text('Create your account', style: AuthT.headline),
                  const SizedBox(height: 8),
                  // Subtitle
                  const Text(
                    'Make your place in the EcoCast community.',
                    style: AuthT.subtitle,
                  ),
                  const SizedBox(height: 28),
                  // Name field
                  const Text('Name', style: AuthT.label),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _nameController,
                    autofillHints: const [AutofillHints.name],
                    textInputAction: TextInputAction.next,
                    style: AuthT.inputText,
                    decoration: AuthT.inputDec(hint: 'Alex Rivera'),
                  ),
                  const SizedBox(height: AppSpacing.m),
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
                  const SizedBox(height: AppSpacing.m),
                  // Password field
                  const Text('Password', style: AuthT.label),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _passwordController,
                    autofillHints: const [AutofillHints.newPassword],
                    obscureText: _obscurePassword,
                    style: AuthT.inputText,
                    decoration: AuthT.inputDec(hint: 'At least 8 characters')
                        .copyWith(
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
                    onSubmitted: (_) => _register(),
                  ),
                  const SizedBox(height: 28),
                  // Create account button
                  Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: _loading ? null : _register,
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
                                  'Create account',
                                  style: AuthT.bodyBold.copyWith(
                                    color: AuthT.bg,
                                  ),
                                ),
                        ),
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
        ),
      ),
    );
  }
}
