import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_inputs.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/skeleton.dart';
import '../creator/creator_profile_data.dart';
import 'avatar_crop_dialog.dart';
import '../home/home_provider.dart';
import '../../repositories/authentication_repository.dart';
import '../../repositories/creator_profile_repository.dart';

/// Full-screen Podbean-style Edit Profile page.
///
/// Replaces the old dialog-based edit flow with a dedicated page that gives
/// the user more room and a polished dark-mode social-links section.
class ProfileEditPage extends ConsumerStatefulWidget {
  const ProfileEditPage({super.key});

  @override
  ConsumerState<ProfileEditPage> createState() => _ProfileEditPageState();
}

class _ProfileEditPageState extends ConsumerState<ProfileEditPage> {
  // ── Controllers ─────────────────────────────────────────────────
  final _nameController = TextEditingController();
  final _usernameController = TextEditingController();
  final _bioController = TextEditingController();
  final _websiteController = TextEditingController();
  final _facebookController = TextEditingController();
  final _twitterController = TextEditingController();
  final _instagramController = TextEditingController();

  // ── State ───────────────────────────────────────────────────────
  String _avatarPreview = '';
  bool _avatarChanged = false;
  Uint8List? _avatarCropBytes;
  bool _loading = true;
  bool _saving = false;
  bool _avatarUploading = false;
  bool _usernameAvailable = true;
  bool _checkingUsername = false;
  String? _usernameError;

  /// Snapshot of the settings when the page opened, used for dirty checking.
  CreatorProfileSettings _original = const CreatorProfileSettings(
    displayName: '',
    username: '',
    bio: '',
    country: '',
  );
  String? _loadError;

  /// Whether any field has changed since the page opened.
  bool get _socialLinksChanged =>
      _facebookController.text.trim() != _findSocialUrl(_original, 'Facebook') ||
      _twitterController.text.trim() != _findSocialUrl(_original, 'X (Twitter)') ||
      _instagramController.text.trim() != _findSocialUrl(_original, 'Instagram');

  bool get _hasChanges {
    final nameChanged = _nameController.text.trim() != _original.displayName;
    final usernameChanged =
        _usernameController.text.trim() != _original.username;
    final bioChanged = _bioController.text.trim() != _original.bio;
    final websiteChanged =
        (_websiteController.text.trim().isEmpty
            ? null
            : _websiteController.text.trim()) !=
        _original.website;
    return nameChanged ||
        usernameChanged ||
        bioChanged ||
        websiteChanged ||
        _avatarChanged ||
        _socialLinksChanged;
  }

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _usernameController.dispose();
    _bioController.dispose();
    _websiteController.dispose();
    _facebookController.dispose();
    _twitterController.dispose();
    _instagramController.dispose();
    super.dispose();
  }

  Future<void> _loadProfile() async {
    setState(() => _loading = true);
    try {
      final repo = ref.read(creatorProfileRepositoryProvider);
      final settings = await repo.getSettings();
      if (!mounted) return;

      // Pre-populate social link controllers from existing links.
      final facebook = _findSocialUrl(settings, 'Facebook');
      final twitter = _findSocialUrl(settings, 'X (Twitter)');
      final instagram = _findSocialUrl(settings, 'Instagram');

      setState(() {
        _original = settings;
        _nameController.text = settings.displayName;
        _usernameController.text = settings.username;
        _bioController.text = settings.bio;
        _websiteController.text = settings.website ?? '';
        _facebookController.text = facebook;
        _twitterController.text = twitter;
        _instagramController.text = instagram;
        _loadError = null;
        _avatarPreview = settings.avatarUrl ?? '';
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = 'Could not load profile. Check your connection and retry.';
      });
    }
  }

  /// Extract a URL for the given platform name from the social links list.
  static String _findSocialUrl(
    CreatorProfileSettings settings,
    String platformName,
  ) {
    for (final link in settings.socialLinks) {
      if (link.platform.name == platformName) return link.url;
    }
    return '';
  }

  // ── Username validation ──────────────────────────────────────────

  Future<void> _checkUsername() async {
    final value = _usernameController.text.trim();
    if (value.isEmpty || value == _original.username) {
      setState(() {
        _usernameAvailable = true;
        _usernameError = null;
      });
      return;
    }
    setState(() => _checkingUsername = true);
    try {
      final available = await ref
          .read(creatorProfileRepositoryProvider)
          .isUsernameAvailable(value);
      if (mounted) {
        setState(() {
          _usernameAvailable = available;
          _usernameError = available
              ? null
              : 'That username is taken — try another.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _usernameAvailable = true;
          _usernameError = null;
        });
      }
    } finally {
      if (mounted) setState(() => _checkingUsername = false);
    }
  }

  // ── Avatar picker ─────────────────────────────────────────────

  Future<void> _onAvatarTap() async {
    if (_avatarUploading || _saving) return;
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 2048,
        maxHeight: 2048,
        imageQuality: 92,
      );
      if (picked == null || !mounted) return;
      final imageBytes = await picked.readAsBytes();
      if (imageBytes.isEmpty) {
        throw StateError('The selected image is empty.');
      }
      if (!mounted) return;
      // Do not upload immediately: the user first drags and zooms to frame
      // their face. Cancel leaves their existing profile picture unchanged.
      final cropped = await showAvatarCropDialog(context, imageBytes);
      if (!mounted || cropped == null) return;
      setState(() {
        _avatarCropBytes = cropped;
        _avatarChanged = true;
      });
    } catch (error) {
      if (mounted) {
        _toast(context, 'Could not open image editor: $error');
      }
    }
  }

  static String _croppedAvatarExtension(Uint8List bytes) {
    if (bytes.length > 4 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4e &&
        bytes[3] == 0x47) {
      return 'png';
    }
    if (bytes.length > 2 && bytes[0] == 0xff && bytes[1] == 0xd8) {
      return 'jpg';
    }
    if (bytes.length > 12 &&
        String.fromCharCodes(bytes.sublist(0, 4)) == 'RIFF' &&
        String.fromCharCodes(bytes.sublist(8, 12)) == 'WEBP') {
      return 'webp';
    }
    throw StateError('Crop resulted in an unsupported image format.');
  }


  // ── Save ────────────────────────────────────────────────────────

  Future<void> _save() async {
    if (_saving) return;

    // Validate username if changed.
    final username = _usernameController.text.trim();
    if (username.isNotEmpty && username != _original.username) {
      final valid = RegExp(r'^[a-zA-Z0-9_.]{3,30}$').hasMatch(username);
      if (!valid) {
        setState(
          () =>
              _usernameError = 'Username must be 3–30 letters, numbers, _ or .',
        );
        return;
      }
      if (!_usernameAvailable) {
        setState(
          () => _usernameError = 'That username is taken — try another.',
        );
        return;
      }
    }

    setState(() => _saving = true);
    try {
      final repo = ref.read(creatorProfileRepositoryProvider);

      // 1. Identity fields.
      final displayName = _nameController.text.trim();
      final bio = _bioController.text.trim();
      if (displayName != _original.displayName ||
          username != _original.username ||
          bio != _original.bio) {
        await repo.updateIdentity(
          displayName: displayName.isEmpty
              ? _original.displayName
              : displayName,
          username: username.isEmpty ? _original.username : username,
          bio: bio,
        );
      }

      // 2. Website.
      final website = _websiteController.text.trim();
      if ((website.isEmpty ? null : website) != _original.website) {
        await repo.updateWebsite(website.isEmpty ? null : website);
      }

      // 3. Update social links only if the user actually changed them.
      // Avatar-only edits must not create or overwrite creator profile data.
      if (_socialLinksChanged) {
        final platforms = await repo.getSocialPlatforms();
        final links = <SocialLink>[];
        if (_facebookController.text.trim().isNotEmpty) {
          final fb = platforms.firstWhere(
            (p) => p.name == 'Facebook',
            orElse: () => platforms.first,
          );
          links.add(
            SocialLink(
              platform: fb,
              handle: _facebookController.text.trim(),
              url: _facebookController.text.trim(),
            ),
          );
        }
        if (_twitterController.text.trim().isNotEmpty) {
          final tw = platforms.firstWhere(
            (p) => p.name == 'X (Twitter)',
            orElse: () => platforms.first,
          );
          links.add(
            SocialLink(
              platform: tw,
              handle: _twitterController.text.trim(),
              url: _twitterController.text.trim(),
            ),
          );
        }
        if (_instagramController.text.trim().isNotEmpty) {
          final ig = platforms.firstWhere(
            (p) => p.name == 'Instagram',
            orElse: () => platforms.first,
          );
          links.add(
            SocialLink(
              platform: ig,
              handle: _instagramController.text.trim(),
              url: _instagramController.text.trim(),
            ),
          );
        }
        await repo.updateSocialLinks(links);

      }

      // 4. Upload only the approved square crop, never the uncropped
      // gallery image. Keep it locally until the user presses Save.
      if (_avatarChanged && _avatarCropBytes != null) {
        final crop = _avatarCropBytes!;
        if (mounted) setState(() => _avatarUploading = true);
        final imageUrl = await repo.uploadAvatarImage(
          crop,
          _croppedAvatarExtension(crop),
        );
        await repo.changeAvatar(imageUrl);
        _avatarPreview = imageUrl;
        _avatarCropBytes = null;
        _avatarChanged = false;
        if (mounted) setState(() => _avatarUploading = false);
      }

      // Refresh the canonical signed-in identity and discovery header after
      // every profile save, not only avatar changes. Otherwise screens that
      // hold the pre-edit OAuth/cache snapshot can restore the old picture or
      // display name when the editor closes.
      await ref.read(authUserProvider.notifier).refreshCurrentUser();
      ref.invalidate(homeUserProvider);
      // The cached Home identity may otherwise repopulate the old picture
      // while individual screens are rebuilding after the profile update.
      ref.invalidate(homeCacheProvider);

      if (mounted) {
        _toast(context, 'Profile updated');
        Navigator.of(context).pop(true);
      }
    } catch (error) {
      if (mounted) {
        _toast(context, 'Could not save changes: $error');
      }
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
          _avatarUploading = false;
        });
      }
    }
  }

  static void _toast(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }

  // ── Build ───────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
        backgroundColor: AppColors.background,
        body: ListView(
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: const [
            Center(child: SkeletonCircle(size: 96)),
            SizedBox(height: 24),
            SkeletonBlock(height: 48, radius: AppRadius.m),
            SizedBox(height: 12),
            SkeletonBlock(height: 48, radius: AppRadius.m),
            SizedBox(height: 12),
            SkeletonBlock(height: 48, radius: AppRadius.m),
            SizedBox(height: 12),
            SkeletonBlock(height: 48, radius: AppRadius.m),
          ],
        ),
      );
    }

    if (_loadError != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Edit Profile')),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_loadError!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _loadProfile,
                child: const Text('Retry loading profile'),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_rounded,
            color: AppColors.textPrimary,
          ),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          'Edit Profile',
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.titleL,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
        centerTitle: true,
        actions: [
          TextButton(
            onPressed: _hasChanges && !_saving ? _save : null,
            child: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppColors.amber,
                    ),
                  )
                : Text(
                    'Save',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.body,
                      fontWeight: FontWeight.w700,
                      color: _hasChanges ? AppColors.amber : AppColors.textDim,
                    ),
                  ),
          ),
        ],
      ),
      body: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
          children: [
            const SizedBox(height: AppSpacing.xxl),

            // ── Avatar ────────────────────────────────────────────
            _buildAvatar(),
            const SizedBox(height: AppSpacing.xxxl),

            // ── Form fields ───────────────────────────────────────
            _buildTextField(
              controller: _nameController,
              label: 'Display Name',
              hint: 'Your display name',
              maxLength: 40,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: AppSpacing.m),

            _buildTextField(
              controller: _usernameController,
              label: 'Username',
              hint: 'username',
              prefixText: '@',
              maxLength: 30,
              errorText: _usernameError,
              loading: _checkingUsername,
              onChanged: (_) {
                setState(() {});
                _checkUsername();
              },
            ),
            const SizedBox(height: AppSpacing.m),

            _buildBioField(),
            const SizedBox(height: AppSpacing.m),

            _buildTextField(
              controller: _websiteController,
              label: 'Website',
              hint: 'https://yourwebsite.com',
              icon: Icons.link_rounded,
              keyboardType: TextInputType.url,
              maxLength: 80,
              onChanged: (_) => setState(() {}),
            ),

            // ── Social links section ──────────────────────────────
            const SizedBox(height: AppSpacing.xxl),
            _buildSocialLinksSection(),
            const SizedBox(height: AppSpacing.page),
          ],
        ),
      ),
    );
  }

  // ── Avatar ──────────────────────────────────────────────────────

  Widget _buildAvatar() {
    return Center(
      child: GestureDetector(
        onTap: _avatarUploading ? null : _onAvatarTap,
        child: Stack(
          children: [
            // Avatar circle.
            Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.surfaceSubtle,
                image: _avatarCropBytes != null
                    ? DecorationImage(
                        image: MemoryImage(_avatarCropBytes!),
                        fit: BoxFit.cover,
                      )
                    : _avatarPreview.isNotEmpty
                        ? DecorationImage(
                            image: NetworkImage(_avatarPreview),
                            fit: BoxFit.cover,
                          )
                        : null,
              ),
              child: _avatarCropBytes == null && _avatarPreview.isEmpty
                  ? const Icon(
                      Icons.person_rounded,
                      size: 48,
                      color: AppColors.textTertiary,
                    )
                  : null,
            ),
            // Camera overlay.
            Positioned(
              right: 0,
              bottom: 0,
              child: Container(
                width: 32,
                height: 32,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.amber,
                ),
                child: const Icon(
                  Icons.camera_alt_rounded,
                  size: 18,
                  color: Colors.black,
                ),
              ),
            ),
            // Uploading overlay.
            if (_avatarUploading)
              Positioned.fill(
                child: Container(
                  width: 96,
                  height: 96,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.black45,
                  ),
                  child: const Center(
                    child: SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: AppColors.amber,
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

  // ── Text field builder ──────────────────────────────────────────

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required ValueChanged<String> onChanged,
    String? prefixText,
    IconData? icon,
    int? maxLength,
    TextInputType? keyboardType,
    String? errorText,
    bool loading = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label.toUpperCase(),
          style: const TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.caption,
            fontWeight: FontWeight.w600,
            letterSpacing: AppTypography.trackingWider,
            color: AppColors.textTertiary,
          ),
        ),
        const SizedBox(height: AppSpacing.s),
        Container(
          height: AppInputs.heightDefault,
          decoration: BoxDecoration(
            color: AppColors.inputFill,
            borderRadius: BorderRadius.circular(AppRadius.button),
          ),
          child: TextField(
            controller: controller,
            maxLength: maxLength,
            keyboardType: keyboardType,
            onChanged: onChanged,
            style: const TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.body,
              color: AppColors.textPrimary,
            ),
            cursorColor: AppInputs.cursorColor,
            decoration: InputDecoration(
              counterText: '',
              hintText: hint,
              hintStyle: const TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.body,
                color: AppColors.textTertiary,
              ),
              prefixText: prefixText,
              prefixStyle: const TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.body,
                color: AppColors.textSecondary,
              ),
              prefixIcon: icon != null
                  ? Icon(icon, size: 20, color: AppColors.textTertiary)
                  : null,
              suffixIcon: loading
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.amber,
                        ),
                      ),
                    )
                  : null,
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.l,
                vertical: 0,
              ),
            ),
          ),
        ),
        if (errorText != null) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            errorText,
            style: const TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.caption,
              color: AppColors.red,
            ),
          ),
        ],
      ],
    );
  }

  // ── Bio field (multiline) ──────────────────────────────────────

  Widget _buildBioField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'BIO',
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.caption,
            fontWeight: FontWeight.w600,
            letterSpacing: AppTypography.trackingWider,
            color: AppColors.textTertiary,
          ),
        ),
        const SizedBox(height: AppSpacing.s),
        Container(
          constraints: const BoxConstraints(minHeight: AppInputs.heightDefault),
          decoration: BoxDecoration(
            color: AppColors.inputFill,
            borderRadius: BorderRadius.circular(AppRadius.button),
          ),
          child: TextField(
            controller: _bioController,
            maxLines: null,
            minLines: 1,
            maxLength: 200,
            onChanged: (_) => setState(() {}),
            style: const TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.body,
              color: AppColors.textPrimary,
            ),
            cursorColor: AppInputs.cursorColor,
            decoration: InputDecoration(
              counterText: '',
              hintText: 'Tell us about yourself',
              hintStyle: const TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.body,
                color: AppColors.textTertiary,
              ),
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.l,
                vertical: AppSpacing.mPlus,
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ── Social links section ────────────────────────────────────────

  Widget _buildSocialLinksSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'SOCIAL LINKS',
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.caption,
            fontWeight: FontWeight.w600,
            letterSpacing: AppTypography.trackingWider,
            color: AppColors.textTertiary,
          ),
        ),
        const SizedBox(height: AppSpacing.m),

        _buildSocialField(
          controller: _facebookController,
          icon: Icons.facebook_rounded,
          iconColor: AppColors.indigo,
          hint: 'facebook.com/username',
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: AppSpacing.m),

        _buildSocialField(
          controller: _twitterController,
          icon: Icons.alternate_email_rounded,
          iconColor: AppColors.sky,
          hint: 'x.com/username',
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: AppSpacing.m),

        _buildSocialField(
          controller: _instagramController,
          icon: Icons.photo_camera_rounded,
          iconColor: AppColors.rose,
          hint: 'instagram.com/username',
          onChanged: (_) => setState(() {}),
        ),
      ],
    );
  }

  Widget _buildSocialField({
    required TextEditingController controller,
    required IconData icon,
    required Color iconColor,
    required String hint,
    required ValueChanged<String> onChanged,
  }) {
    return Container(
      height: AppInputs.heightDefault,
      decoration: BoxDecoration(
        color: AppColors.inputFill,
        borderRadius: BorderRadius.circular(AppRadius.button),
      ),
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        style: const TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: AppTypography.body,
          color: AppColors.textPrimary,
        ),
        cursorColor: AppInputs.cursorColor,
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: const TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.body,
            color: AppColors.textTertiary,
          ),
          prefixIcon: Icon(icon, size: 20, color: iconColor),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.l,
            vertical: 0,
          ),
        ),
      ),
    );
  }
}
