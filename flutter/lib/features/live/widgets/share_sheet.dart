import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/animations/app_animations.dart';
import '../../../core/share/share.dart' as core;
import '../../share/widgets/universal_share_sheet.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_gradients.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/share_destination_icon.dart';
import 'solid_panel.dart';
import '../share_data.dart';
import '../share_provider.dart';
import 'qr_code_widget.dart';

// ═══════════════════════════════════════════════════════════════════
// Optional live-room sharing details (QR code and share analytics).
//
// The standard live-room HUD [showShareSheet] action now opens the native
// device chooser directly. This older details UI remains opt-in only.
//   • Shareable link + copy button
//   • Platform grid (WhatsApp, Facebook, X, Telegram, Instagram)
//   • Invite friends button
//   • QR code overlay
//   • Share statistics panel
//   • Recent shares feed
//   • Native share sheet
// ═══════════════════════════════════════════════════════════════════

/// A single tap on Share opens the device's installed sharing destinations.
/// No network lookup or EcoCast-specific sheet runs before the native chooser.
void showShareSheet(
  BuildContext context, {
  required int roomId,
  required String roomTitle,
}) {
  if (roomId <= 0) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      const SnackBar(content: Text('This live room cannot be shared.')),
    );
    return;
  }
  unawaited(showUniversalShare(
    context,
    content: core.ShareContent.liveRoom(
      id: roomId.toString(),
      title: 'Join $roomTitle on EcoCast',
    ),
    config: core.ShareSheetConfig(
      onShareComplete: (result) {
        final platform = result.copiedToClipboard
            ? SharePlatform.copyLink
            : SharePlatform.nativeShare;
        // Analytics are best-effort and must not delay the platform share UI.
        unawaited(ProviderScope.containerOf(context, listen: false)
            .read(shareProvider.notifier)
            .recordSuccessfulShare(roomId, platform));
      },
    ),
  ));
}

/// Optional advanced live-room sharing details (QR/stats), deliberately not
/// used by the ordinary Share button.
void showLiveShareDetails(
  BuildContext context, {
  required int roomId,
  required String roomTitle,
}) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _ShareSheetHost(roomId: roomId, roomTitle: roomTitle),
  );
}


// ═══════════════════════════════════════════════════════════════════
// Host widget — loads data on mount, wraps in glass.
// ═══════════════════════════════════════════════════════════════════

class _ShareSheetHost extends ConsumerStatefulWidget {
  const _ShareSheetHost({required this.roomId, required this.roomTitle});

  final int roomId;
  final String roomTitle;

  @override
  ConsumerState<_ShareSheetHost> createState() => _ShareSheetHostState();
}

class _ShareSheetHostState extends ConsumerState<_ShareSheetHost> {
  final GlobalKey _qrKey = GlobalKey();
  bool _sharing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(shareProvider.notifier).loadData(widget.roomId);
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(shareProvider);

    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: SafeArea(
        top: false,
        child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.65,
        minChildSize: 0.35,
        maxChildSize: 0.85,
        builder: (context, scrollController) {
          return SolidPanel(
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(AppRadius.xxl),
            ),
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(AppRadius.xxl),
              ),
              child: Column(
                children: [
                  // ── Drag handle ──────────────────────────────
                  _buildDragHandle(),
                  // ── Scrollable content ───────────────────────
                  Expanded(
                    child: state.isLoading
                        ? const _LoadingShimmer()
                        : state.errorMessage != null
                            ? Center(
                                child: Padding(
                                  padding: const EdgeInsets.all(AppSpacing.xl),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.wifi_off_rounded,
                                          size: 32, color: AppColors.onImageSecondary),
                                      const SizedBox(height: AppSpacing.m),
                                      Text(
                                        state.errorMessage!,
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                            color: AppColors.onImage),
                                      ),
                                      const SizedBox(height: AppSpacing.m),
                                      FilledButton(
                                        onPressed: () => ref
                                            .read(shareProvider.notifier)
                                            .loadData(widget.roomId),
                                        child: const Text('Try again'),
                                      ),
                                    ],
                                  ),
                                ),
                              )
                            : _buildContent(state, scrollController),
                  ),
                ],
              ),
            ),
          );
        },
        ),
      ),
    );
  }

  Widget _buildDragHandle() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.s),
      child: Container(
        width: 36,
        height: 4,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.25),
          borderRadius: BorderRadius.circular(AppRadius.micro),
        ),
      ),
    );
  }

  Widget _buildContent(ShareSheetState state, ScrollController scrollController) {
    return CustomScrollView(
      controller: scrollController,
      slivers: [
        // ── Title + link bar ───────────────────────────────────
        SliverToBoxAdapter(child: _buildHeader(state)),

        // ── Platform grid ──────────────────────────────────────
        const SliverToBoxAdapter(child: _SectionLabel(label: 'SHARE TO')),
        SliverToBoxAdapter(child: _buildPlatformGrid(state)),

        // ── QR Code overlay ────────────────────────────────────
        if (state.showQrCode) ...[
          const SliverToBoxAdapter(child: _SectionLabel(label: 'QR CODE')),
          SliverToBoxAdapter(child: _buildQrCode(state)),
        ],

        // ── Share statistics ───────────────────────────────────
        if (state.showStats && state.stats != null) ...[
          const SliverToBoxAdapter(child: _SectionLabel(label: 'STATISTICS')),
          SliverToBoxAdapter(child: _buildStats(state)),
        ],

        // ── Recent shares ──────────────────────────────────────
        if (state.recentShares.isNotEmpty && !state.showQrCode) ...[
          const SliverToBoxAdapter(
            child: _SectionLabel(label: 'RECENT SHARES'),
          ),
          SliverToBoxAdapter(child: _buildRecentShares(state)),
        ],

        // ── Bottom padding ────────────────────────────────────
        const SliverToBoxAdapter(
          child: SizedBox(height: AppSpacing.xxxl),
        ),
      ],
    );
  }

  Widget _buildHeader(ShareSheetState state) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        0,
        AppSpacing.xl,
        AppSpacing.m,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Title row ────────────────────────────────────────
          Row(
            children: [
              const Text(
                'Share Room',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.section,
                  fontWeight: FontWeight.w700,
                  color: AppColors.onImage,
                ),
              ),
              const Spacer(),
              // ── Stats toggle ─────────────────────────────────
              _GlassPillButton(
                icon: Icons.analytics_rounded,
                label: 'Stats',
                active: state.showStats,
                onTap: ref.read(shareProvider.notifier).toggleStats,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.m),
          // ── Link bar ─────────────────────────────────────────
          _LinkBar(
            link: state.shareLink,
            copied: state.copiedLink,
            onCopy: ref.read(shareProvider.notifier).copyLink,
          ),
          const SizedBox(height: AppSpacing.m),
          // ── Invite code ──────────────────────────────────────
          _InviteCodeBar(code: state.inviteCode),
        ],
      ),
    );
  }

  Widget _buildPlatformGrid(ShareSheetState state) {
    final platforms = [
      SharePlatform.copyLink,
      SharePlatform.whatsapp,
      SharePlatform.whatsappBusiness,
      SharePlatform.facebook,
      SharePlatform.x,
      SharePlatform.telegram,
      SharePlatform.instagram,
      SharePlatform.inviteFriends,
      SharePlatform.qrCode,
      SharePlatform.nativeShare,
    ];

    return SizedBox(
      height: 114,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
        separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.s),
        itemCount: platforms.length,
        itemBuilder: (context, index) {
          final platform = platforms[index];
          return _PlatformButton(
            platform: platform,
            isHighlighted: state.lastSharedPlatform == platform,
            onTap: _sharing ? null : () => _handleShare(platform),
          );
        },
      ),
    );
  }

  Widget _buildQrCode(ShareSheetState state) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
      child: Column(
        children: [
          RepaintBoundary(
            key: _qrKey,
            child: QrCodeWidget(
              data: state.shareLink,
              size: 180,
            ),
          ),
          const SizedBox(height: AppSpacing.m),
          GestureDetector(
            onTap: () => _saveQrCode(),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.m, vertical: AppSpacing.s),
              decoration: BoxDecoration(
                color: AppColors.eco.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(AppRadius.circle),
                border: Border.all(color: AppColors.eco.withValues(alpha: 0.4)),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.save_alt_rounded, size: 14, color: AppColors.ecoLight),
                  SizedBox(width: 6),
                  Text(
                    'Save QR',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.meta,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ecoLight,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _saveQrCode() async {
    try {
      final boundary = _qrKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return;
      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return;
      final bytes = byteData.buffer.asUint8List();

      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/qr_code_${DateTime.now().millisecondsSinceEpoch}.png');
      await file.writeAsBytes(bytes);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('QR code saved to ${file.path}'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      debugPrint('[share_sheet] Failed to save QR: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not save QR code'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  Widget _buildStats(ShareSheetState state) {
    final stats = state.stats!;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
      child: _StatsCard(stats: stats),
    );
  }

  Widget _buildRecentShares(ShareSheetState state) {
    return SizedBox(
      height: 50,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
        itemCount: state.recentShares.length,
        separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.s),
        itemBuilder: (context, index) {
          final event = state.recentShares[index];
          return _RecentShareChip(event: event);
        },
      ),
    );
  }

  Future<void> _handleShare(SharePlatform platform) async {
    if (_sharing) return;
    final notifier = ref.read(shareProvider.notifier);
    if (platform == SharePlatform.qrCode) {
      notifier.toggleQrCode();
      return;
    }
    if (platform == SharePlatform.copyLink) {
      try {
        await notifier.copyLink();
        await notifier.recordSuccessfulShare(widget.roomId, platform);
        _showShareMessage('Link copied');
      } catch (_) {
        _showShareMessage('Could not copy link');
      }
      return;
    }

    // Use the already loaded room link. An awaited database URL lookup before
    // opening WhatsApp can lose browser user activation and block the handoff.
    final link = ref.read(shareProvider).shareLink;
    final content = core.ShareContent.liveRoom(
      id: widget.roomId.toString(),
      title: 'Join ${widget.roomTitle} on EcoCast',
    );
    if (link.isEmpty || link != core.generateShareUrl(content)) {
      _showShareMessage('This room link is unavailable. Please reload.');
      return;
    }

    final destination = switch (platform) {
      SharePlatform.whatsapp => core.SharePlatform.whatsApp,
      SharePlatform.whatsappBusiness => core.SharePlatform.whatsAppBusiness,
      SharePlatform.facebook => core.SharePlatform.facebook,
      SharePlatform.x => core.SharePlatform.x,
      SharePlatform.telegram => core.SharePlatform.telegram,
      SharePlatform.instagram => core.SharePlatform.instagram,
      SharePlatform.inviteFriends || SharePlatform.nativeShare =>
        core.SharePlatform.nativeShare,
      SharePlatform.copyLink => core.SharePlatform.copyLink,
      SharePlatform.qrCode => core.SharePlatform.qrCode,
    };

    setState(() => _sharing = true);
    try {
      final result = await ref.read(core.shareServiceProvider).shareToPlatform(
        destination,
        content,
      );
      if (!mounted) return;
      if (!result.success) {
        if (result.error != 'Share cancelled') {
          _showShareMessage(result.error ?? 'Could not open sharing');
        }
        return;
      }

      if (result.copiedToClipboard) {
        _showShareMessage('Link copied — paste it into ${platform.label}');
      } else if (platform == SharePlatform.nativeShare ||
          platform == SharePlatform.whatsappBusiness ||
          platform == SharePlatform.inviteFriends) {
        _showShareMessage('Share options opened — choose an app');
      } else {
        _showShareMessage('Opened ${platform.label} sharing');
      }
      await notifier.recordSuccessfulShare(widget.roomId, platform);
    } catch (_) {
      if (mounted) _showShareMessage('Could not share. Please try again.');
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  void _showShareMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Sub-widgets
// ═══════════════════════════════════════════════════════════════════

/// Link bar with copy button.
class _LinkBar extends StatelessWidget {
  const _LinkBar({
    required this.link,
    required this.copied,
    required this.onCopy,
  });

  final String link;
  final bool copied;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.m),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(AppRadius.m),
        border: Border.all(
          color: copied
              ? AppColors.eco.withValues(alpha: 0.5)
              : Colors.white.withValues(alpha: 0.1),
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.link_rounded,
            size: 16,
            color: Colors.white.withValues(alpha: 0.4),
          ),
          const SizedBox(width: AppSpacing.s),
          Expanded(
            child: Text(
              link,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.meta,
                fontWeight: FontWeight.w500,
                color: Colors.white.withValues(alpha: 0.7),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.s),
          GestureDetector(
            onTap: onCopy,
            child: AnimatedContainer(
              duration: AppAnimations.toggle,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.m,
                vertical: AppSpacing.xs,
              ),
              decoration: BoxDecoration(
                color: copied
                    ? AppColors.eco.withValues(alpha: 0x20 / 255)
                    : Colors.white.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(AppRadius.circle),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    copied ? Icons.check_rounded : Icons.copy_rounded,
                    size: 14,
                    color: copied ? AppColors.ecoLight : AppColors.onImageTertiary,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    copied ? 'Copied' : 'Copy',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.micro,
                      fontWeight: FontWeight.w700,
                      color: copied ? AppColors.ecoLight : AppColors.onImageTertiary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Invite code bar.
class _InviteCodeBar extends StatelessWidget {
  const _InviteCodeBar({required this.code});

  final String code;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.m,
        vertical: AppSpacing.s,
      ),
      decoration: BoxDecoration(
        gradient: AppGradients.giftButton,
        borderRadius: BorderRadius.circular(AppRadius.m),
        border: Border.all(
          color: AppColors.gold.withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.vpn_key_rounded,
            size: 16,
            color: AppColors.gold,
          ),
          const SizedBox(width: AppSpacing.s),
          Text(
            'Invite Code',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.meta,
              fontWeight: FontWeight.w600,
              color: Colors.white.withValues(alpha: 0.7),
            ),
          ),
          const Spacer(),
          Text(
            code,
            style: const TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.meta,
              fontWeight: FontWeight.w700,
              color: AppColors.gold,
              letterSpacing: 1,
            ),
          ),
        ],
      ),
    );
  }
}

/// Platform share button.
class _PlatformButton extends StatefulWidget {
  const _PlatformButton({
    required this.platform,
    required this.onTap,
    this.isHighlighted = false,
  });

  final SharePlatform platform;
  final VoidCallback? onTap;
  final bool isHighlighted;

  @override
  State<_PlatformButton> createState() => _PlatformButtonState();
}

class _PlatformButtonState extends State<_PlatformButton> {
  bool _pressed = false;


  @override
  Widget build(BuildContext context) {
    final p = widget.platform;
    return Semantics(
      label: 'Share via ${p.label}',
      button: true,
      child: AnimatedScale(
        scale: _pressed ? 0.96 : 1,
        duration: AppAnimations.press,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: widget.onTap,
            onHighlightChanged: (pressed) {
              if (mounted) setState(() => _pressed = pressed);
            },
            borderRadius: BorderRadius.circular(AppRadius.m),
            child: AnimatedContainer(
              width: 100,
              duration: AppAnimations.toggle,
              decoration: BoxDecoration(
                color: widget.isHighlighted
                    ? p.color.withValues(alpha: 0.13)
                    : Colors.white.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(AppRadius.m),
                border: Border.all(
                  color: widget.isHighlighted
                      ? p.color.withValues(alpha: 0.6)
                      : Colors.white.withValues(alpha: 0.09),
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  ShareDestinationIcon(
                    assetPath: p.assetPath,
                    brandColor: p.color,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    p.label,
                    maxLines: 2,
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.micro,
                      fontWeight: FontWeight.w600,
                      color: AppColors.onImage,
                    ),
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

/// Glass pill toggle button.
class _GlassPillButton extends StatelessWidget {
  const _GlassPillButton({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: AppAnimations.toggle,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.m,
          vertical: AppSpacing.xs,
        ),
        decoration: BoxDecoration(
          color: active
              ? AppColors.eco.withValues(alpha: 0x15 / 255)
              : Colors.white.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(AppRadius.circle),
          border: Border.all(
            color: active
                ? AppColors.eco.withValues(alpha: 0.4)
                : Colors.white.withValues(alpha: 0.1),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14,
              color: active ? AppColors.ecoLight : AppColors.onImageTertiary,
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.micro,
                fontWeight: FontWeight.w700,
                color: active ? AppColors.ecoLight : AppColors.onImageTertiary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Section label — uppercase micro text.
class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.l,
        AppSpacing.xl,
        AppSpacing.s,
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: AppTypography.micro,
          fontWeight: FontWeight.w700,
          letterSpacing: AppTypography.trackingWidest,
          color: AppColors.onImageTertiary,
        ),
      ),
    );
  }
}

/// Share statistics card.
class _StatsCard extends StatelessWidget {
  const _StatsCard({required this.stats});

  final ShareStats stats;

  @override
  Widget build(BuildContext context) {
    return SolidPanel(
      borderRadius: BorderRadius.circular(AppRadius.l),
      padding: const EdgeInsets.all(AppSpacing.mPlus),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header ──────────────────────────────────────────
          Row(
            children: [
              const Icon(
                Icons.analytics_rounded,
                size: 16,
                color: AppColors.ecoLight,
              ),
              const SizedBox(width: AppSpacing.s),
              const Text(
                'SHARE PERFORMANCE',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.micro,
                  fontWeight: FontWeight.w700,
                  letterSpacing: AppTypography.trackingWidest,
                  color: AppColors.onImageTertiary,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.m),
          // ── Stats row ───────────────────────────────────────
          Row(
            children: [
              _StatCell(
                label: 'SHARES',
                value: '${stats.totalShares}',
                color: AppColors.ecoLight,
              ),
              const _StatDivider(),
              _StatCell(
                label: 'CLICKS',
                value: '${stats.totalClicks}',
                color: AppColors.sky,
              ),
              const _StatDivider(),
              _StatCell(
                label: 'CONVERSION',
                value: '${stats.conversionRate.toStringAsFixed(1)}%',
                color: AppColors.gold,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.m),
          // ── Top platform ────────────────────────────────────
          if (stats.topPlatform != null)
            Row(
              children: [
                Icon(
                  stats.topPlatform!.icon,
                  size: 14,
                  color: stats.topPlatform!.color,
                ),
                const SizedBox(width: AppSpacing.xs),
                Text(
                  'Top: ${stats.topPlatform!.label}',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.meta,
                    fontWeight: FontWeight.w600,
                    color: AppColors.onImageSecondary,
                  ),
                ),
              ],
            ),
          const SizedBox(height: AppSpacing.s),
          // ── Breakdown bars ──────────────────────────────────
          ...stats.breakdown.entries.map((entry) {
            final maxVal = stats.breakdown.values
                .fold<int>(0, (a, b) => a > b ? a : b);
            final fraction = maxVal > 0 ? entry.value / maxVal : 0.0;
            return Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xs),
              child: Row(
                children: [
                  SizedBox(
                    width: 70,
                    child: Text(
                      entry.key.label,
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.micro,
                        fontWeight: FontWeight.w600,
                        color: AppColors.onImageTertiary,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Container(
                      height: 6,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(3),
                      ),
                      child: FractionallySizedBox(
                        alignment: Alignment.centerLeft,
                        widthFactor: fraction,
                        child: Container(
                          decoration: BoxDecoration(
                            color: entry.key.color,
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.s),
                  SizedBox(
                    width: 30,
                    child: Text(
                      '${entry.value}',
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.micro,
                        fontWeight: FontWeight.w700,
                        color: AppColors.onImageTertiary,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _StatCell extends StatelessWidget {
  const _StatCell({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.titleS,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.micro,
              fontWeight: FontWeight.w600,
              letterSpacing: AppTypography.trackingWide,
              color: AppColors.onImageTertiary,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatDivider extends StatelessWidget {
  const _StatDivider();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 30,
      margin: const EdgeInsets.symmetric(horizontal: AppSpacing.s),
      color: Colors.white.withValues(alpha: 0.08),
    );
  }
}

/// Recent share chip.
class _RecentShareChip extends StatelessWidget {
  const _RecentShareChip({required this.event});

  final ShareEvent event;

  @override
  Widget build(BuildContext context) {
    final timeAgo = _formatTimeAgo(event.sharedAt);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.m,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: event.platform.color.withValues(alpha: 0x12 / 255),
        borderRadius: BorderRadius.circular(AppRadius.circle),
        border: Border.all(
          color: event.platform.color.withValues(alpha: 0.25),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ShareDestinationIcon(
            assetPath: event.platform.assetPath,
            brandColor: event.platform.color,
            size: 20,
            glyphSize: 11,
          ),
          const SizedBox(width: 4),
          Text(
            event.platform.label,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.micro,
              fontWeight: FontWeight.w600,
              color: event.platform.color,
            ),
          ),
          const SizedBox(width: 4),
          Text(
            timeAgo,
            style: const TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: 9,
              color: AppColors.onImageTertiary,
            ),
          ),
        ],
      ),
    );
  }

  String _formatTimeAgo(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m';
    if (diff.inHours < 24) return '${diff.inHours}h';
    return '${diff.inDays}d';
  }
}

/// Loading shimmer placeholder.
class _LoadingShimmer extends StatelessWidget {
  const _LoadingShimmer();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: AppColors.eco.withValues(alpha: 0.5),
            ),
          ),
          const SizedBox(height: AppSpacing.m),
          Text(
            'Loading share options...',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.meta,
              color: AppColors.onImageTertiary,
            ),
          ),
        ],
      ),
    );
  }
}
