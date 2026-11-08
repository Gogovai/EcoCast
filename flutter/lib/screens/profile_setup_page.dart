import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../core/router/app_routes.dart';
import '../core/theme/app_colors.dart';
import '../core/theme/app_spacing.dart';
import '../core/theme/app_typography.dart';
import '../repositories/authentication_repository.dart';
import '../widgets/brand_logo.dart';

/// ═══════════════════════════════════════════════════════════════════════
/// Podbean-style Profile Setup — post-registration onboarding.
///
/// Steps:
/// 1. Display Name + Bio
/// 2. Avatar upload
/// 3. Interest selection
///
/// Shown after email verification completes.
/// ═══════════════════════════════════════════════════════════════════════

class ProfileSetupPage extends ConsumerStatefulWidget {
  const ProfileSetupPage({super.key});

  @override
  ConsumerState<ProfileSetupPage> createState() => _ProfileSetupPageState();
}

class _ProfileSetupPageState extends ConsumerState<ProfileSetupPage> {
  final _nameController = TextEditingController();
  final _bioController = TextEditingController();
  Uint8List? _avatarBytes;
  String? _avatarExt;
  final Set<String> _selectedInterests = {};
  bool _busy = false;
  int _step = 0; // 0: name, 1: avatar, 2: interests

  static const _interests = [
    'Comedy',
    'True Crime',
    'News',
    'Sports',
    'Business',
    'Health',
    'Education',
    'Music',
    'Technology',
    'Society',
    'Arts',
    'Religion',
    'Kids',
    'Government',
    'History',
    'Science',
    'Travel',
    'Food',
    'Fashion',
    'Nature',
  ];

  @override
  void dispose() {
    _nameController.dispose();
    _bioController.dispose();
    super.dispose();
  }

  Future<void> _pickAvatar() async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 512,
        maxHeight: 512,
      );
      if (picked == null || !mounted) return;
      final name = picked.name.toLowerCase().trim();
      final ext = name.endsWith('.png')
          ? 'png'
          : name.endsWith('.webp')
          ? 'webp'
          : name.endsWith('.jpeg') || name.endsWith('.jpg')
          ? 'jpg'
          : '';
      if (ext.isEmpty) {
        throw StateError('Choose a JPG, PNG or WebP profile image.');
      }
      final bytes = await picked.readAsBytes();
      // Live avatars bucket enforces 5 MiB and JPEG/PNG/WebP MIME only.
      if (bytes.isEmpty || bytes.lengthInBytes > 5 * 1024 * 1024) {
        throw StateError('Profile image must be non-empty and under 5 MB.');
      }
      if (!mounted) return;
      setState(() {
        _avatarBytes = bytes;
        _avatarExt = ext;
      });
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not select profile image: $error')),
      );
    }
  }

  Future<void> _complete() async {
    if (_nameController.text.trim().isEmpty) return;
    setState(() => _busy = true);
    try {
      final notifier = ref.read(authUserProvider.notifier);
      await notifier.updateProfile(
        displayName: _nameController.text.trim(),
        bio: _bioController.text.trim(),
        avatarBytes: _avatarBytes,
        avatarExt: _avatarExt,
      );
      if (mounted) {
        context.go(AppRoutes.home);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Failed to save profile: $e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _next() {
    if (_step < 2) {
      setState(() => _step++);
    } else {
      _complete();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            // ── Top bar ─────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Row(
                children: [
                  if (_step > 0)
                    IconButton(
                      icon: const Icon(Icons.chevron_left, size: 22),
                      color: AppColors.textSecondary,
                      onPressed: () => setState(() => _step--),
                    )
                  else
                    const SizedBox(width: 48),
                  const Spacer(),
                  TextButton(
                    onPressed: _busy ? null : () => context.go(AppRoutes.home),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(96, 48),
                    ),
                    child: const Text(
                      'Skip for now',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textTertiary,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // ── Progress indicator ──────────────────────────────────
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              child: Row(
                children: List.generate(3, (i) {
                  return Expanded(
                    child: Container(
                      height: 3,
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      decoration: BoxDecoration(
                        color: i <= _step
                            ? AppColors.amber
                            : AppColors.surfaceSubtle,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  );
                }),
              ),
            ),

            // ── Content ─────────────────────────────────────────────
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 48),
                children: [
                  if (_step == 0) ..._buildNameStep(),
                  if (_step == 1) ..._buildAvatarStep(),
                  if (_step == 2) ..._buildInterestsStep(),
                ],
              ),
            ),

            // ── Bottom CTA ──────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
              child: SizedBox(
                height: AppSpacing.authButtonHeight,
                width: double.infinity,
                child: FilledButton(
                  onPressed: _busy ? null : _next,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.amber,
                    disabledBackgroundColor: AppColors.amber.withValues(
                      alpha: 0.5,
                    ),
                    foregroundColor: AppColors.onAccent,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(26),
                    ),
                    elevation: 0,
                  ),
                  child: _busy
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColors.onAccent,
                          ),
                        )
                      : Text(
                          _step == 2 ? 'Get Started' : 'Continue',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildNameStep() {
    return [
      const Center(child: BrandLogo(size: 60)),
      const SizedBox(height: 24),
      const Text(
        "What's your name?",
        textAlign: TextAlign.center,
        style: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: 24,
          fontWeight: FontWeight.w700,
          color: AppColors.textPrimary,
        ),
      ),
      const SizedBox(height: 8),
      const Text(
        'This is how others will see you on EcoCast.',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 14, color: AppColors.textSecondary),
      ),
      const SizedBox(height: 32),
      TextField(
        controller: _nameController,
        textCapitalization: TextCapitalization.words,
        style: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          color: AppColors.textPrimary,
        ),
        decoration: InputDecoration(
          hintText: 'Display name',
          hintStyle: const TextStyle(color: AppColors.textTertiary),
          filled: true,
          fillColor: AppColors.surfaceSubtle,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: AppColors.border),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: AppColors.border),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: AppColors.amber, width: 2),
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 16,
          ),
        ),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _bioController,
        maxLines: 3,
        maxLength: 150,
        style: const TextStyle(fontSize: 14, color: AppColors.textPrimary),
        decoration: InputDecoration(
          hintText: 'Add a bio (optional)',
          hintStyle: const TextStyle(color: AppColors.textTertiary),
          filled: true,
          fillColor: AppColors.surfaceSubtle,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: AppColors.border),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: AppColors.border),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: AppColors.amber, width: 2),
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 16,
          ),
        ),
      ),
    ];
  }

  List<Widget> _buildAvatarStep() {
    return [
      const SizedBox(height: 24),
      const Text(
        'Add a Profile Photo',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: 24,
          fontWeight: FontWeight.w700,
          color: AppColors.textPrimary,
        ),
      ),
      const SizedBox(height: 8),
      const Text(
        'Help others recognize you on EcoCast.',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 14, color: AppColors.textSecondary),
      ),
      const SizedBox(height: 40),
      Center(
        child: GestureDetector(
          onTap: _pickAvatar,
          child: Container(
            width: 120,
            height: 120,
            decoration: BoxDecoration(
              color: AppColors.surfaceSubtle,
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.border, width: 2),
            ),
            child: _avatarBytes != null
                ? ClipOval(
                    child: Image.memory(_avatarBytes!, fit: BoxFit.cover),
                  )
                : const Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.camera_alt_outlined,
                        size: 32,
                        color: AppColors.textTertiary,
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Add Photo',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textTertiary,
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    ];
  }

  List<Widget> _buildInterestsStep() {
    return [
      const SizedBox(height: 24),
      const Text(
        'Pick Your Interests',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: 24,
          fontWeight: FontWeight.w700,
          color: AppColors.textPrimary,
        ),
      ),
      const SizedBox(height: 8),
      const Text(
        'Choose at least 3 to personalize your feed.',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 14, color: AppColors.textSecondary),
      ),
      const SizedBox(height: 32),
      Wrap(
        spacing: 10,
        runSpacing: 10,
        children: _interests.map((interest) {
          final selected = _selectedInterests.contains(interest);
          return GestureDetector(
            onTap: () {
              setState(() {
                if (selected) {
                  _selectedInterests.remove(interest);
                } else {
                  _selectedInterests.add(interest);
                }
              });
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              decoration: BoxDecoration(
                color: selected ? AppColors.amber : AppColors.surfaceSubtle,
                borderRadius: BorderRadius.circular(26),
                border: Border.all(
                  color: selected ? AppColors.amber : AppColors.border,
                ),
              ),
              child: Text(
                interest,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: selected ? AppColors.onAccent : AppColors.textPrimary,
                ),
              ),
            ),
          );
        }).toList(),
      ),
    ];
  }
}
