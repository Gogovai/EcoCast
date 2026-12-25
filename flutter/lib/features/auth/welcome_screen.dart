import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/link.dart';

import '../../core/router/app_routes.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_radius.dart';
import '../../core/widgets/google_logo.dart';
import '../../widgets/brand_logo.dart';
import '../../repositories/authentication_repository.dart';
import 'auth_design_tokens.dart';

/// Welcome screen — UXMagic layout with EcoCast theme and logo.
class WelcomeScreen extends ConsumerStatefulWidget {
  const WelcomeScreen({super.key});

  @override
  ConsumerState<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends ConsumerState<WelcomeScreen> {
  bool _googleLoading = false;

  Future<void> _signInWithGoogle() async {
    if (_googleLoading) return;
    setState(() => _googleLoading = true);
    try {
      await ref.read(authUserProvider.notifier).signInWithGoogle();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Something went wrong. Please try again.')));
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
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: IntrinsicHeight(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 40, 24, 32),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Center(child: BrandLogo(size: 56)),
                      const SizedBox(height: 40),
                      const Text(
                        'WELCOME TO ECOCAST',
                        textAlign: TextAlign.center,
                        style: AuthT.eyebrow,
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Listen closer. Join the conversation.',
                        textAlign: TextAlign.center,
                        style: AuthT.headline,
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Find stories that move you, follow trusted creators, and step into live audio rooms.',
                        textAlign: TextAlign.center,
                        style: AuthT.subtitle,
                      ),
                      const Spacer(),
                      _PrimaryButton(
                        label: 'Create account',
                        onPressed: () => context.push(AppRoutes.register),
                      ),
                      const SizedBox(height: AppSpacing.m),
                      _SecondaryButton(
                        label: 'Log in',
                        onPressed: () => context.push(AppRoutes.login),
                      ),
                      const SizedBox(height: AppSpacing.m),
                      _GoogleButton(
                        loading: _googleLoading,
                        onPressed: _signInWithGoogle,
                      ),
                      const SizedBox(height: AppSpacing.l),
                      const Center(
                        child: Text(
                          'By continuing, you agree to the EcoCast policies below.',
                          textAlign: TextAlign.center,
                          style: AuthT.caption,
                        ),
                      ),
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: AppSpacing.s,
                        children: [
                          Link(
                            uri: Uri.https('ecocast.vercel.app', '/terms.html'),
                            target: LinkTarget.blank,
                            builder: (context, followLink) => TextButton(
                              onPressed: followLink,
                              child: const Text('Terms of Service'),
                            ),
                          ),
                          Link(
                            uri: Uri.https('ecocast.vercel.app', '/privacy.html'),
                            target: LinkTarget.blank,
                            builder: (context, followLink) => TextButton(
                              onPressed: followLink,
                              child: const Text('Privacy Policy'),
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
        ),
      ),
    );
  }
}

// ─── Buttons ────────────────────────────────────────────────
//
// Use Material InkWell instead of a bare GestureDetector for proper mouse,
// touch, keyboard activation and button semantics on Flutter Web.
class _PrimaryButton extends StatelessWidget {
  const _PrimaryButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(AppRadius.l),
        child: Ink(
          height: 48,
          decoration: AuthT.primaryBtnDec(),
          child: Center(
            child: Text(
              label,
              style: AuthT.bodyBold.copyWith(color: AuthT.bg),
            ),
          ),
        ),
      ),
    );
  }
}

class _SecondaryButton extends StatelessWidget {
  const _SecondaryButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(AppRadius.l),
        child: Ink(
          height: 48,
          decoration: AuthT.secondaryBtnDec(),
          child: Center(child: Text(label, style: AuthT.bodyBold)),
        ),
      ),
    );
  }
}

class _GoogleButton extends StatelessWidget {
  const _GoogleButton({required this.loading, required this.onPressed});

  final bool loading;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: loading ? null : onPressed,
        borderRadius: BorderRadius.circular(AppRadius.l),
        child: Ink(
          height: 48,
          decoration: AuthT.googleBtnDec(),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const GoogleLogo(size: 20),
              const SizedBox(width: AppSpacing.m),
              Text(
                loading ? 'Connecting…' : 'Continue with Google',
                style: AuthT.bodyBold,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
