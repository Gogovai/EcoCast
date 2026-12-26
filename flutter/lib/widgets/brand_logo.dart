import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// EcoMic, shared across authentication, onboarding, splash and Discover.
class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key, this.size = 80, this.glow = false});

  final double size;
  final bool glow;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(size * .22),
    child: SvgPicture.asset(
      'assets/icons/ecocast.svg',
      width: size,
      height: size,
      semanticsLabel: 'EcoCast',
    ),
  );
}
