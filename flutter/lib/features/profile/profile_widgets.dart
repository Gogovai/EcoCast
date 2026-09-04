import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../../core/animations/app_animations.dart';
import '../../core/icons/icon_sizes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_gradients.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_shadows.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_network_image.dart';
import '../../core/widgets/avatar.dart';
import '../../core/widgets/cover.dart';
import '../../core/widgets/glass_icon_button.dart';
import '../../core/widgets/platform_icon.dart';
import '../../core/widgets/surface_card.dart';
import '../home/home_data.dart';
import '../podcast/podcast_data.dart';
import 'profile_data.dart';

// ═══════════════════════════════════════════════════════════════════
// Shared presentational widgets for the own-profile tab and the public
// profile page. Keeps both surfaces visually identical.
// ═══════════════════════════════════════════════════════════════════

/// Stat block (value + label), e.g. Followers / Following / Plays.
class ProfileStat extends StatelessWidget {
  const ProfileStat({
    super.key,
    required this.value,
    required this.label,
    required this.text,
    required this.muted,
  });

  final String value;
  final String label;
  final Color text;
  final Color muted;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$label $value',
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.section,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.3,
              color: text,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.micro,
              fontWeight: FontWeight.w500,
              color: muted,
            ),
          ),
        ],
      ),
    );
  }
}

/// Outlined action button (Dashboard / Edit Profile).
class ProfileOutlineButton extends StatelessWidget {
  const ProfileOutlineButton({
    super.key,
    required this.label,
    required this.muted,
    required this.onTap,
    this.height = 38,
    this.text,
  });

  final String label;
  final Color muted;
  final Color? text;
  final double height;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Tooltip(
      message: label,
      triggerMode: TooltipTriggerMode.longPress,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: height,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.mPlus),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(AppRadius.thumb),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.12)
                  : Colors.black.withValues(alpha: 0.10),
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.meta,
              fontWeight: FontWeight.w700,
              color: text ?? muted,
            ),
          ),
        ),
      ),
    );
  }
}

/// Wallet shortcut ("Support Creator" eco-tint button).
class ProfileWalletButton extends StatelessWidget {
  const ProfileWalletButton({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: label,
      triggerMode: TooltipTriggerMode.longPress,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppColors.eco.withValues(alpha: 0x18 / 255),
            borderRadius: BorderRadius.circular(AppRadius.m),
            border: Border.all(
              color: AppColors.eco.withValues(alpha: 0x30 / 255),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              PlatformIcon(
                icon: const AppIcon(
                  Icons.account_balance_wallet_rounded,
                  cupertino: CupertinoIcons.money_dollar_circle_fill,
                ),
                size: 16,
                color: AppColors.eco,
              ),
              const SizedBox(width: AppSpacing.xs),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.cardTitle,
                    fontWeight: FontWeight.w700,
                    color: AppColors.eco,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Glass square button (share / overflow).
class ProfileGlassSquareButton extends StatelessWidget {
  const ProfileGlassSquareButton({
    super.key,
    required this.icon,
    required this.onTap,
    required this.semanticsLabel,
    this.tooltip,
  });

  final IconData icon;
  final VoidCallback onTap;
  final String semanticsLabel;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).brightness == Brightness.dark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;

    return Tooltip(
      message: tooltip ?? semanticsLabel,
      triggerMode: TooltipTriggerMode.longPress,
      child: Semantics(
        label: semanticsLabel,
        button: true,
        child: SurfaceCard(
          onTap: onTap,
          radius: AppRadius.m,
          child: SizedBox(
            width: 44,
            height: 44,
            child: Icon(icon, size: AppIconSizes.action, color: muted),
          ),
        ),
      ),
    );
  }
}

/// Podcast row (profile list card with play circle).
class ProfilePodcastRow extends StatelessWidget {
  const ProfilePodcastRow({
    super.key,
    required this.text,
    required this.muted,
    required this.podcast,
    required this.onTap,
    required this.onPlay,
  });

  final Color text;
  final Color muted;
  final Podcast podcast;
  final VoidCallback onTap;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sPlus),
      child: SurfaceCard(
        onTap: onTap,
        radius: AppRadius.button,
        padding: const EdgeInsets.all(AppSpacing.m),
        child: Row(
          children: [
            Cover(photoId: podcast.cover, size: 52, radius: AppRadius.thumb),
            const SizedBox(width: AppSpacing.mPlus),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    podcast.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.cardTitle,
                      fontWeight: FontWeight.w700,
                      color: text,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${podcast.episodes} episodes · ${podcast.plays} plays',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.caption,
                      color: muted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.s),
            GestureDetector(
              onTap: onPlay,
              child: Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.eco.withValues(alpha: 0x18 / 255),
                ),
                child: const Icon(
                  Icons.play_arrow_rounded,
                  color: AppColors.eco,
                  size: AppIconSizes.playCompact,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Episode row with an inline play circle.
class ProfileEpisodeRow extends StatelessWidget {
  const ProfileEpisodeRow({
    super.key,
    required this.text,
    required this.muted,
    required this.episode,
    required this.onTap,
  });

  final Color text;
  final Color muted;
  final Episode episode;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sPlus),
      child: SurfaceCard(
        onTap: onTap,
        radius: AppRadius.l,
        padding: const EdgeInsets.all(AppSpacing.mPlus),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AppColors.eco.withValues(alpha: 0x18 / 255),
                borderRadius: BorderRadius.circular(AppRadius.thumb),
              ),
              child: Text(
                '#${episode.number}',
                style: const TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.meta,
                  fontWeight: FontWeight.w800,
                  color: AppColors.eco,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.mPlus),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    episode.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.cardTitle,
                      fontWeight: FontWeight.w700,
                      color: text,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${episode.date} · ${episode.duration}'
                    ' · ${episode.plays} plays',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.caption,
                      color: muted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.s),
            GestureDetector(
              onTap: onTap,
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.eco.withValues(alpha: 0x18 / 255),
                ),
                child: const Icon(
                  Icons.play_arrow_rounded,
                  color: AppColors.eco,
                  size: AppIconSizes.playInline,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// About card containing [ProfileAboutRow]s.
class ProfileAboutCard extends StatelessWidget {
  const ProfileAboutCard({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      radius: AppRadius.button,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.l,
        vertical: AppSpacing.xs,
      ),
      child: Column(children: children),
    );
  }
}

class ProfileAboutRow extends StatelessWidget {
  const ProfileAboutRow({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
    required this.muted,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;
  final Color muted;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.mPlus),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: isDark
                ? Colors.white.withValues(alpha: 0.06)
                : Colors.black.withValues(alpha: 0.05),
          ),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: iconColor.withValues(alpha: 0x18 / 255),
            ),
            child: Icon(icon, size: AppIconSizes.compact, color: iconColor),
          ),
          const SizedBox(width: AppSpacing.m),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.cardTitle,
                fontWeight: FontWeight.w600,
                color: muted,
              ),
            ),
          ),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.cardTitle,
                fontWeight: FontWeight.w700,
                color: isDark
                    ? AppColors.darkTextPrimary
                    : AppColors.lightTextPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Activity feed row.
class ProfileActivityRow extends StatelessWidget {
  const ProfileActivityRow({
    super.key,
    required this.text,
    required this.muted,
    required this.activity,
    required this.onTap,
  });

  final Color text;
  final Color muted;
  final ProfileActivity activity;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sPlus),
      child: SurfaceCard(
        onTap: onTap,
        radius: AppRadius.button,
        padding: const EdgeInsets.all(AppSpacing.m),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: activity.iconColor.withValues(alpha: 0x18 / 255),
              ),
              child: Icon(
                activity.icon,
                size: AppIconSizes.compact,
                color: activity.iconColor,
              ),
            ),
            const SizedBox(width: AppSpacing.mPlus),
            Expanded(
              child: Text(
                activity.text,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.cardTitle,
                  fontWeight: FontWeight.w600,
                  height: 1.35,
                  color: text,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.s),
            Text(
              activity.time,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.caption,
                color: muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Photo / banner tile for the edit-profile dialog.
class ProfilePhotoTile extends StatelessWidget {
  const ProfilePhotoTile({
    super.key,
    required this.label,
    required this.preview,
    required this.circle,
    required this.uploading,
    required this.onTap,
  });

  final String label;
  final String? preview;
  final bool circle;
  final bool uploading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final muted =
        AppColors.textSecondary;
    final url = (preview == null || preview!.isEmpty) ? null : preview!;

    return GestureDetector(
      onTap: uploading ? null : onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            children: [
              Container(
                width: 64,
                height: 64,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  shape: circle ? BoxShape.circle : BoxShape.rectangle,
                  borderRadius: circle
                      ? null
                      : BorderRadius.circular(AppRadius.thumb),
                  color: AppColors.imagePlaceholder,
                  border: Border.all(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.12)
                        : Colors.black.withValues(alpha: 0.08),
                  ),
                ),
                child: url == null
                    ? Icon(
                        Icons.add_a_photo_rounded,
                        size: 22,
                        color: Colors.white.withValues(alpha: 0.6),
                      )
                    : AppNetworkImage(url: url),
              ),
              if (uploading)
                Positioned.fill(
                  child: Container(
                    color: Colors.black.withValues(alpha: 0.45),
                    alignment: Alignment.center,
                    child: const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.caption,
              fontWeight: FontWeight.w600,
              color: muted,
            ),
          ),
        ],
      ),
    );
  }
}

/// Profile cover hero: 180px banner (image or branded gradient default) with
/// a glass back button and an optional trailing actions row.
class ProfileCoverHero extends StatelessWidget {
  const ProfileCoverHero({
    super.key,
    required this.coverUrl,
    required this.onBack,
    this.trailing,
    this.backSemanticsLabel = 'Back',
  });

  final String? coverUrl;
  final VoidCallback onBack;
  final Widget? trailing;
  final String backSemanticsLabel;

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    final hasCover = coverUrl != null && coverUrl!.isNotEmpty;

    return SizedBox(
      height: 180,
      width: double.infinity,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Branded gradient default (no placeholder art in production).
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF161616), Color(0xFF121212), Color(0xFF1A1A1A)],
              ),
            ),
          ),
          if (hasCover)
            Opacity(
              opacity: 0.85,
              child: AppNetworkImage(url: coverUrl!),
            ),
          Positioned(
            top: topInset + AppSpacing.s,
            left: AppSpacing.xl,
            right: AppSpacing.xl,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                GlassIconButton(
                  icon: Icons.arrow_back_rounded,
                  size: 38,
                  onTap: onBack,
                  semanticsLabel: backSemanticsLabel,
                ),
                ?trailing,
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Animated Follow / Following pill (eco gradient / muted outline).
class ProfileFollowPill extends StatelessWidget {
  const ProfileFollowPill({
    super.key,
    required this.following,
    required this.onPressed,
    this.disabled = false,
  });

  final bool following;
  final VoidCallback onPressed;
  final bool disabled;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final label = following ? 'Following' : 'Follow';

    return Semantics(
      label: label,
      button: true,
      child: GestureDetector(
        onTap: disabled ? null : onPressed,
        child: AnimatedContainer(
          duration: AppAnimations.toggle,
          curve: Curves.easeOutCubic,
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            gradient: following ? null : AppGradients.primary,
            color: following ? Colors.transparent : null,
            borderRadius: BorderRadius.circular(AppRadius.thumb),
            border: Border.all(
              color: following
                  ? (isDark
                      ? Colors.white.withValues(alpha: 0.12)
                      : Colors.black.withValues(alpha: 0.10))
                  : Colors.transparent,
            ),
            boxShadow: following ? null : AppShadows.buttonSmall(AppColors.eco),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.meta,
              fontWeight: FontWeight.w700,
              color: following
                  ? (isDark
                      ? AppColors.darkTextSecondary
                      : AppColors.lightTextSecondary)
                  : Colors.white,
            ),
          ),
        ),
      ),
    );
  }
}

/// Empty-section placeholder used by profile tabs.
class ProfileEmptyState extends StatelessWidget {
  const ProfileEmptyState({
    super.key,
    required this.icon,
    required this.message,
    required this.muted,
  });

  final IconData icon;
  final String message;
  final Color muted;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxl),
      child: Column(
        children: [
          Icon(icon, size: 40, color: muted.withValues(alpha: 0.6)),
          const SizedBox(height: AppSpacing.m),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.cardTitle,
              color: muted,
            ),
          ),
        ],
      ),
    );
  }
}

/// Follows the same visual language as the other avatar borders (own profile).
class ProfileAvatarBorder extends StatelessWidget {
  const ProfileAvatarBorder({
    super.key,
    required this.photoId,
    required this.background,
    this.size = 84,
  });

  final String photoId;
  final Color background;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: background, width: 4),
      ),
      child: Avatar(photoId: photoId, size: size),
    );
  }
}
