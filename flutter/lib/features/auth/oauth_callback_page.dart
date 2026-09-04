import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../widgets/brand_logo.dart';

/// Landing page for the OAuth callback (`/auth/callback`).
///
/// When Supabase redirects the browser back from Google / Apple with
/// `?code=…&state=…` (appended after the hash fragment on web), the
/// supabase_flutter SDK picks the credentials up during `Supabase.initialize`
/// and completes the PKCE exchange. This page simply holds a branded spinner
/// for that instant — once the auth stream emits, the router redirects into
/// the shell. It also prevents GoRouter from treating the callback URL as an
/// unmatched route while the exchange is in flight.
class OAuthCallbackPage extends ConsumerWidget {
  const OAuthCallbackPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      backgroundColor: AppColors.darkBackground,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const BrandLogo(size: 64),
            const SizedBox(height: 24),
            Text(
              'Completing sign-in…',
              style: TextStyle(
                fontFamily: 'Satoshi',
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppColors.darkTextSecondary,
              ),
            ),
            const SizedBox(height: 16),
            const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: AppColors.accent,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
