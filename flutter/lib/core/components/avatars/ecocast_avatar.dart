import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';

import '../../theme/design_tokens.dart';

/// EcoCast Avatar — Multiple sizes with optional ring/status
enum EcoCastAvatarSize { xs, sm, md, lg, xl, xxl, hero }

class EcoCastAvatar extends StatelessWidget {
  const EcoCastAvatar({
    super.key,
    this.photoUrl,
    this.initials,
    this.size = EcoCastAvatarSize.md,
    this.ring = false,
    this.ringColor,
    this.ringWidth,
    this.status,
    this.statusPosition = EcoCastAvatarStatusPosition.bottomRight,
    this.onTap,
    this.semanticLabel,
  });

  final String? photoUrl;
  final String? initials;
  final EcoCastAvatarSize size;
  final bool ring;
  final Color? ringColor;
  final double? ringWidth;
  final EcoCastAvatarStatus? status;
  final EcoCastAvatarStatusPosition statusPosition;
  final VoidCallback? onTap;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTokens.components;
    final semantic = DesignTokens.semantic;
    final spacing = DesignTokens.spacing;
    final radius = DesignTokens.radius;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final avatarTokens = tokens.avatar;
    final avatarSize = avatarTokens.sizes[size.name] ?? avatarTokens.sizes['md']!;
    final effectiveRingWidth = ringWidth ?? avatarTokens.ringWidth;
    final effectiveRingColor = ringColor ?? avatarTokens.ringColor;

    final avatar = Semantics(
      label: semanticLabel ?? (photoUrl != null ? 'Profile photo' : 'User avatar'),
      button: onTap != null,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: avatarSize,
          height: avatarSize,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: ring
                ? Border.all(
                    color: effectiveRingColor,
                    width: effectiveRingWidth,
                  )
                : null,
            boxShadow: ring
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.2),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: ClipOval(
            child: _buildAvatarContent(avatarSize, isDark),
          ),
        ),
      ),
    );

    if (status != null) {
      return Stack(
        clipBehavior: Clip.none,
        children: [
          avatar,
          Positioned(
            right: statusPosition == EcoCastAvatarStatusPosition.bottomRight ||
                    statusPosition == EcoCastAvatarStatusPosition.topRight
                ? -4
                : null,
            left: statusPosition == EcoCastAvatarStatusPosition.bottomLeft ||
                    statusPosition == EcoCastAvatarStatusPosition.topLeft
                ? -4
                : null,
            bottom: statusPosition == EcoCastAvatarStatusPosition.bottomRight ||
                    statusPosition == EcoCastAvatarStatusPosition.bottomLeft
                ? -4
                : null,
            top: statusPosition == EcoCastAvatarStatusPosition.topRight ||
                    statusPosition == EcoCastAvatarStatusPosition.topLeft
                ? -4
                : null,
            child: _buildStatusIndicator(status!),
          ),
        ],
      );
    }

    return avatar;
  }

  Widget _buildAvatarContent(double size, bool isDark) {
    final semantic = DesignTokens.semantic;
    final spacing = DesignTokens.spacing;

    if (photoUrl != null && photoUrl!.isNotEmpty) {
      return CachedNetworkImage(
        imageUrl: photoUrl!,
        width: size,
        height: size,
        fit: BoxFit.cover,
        placeholder: (_, _) => _buildPlaceholder(size, isDark),
        errorWidget: (_, _, _) => _buildPlaceholder(size, isDark),
      );
    }

    if (initials != null && initials!.isNotEmpty) {
      return Container(
        width: size,
        height: size,
        color: semantic.bgSurfaceSubtle,
        alignment: Alignment.center,
        child: Text(
          initials!,
          style: DesignTokens.typography.titleMedium.copyWith(
            color: semantic.textPrimary,
            fontWeight: FontWeight.w700,
          ),
        ),
      );
    }

    return _buildPlaceholder(size, isDark);
  }

  Widget _buildPlaceholder(double size, bool isDark) {
    final semantic = DesignTokens.semantic;
    final tokens = DesignTokens.components;

    return Container(
      width: size,
      height: size,
      color: tokens.avatar.placeholderColor,
      child: Icon(
        Icons.person_rounded,
        size: size * 0.5,
        color: isDark ? semantic.textTertiary : semantic.textQuaternary,
      ),
    );
  }

  Widget _buildStatusIndicator(EcoCastAvatarStatus status) {
    final (color, icon) = switch (status) {
      EcoCastAvatarStatus.online => (DesignTokens.colors.success, Icons.circle),
      EcoCastAvatarStatus.busy => (DesignTokens.colors.error, Icons.circle),
      EcoCastAvatarStatus.away => (DesignTokens.colors.warning, Icons.circle),
      EcoCastAvatarStatus.offline => (semantic.textQuaternary, Icons.circle),
      EcoCastAvatarStatus.live => (DesignTokens.colors.liveRed, Icons.mic_rounded),
      EcoCastAvatarStatus.recording => (DesignTokens.colors.error, Icons.fiber_manual_record_rounded),
    };

    return Container(
      width: 16,
      height: 16,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(
          color: DesignTokens.semantic.bgSurface,
          width: 2.5,
        ),
      ),
      child: Icon(icon, size: 8, color: Colors.white),
    );
  }
}

enum EcoCastAvatarStatus { online, busy, away, offline, live, recording }

enum EcoCastAvatarStatusPosition { bottomRight, bottomLeft, topRight, topLeft }