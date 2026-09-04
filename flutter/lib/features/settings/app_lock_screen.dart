import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';

import '../../core/constants/app_constants.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_gradients.dart';
import '../../core/theme/app_shadows.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/services/app_lock_repository.dart';

/// Apple-style glass lock screen shown while the app lock is armed.
///
/// Owns its PIN entry state: dots fill as digits are typed, a wrong PIN
/// shakes the dots and clears the buffer, and (when enabled) a fingerprint
/// button triggers [LocalAuthentication]. On success [onUnlocked] is called
/// and the gate lifts.
class AppLockScreen extends ConsumerStatefulWidget {
  const AppLockScreen({
    super.key,
    required this.onUnlocked,
    this.allowBiometric = false,
  });

  final VoidCallback onUnlocked;
  final bool allowBiometric;

  @override
  ConsumerState<AppLockScreen> createState() => _AppLockScreenState();
}

class _AppLockScreenState extends ConsumerState<AppLockScreen>
    with SingleTickerProviderStateMixin {
  static const int _pinLength = 4;

  final List<int> _digits = [];
  bool _error = false;
  bool _busy = false;
  late final AnimationController _shake;
  late final Animation<double> _shakeOffset;

  @override
  void initState() {
    super.initState();
    _shake = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
    _shakeOffset = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0, end: -14), weight: 1),
      TweenSequenceItem(tween: Tween(begin: -14, end: 12), weight: 2),
      TweenSequenceItem(tween: Tween(begin: 12, end: -8), weight: 2),
      TweenSequenceItem(tween: Tween(begin: -8, end: 6), weight: 2),
      TweenSequenceItem(tween: Tween(begin: 6, end: 0), weight: 1),
    ]).animate(_shake);
  }

  @override
  void dispose() {
    _shake.dispose();
    super.dispose();
  }

  Future<void> _pressDigit(int digit) async {
    if (_busy) return;
    HapticFeedback.selectionClick();
    final next = [..._digits, digit];
    if (next.length < _pinLength) {
      setState(() {
        _error = false;
        _digits.add(digit);
      });
      return;
    }

    // Full PIN entered — verify.
    setState(() {
      _error = false;
      _busy = true;
      _digits.add(digit);
    });
    final pin = next.join();
    final ok = await ref.read(appLockRepositoryProvider).verifyPin(pin);
    if (!mounted) return;
    if (ok) {
      HapticFeedback.heavyImpact();
      widget.onUnlocked();
      return;
    }
    HapticFeedback.vibrate();
    setState(() {
      _busy = false;
      _digits.clear();
      _error = true;
    });
    _shake.forward(from: 0);
  }

  void _backspace() {
    if (_busy || _digits.isEmpty) return;
    HapticFeedback.lightImpact();
    setState(() {
      _error = false;
      _digits.removeLast();
    });
  }

  Future<void> _tryBiometric() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final auth = LocalAuthentication();
      final available = await auth.isDeviceSupported();
      if (!available) {
        setState(() => _busy = false);
        return;
      }
      final ok = await auth.authenticate(
        localizedReason: 'Unlock EchoCast',
        biometricOnly: true,
        persistAcrossBackgrounding: true,
      );
      if (!mounted) return;
      if (ok) {
        HapticFeedback.heavyImpact();
        widget.onUnlocked();
        return;
      }
      setState(() => _busy = false);
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final background =
        AppColors.background;
    final text =
        AppColors.textPrimary;
    final muted =
        AppColors.textSecondary;

    return Scaffold(
      backgroundColor: background,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppConstants.phoneShellMaxWidth,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // ── Brand mark ────────────────────────────────────
                Container(
                  width: 76,
                  height: 76,
                  decoration: BoxDecoration(
                    gradient: AppGradients.primary,
                    shape: BoxShape.circle,
                    boxShadow: AppShadows.buttonSmall(AppColors.eco),
                  ),
                  child: const Icon(
                    Icons.mic_rounded,
                    color: Colors.white,
                    size: 38,
                  ),
                ),
                const SizedBox(height: AppSpacing.l),
                Text(
                  AppConstants.appName,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.titleM,
                    fontWeight: FontWeight.w800,
                    letterSpacing: AppTypography.trackingTight,
                    color: text,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Enter your PIN to unlock',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.meta,
                    color: muted,
                  ),
                ),
                const SizedBox(height: AppSpacing.xxl),

                // ── PIN dots (shake on error) ─────────────────────
                AnimatedBuilder(
                  animation: _shakeOffset,
                  builder: (context, child) => Transform.translate(
                    offset: Offset(_shakeOffset.value, 0),
                    child: child,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < _pinLength; i++) ...[
                        if (i > 0) const SizedBox(width: AppSpacing.l),
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          curve: Curves.easeOut,
                          width: 18,
                          height: 18,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: i < _digits.length
                                ? AppColors.accent
                                : (isDark
                                    ? Colors.white.withValues(alpha: 0.18)
                                    : Colors.black.withValues(alpha: 0.12)),
                            border: Border.all(
                              color: i < _digits.length
                                  ? Colors.transparent
                                  : (isDark
                                      ? Colors.white.withValues(alpha: 0.25)
                                      : Colors.black.withValues(alpha: 0.18)),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.m),
                SizedBox(
                  height: 18,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    child: _error
                        ? Text(
                            'Wrong PIN — try again',
                            key: const ValueKey('error'),
                            style: TextStyle(
                              fontFamily: AppTypography.fontFamily,
                              fontSize: AppTypography.caption,
                              fontWeight: FontWeight.w600,
                              color: AppColors.coral,
                            ),
                          )
                        : const SizedBox.shrink(key: ValueKey('ok')),
                  ),
                ),
                const SizedBox(height: AppSpacing.l),

                // ── Numpad ────────────────────────────────────────
                _Numpad(
                  onDigit: _pressDigit,
                  onBackspace: _backspace,
                  onBiometric:
                      widget.allowBiometric ? _tryBiometric : null,
                  busy: _busy,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Glass 3×4 keypad (1–9, biometric, 0, backspace).
class _Numpad extends StatelessWidget {
  const _Numpad({
    required this.onDigit,
    required this.onBackspace,
    required this.onBiometric,
    required this.busy,
  });

  final ValueChanged<int> onDigit;
  final VoidCallback onBackspace;
  final VoidCallback? onBiometric;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    Widget key(Widget child, {VoidCallback? onTap, String? label}) {
      return Semantics(
        label: label,
        button: true,
        child: GestureDetector(
          onTap: busy ? null : onTap,
          behavior: HitTestBehavior.opaque,
          child: Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.07)
                  : Colors.black.withValues(alpha: 0.05),
              shape: BoxShape.circle,
              border: Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.1)
                    : Colors.black.withValues(alpha: 0.07),
              ),
            ),
            child: Center(child: child),
          ),
        ),
      );
    }

    Widget digitKey(int d) => key(
          Text(
            '$d',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: 26,
              fontWeight: FontWeight.w600,
              color: isDark
                  ? AppColors.darkTextPrimary
                  : AppColors.lightTextPrimary,
            ),
          ),
          onTap: () => onDigit(d),
          label: 'Enter $d',
        );

    Widget row(List<Widget> children) => Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.m),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) const SizedBox(width: AppSpacing.l),
                children[i],
              ],
            ],
          ),
        );

    return Column(
      children: [
        row([digitKey(1), digitKey(2), digitKey(3)]),
        row([digitKey(4), digitKey(5), digitKey(6)]),
        row([digitKey(7), digitKey(8), digitKey(9)]),
        row([
          key(
            onBiometric != null
                ? Icon(
                    Icons.fingerprint_rounded,
                    color: AppColors.eco,
                    size: 30,
                  )
                : const SizedBox.shrink(),
            onTap: onBiometric,
            label: 'Use biometrics',
          ),
          digitKey(0),
          key(
            Icon(
              Icons.backspace_outlined,
              color: isDark
                  ? AppColors.darkTextSecondary
                  : AppColors.lightTextSecondary,
              size: 26,
            ),
            onTap: onBackspace,
            label: 'Delete',
          ),
        ]),
      ],
    );
  }
}
