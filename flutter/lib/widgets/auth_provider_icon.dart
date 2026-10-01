import 'package:flutter/material.dart';

import '../core/widgets/google_logo.dart';

/// Platform-provider marks used by the authentication surface.
enum AuthProvider { google }

class AuthProviderIcon extends StatelessWidget {
  const AuthProviderIcon(
    this.provider, {
    super.key,
    this.size = 22,
    this.color,
  });

  final AuthProvider provider;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return GoogleLogo(size: size, color: color);
  }
}
