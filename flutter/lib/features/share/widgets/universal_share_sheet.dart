/// EcoCast sharing entrypoints.
///
/// Regular Share actions invoke the platform share chooser immediately.
/// Optional advanced QR/statistics panels remain explicitly available.
library;

import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../core/animations/app_animations.dart';
import '../../../core/share/share.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/share_destination_icon.dart';
import 'share_content_preview.dart';

/// Compatibility entry: old callers now open the native device chooser.
Future<void> showUniversalShareSheet(
  BuildContext context, {
  required ShareContent content,
  ShareSheetConfig config = const ShareSheetConfig(),
  int? initialPositionSeconds,
  String? referrerId,
}) => showUniversalShare(
  context,
  content: content,
  config: config,
  initialPositionSeconds: initialPositionSeconds,
  referrerId: referrerId,
);

/// Compatibility entry for desktop callers: also opens native sharing.
Future<void> showUniversalShareDialog(
  BuildContext context, {
  required ShareContent content,
  ShareSheetConfig config = const ShareSheetConfig(),
  int? initialPositionSeconds,
  String? referrerId,
}) => showUniversalShare(
  context,
  content: content,
  config: config,
  initialPositionSeconds: initialPositionSeconds,
  referrerId: referrerId,
);

/// Optional advanced in-app panel (QR code, share details and statistics).
/// Never called by the regular Share action.
Future<void> showAdvancedUniversalShareSheet(
  BuildContext context, {
  required ShareContent content,
  ShareSheetConfig config = const ShareSheetConfig(),
  int? initialPositionSeconds,
  String? referrerId,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _UniversalShareSheetHost(
      content: content,
      config: config,
      initialPositionSeconds: initialPositionSeconds,
      referrerId: referrerId,
    ),
  );
}

/// Optional advanced desktop panel, not a normal Share action.
Future<void> showAdvancedUniversalShareDialog(
  BuildContext context, {
  required ShareContent content,
  ShareSheetConfig config = const ShareSheetConfig(),
  int? initialPositionSeconds,
  String? referrerId,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (_) => _UniversalShareDialogHost(
      content: content,
      config: config,
      initialPositionSeconds: initialPositionSeconds,
      referrerId: referrerId,
    ),
  );
}

/// Standard EcoCast Share action: open the device's native share chooser
/// immediately, with no intervening EcoCast modal or grid of destination apps.
///
/// On supported mobile platforms share_plus presents Android Sharesheet or
/// iOS UIActivityViewController. On browsers without Web Share API support,
/// the service copies the exact canonical link and we notify the user.
/// Keep the service call on the original tap stack (no awaited preflight)
/// because web sharing requires transient user activation.
Future<void> showUniversalShare(
  BuildContext context, {
  required ShareContent content,
  ShareSheetConfig config = const ShareSheetConfig(),
  int? initialPositionSeconds,
  String? referrerId,
}) async {
  final service = ProviderScope.containerOf(context, listen: false)
      .read(shareServiceProvider);

  ShareResult result;
  try {
    result = await service.shareToPlatform(
      SharePlatform.nativeShare,
      content,
      positionSeconds: initialPositionSeconds,
      referrerId: referrerId,
    );
  } catch (_) {
    result = ShareResult.failure('Could not open device sharing.');
  }

  if (!context.mounted) return;
  if (result.success) {
    config.onShareComplete?.call(result);
    if (result.copiedToClipboard) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(
          content: Text('Device sharing unavailable — link copied instead.'),
        ),
      );
    }
    return;
  }
  if (result.error == 'Share cancelled') return;

  final message = result.error ?? 'Could not share this link.';
  config.onError?.call(message);
  ScaffoldMessenger.maybeOf(context)?.showSnackBar(
    SnackBar(content: Text(message)),
  );
}

/// Host widget for bottom sheet presentation.
class _UniversalShareSheetHost extends ConsumerStatefulWidget {
  const _UniversalShareSheetHost({
    required this.content,
    required this.config,
    this.initialPositionSeconds,
    this.referrerId,
  });

  final ShareContent content;
  final ShareSheetConfig config;
  final int? initialPositionSeconds;
  final String? referrerId;

  @override
  ConsumerState<_UniversalShareSheetHost> createState() =>
      _UniversalShareSheetHostState();
}

class _UniversalShareSheetHostState
    extends ConsumerState<_UniversalShareSheetHost> {
  final GlobalKey _qrKey = GlobalKey();
  bool _showQrCode = false;

  @override
  void initState() {
    super.initState();
    _showQrCode = widget.config.showQRCode;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: DraggableScrollableSheet(
        initialChildSize: 0.65,
        minChildSize: 0.35,
        maxChildSize: 0.9,
        expand: false,
        builder: (context, scrollController) {
          return Container(
            decoration: BoxDecoration(
              color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(AppRadius.xxl),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.2),
                  blurRadius: 20,
                  offset: const Offset(0, -5),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(AppRadius.xxl),
              ),
              child: Column(
                children: [
                  // Drag handle
                  _buildDragHandle(),
                  // Content
                  Expanded(
                    child: _UniversalShareContent(
                      content: widget.content,
                      config: widget.config,
                      scrollController: scrollController,
                      initialPositionSeconds: widget.initialPositionSeconds,
                      referrerId: widget.referrerId,
                      showQrCode: _showQrCode,
                      onQrCodeToggle: (show) =>
                          setState(() => _showQrCode = show),
                      qrKey: _qrKey,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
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
          color: Colors.white.withValues(alpha: 0.2),
          borderRadius: BorderRadius.circular(AppRadius.micro),
        ),
      ),
    );
  }
}

/// Host widget for dialog presentation (desktop).
class _UniversalShareDialogHost extends ConsumerStatefulWidget {
  const _UniversalShareDialogHost({
    required this.content,
    required this.config,
    this.initialPositionSeconds,
    this.referrerId,
  });

  final ShareContent content;
  final ShareSheetConfig config;
  final int? initialPositionSeconds;
  final String? referrerId;

  @override
  ConsumerState<_UniversalShareDialogHost> createState() =>
      _UniversalShareDialogHostState();
}

class _UniversalShareDialogHostState
    extends ConsumerState<_UniversalShareDialogHost> {
  bool _showQrCode = false;

  @override
  void initState() {
    super.initState();
    _showQrCode = widget.config.showQRCode;
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final dialogWidth = width * 0.5;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: EdgeInsets.zero,
      child: Container(
        width: dialogWidth,
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.85,
        ),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(AppRadius.xl),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.2),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Header bar
              _buildDialogHeader(),
              // Content
              Flexible(
                child: _UniversalShareContent(
                  content: widget.content,
                  config: widget.config,
                  scrollController: ScrollController(),
                  initialPositionSeconds: widget.initialPositionSeconds,
                  referrerId: widget.referrerId,
                  showQrCode: _showQrCode,
                  onQrCodeToggle: (show) => setState(() => _showQrCode = show),
                  qrKey: GlobalKey(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDialogHeader() {
    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.l,
        AppSpacing.xl,
        AppSpacing.s,
      ),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: Colors.white.withValues(alpha: 0.1)),
        ),
      ),
      child: Row(
        children: [
          Text(
            'Share',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.section,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const Spacer(),
          IconButton(
            icon: Icon(
              Icons.close_rounded,
              size: 20,
              color: AppColors.textSecondary,
            ),
            onPressed: () => Navigator.of(context).pop(),
            tooltip: 'Close',
          ),
        ],
      ),
    );
  }
}

/// Main share content widget used by both presentations.
class _UniversalShareContent extends ConsumerStatefulWidget {
  const _UniversalShareContent({
    required this.content,
    required this.config,
    required this.scrollController,
    this.initialPositionSeconds,
    this.referrerId,
    required this.showQrCode,
    required this.onQrCodeToggle,
    required this.qrKey,
  });

  final ShareContent content;
  final ShareSheetConfig config;
  final ScrollController scrollController;
  final int? initialPositionSeconds;
  final String? referrerId;
  final bool showQrCode;
  final ValueChanged<bool> onQrCodeToggle;
  final GlobalKey qrKey;

  @override
  ConsumerState<_UniversalShareContent> createState() =>
      _UniversalShareContentState();
}

class _UniversalShareContentState
    extends ConsumerState<_UniversalShareContent> {
  bool _copied = false;
  Timer? _copyResetTimer;
  SharePlatform? _lastSharedPlatform;
  bool _sharing = false;

  @override
  void dispose() {
    _copyResetTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shareService = ref.read(shareServiceProvider);
    // Show and copy exactly the same deep link used by destinations. The
    // original sheet displayed a plain URL even when a timestamp/referral
    // link was actually shared elsewhere.
    final shareLink = widget.initialPositionSeconds != null &&
            widget.content.type == ShareContentType.episode
        ? shareService.generateTimestampShareUrl(
            widget.content,
            widget.initialPositionSeconds!,
          )
        : widget.referrerId != null
            ? shareService.generateReferralShareUrl(
                widget.content,
                widget.referrerId!,
              )
            : shareService.generateShareUrl(widget.content);

    return CustomScrollView(
      controller: widget.scrollController,
      slivers: [
        // Content preview
        SliverToBoxAdapter(
          child: ShareContentPreview(
            content: widget.content,
            positionSeconds: widget.initialPositionSeconds,
          ),
        ),

        // Link bar
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.xl,
              AppSpacing.m,
              AppSpacing.xl,
              AppSpacing.m,
            ),
            child: _LinkBar(
              link: shareLink,
              copied: _copied,
              onCopy: () => _copyLink(shareService),
            ),
          ),
        ),

        // Platform grid
        if (widget.config.effectivePlatforms.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.xl,
                0,
                AppSpacing.xl,
                AppSpacing.s,
              ),
              child: _SectionLabel(label: 'SHARE TO'),
            ),
          ),
          SliverToBoxAdapter(
            child: _PlatformGrid(
              platforms: widget.config.effectivePlatforms,
              content: widget.content,
              lastSharedPlatform: _lastSharedPlatform,
              onShare: _sharing ? null : (platform) => _handleShare(platform),
            ),
          ),
        ],

        // QR Code
        if (widget.showQrCode && widget.config.showQRCode) ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.xl,
                0,
                AppSpacing.xl,
                AppSpacing.s,
              ),
              child: _SectionLabel(label: 'QR CODE'),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
              child: _QrCodeWidget(
                key: widget.qrKey,
                data: shareLink,
                onToggle: () => widget.onQrCodeToggle(!widget.showQrCode),
              ),
            ),
          ),
        ],

        // Stats (for live rooms)
        if (widget.config.showStats &&
            widget.content.type == ShareContentType.liveRoom) ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.xl,
                0,
                AppSpacing.xl,
                AppSpacing.s,
              ),
              child: _SectionLabel(label: 'STATISTICS'),
            ),
          ),
          // Stats would be loaded here
        ],

        // Bottom padding
        const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.xxxl)),
      ],
    );
  }

  Future<void> _copyLink(ShareService service) async {
    final result = await service.shareToPlatform(
      SharePlatform.copyLink,
      widget.content,
      positionSeconds: widget.initialPositionSeconds,
      referrerId: widget.referrerId,
    );
    if (result.success) {
      setState(() => _copied = true);
      _copyResetTimer?.cancel();
      _copyResetTimer = Timer(const Duration(seconds: 2), () {
        if (mounted) setState(() => _copied = false);
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Link copied to clipboard'),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } else {
      _showError('Something went wrong. Please try again.');
    }
  }

  Future<void> _handleShare(SharePlatform platform) async {
    if (_sharing) return;
    if (platform == SharePlatform.qrCode) {
      widget.onQrCodeToggle(!widget.showQrCode);
      return;
    }
    setState(() => _sharing = true);
    try {
      final service = ref.read(shareServiceProvider);
      final result = await service.shareToPlatform(
        platform,
        widget.content,
        positionSeconds: widget.initialPositionSeconds,
        referrerId: widget.referrerId,
      );
      if (!mounted) return;
      if (result.success) {
        widget.config.onShareComplete?.call(result);
        setState(() => _lastSharedPlatform = platform);
        final message = result.copiedToClipboard ||
                platform == SharePlatform.instagram
            ? 'Link copied — paste it into ${platform.label}'
            : platform == SharePlatform.nativeShare ||
                    platform == SharePlatform.whatsAppBusiness
                ? 'Share options opened — choose an app'
                : 'Opened ${platform.label} sharing';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(message),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 2),
          ),
        );
      } else {
        widget.config.onError?.call(result.error ?? 'Could not open sharing');
        _showError(result.error ?? 'Could not open sharing');
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.red,
      ),
    );
  }
}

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
      height: 48,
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
                    color: copied ? AppColors.ecoLight : AppColors.textTertiary,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    copied ? 'Copied' : 'Copy',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.micro,
                      fontWeight: FontWeight.w700,
                      color: copied
                          ? AppColors.ecoLight
                          : AppColors.textTertiary,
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

/// Section label.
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
          color: AppColors.textTertiary,
        ),
      ),
    );
  }
}

/// Platform grid with horizontal scrolling.
class _PlatformGrid extends StatelessWidget {
  const _PlatformGrid({
    required this.platforms,
    required this.content,
    this.lastSharedPlatform,
    required this.onShare,
  });

  final List<SharePlatform> platforms;
  final ShareContent content;
  final SharePlatform? lastSharedPlatform;
  final ValueChanged<SharePlatform>? onShare;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 112,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
        itemCount: platforms.length,
        separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.s),
        itemBuilder: (context, index) {
          final platform = platforms[index];
          return _PlatformButton(
            platform: platform,
            content: content,
            isHighlighted: lastSharedPlatform == platform,
            onTap: onShare == null ? null : () => onShare!(platform),
          );
        },
      ),
    );
  }
}

/// Individual platform button with brand icon.
class _PlatformButton extends StatefulWidget {
  const _PlatformButton({
    required this.platform,
    required this.content,
    required this.onTap,
    this.isHighlighted = false,
  });

  final SharePlatform platform;
  final ShareContent content;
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
      button: true,
      label: 'Share via ${p.label}',
      child: AnimatedScale(
        scale: _pressed ? 0.96 : 1,
        duration: AppAnimations.press,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(AppRadius.m),
            onHighlightChanged: (pressed) {
              if (mounted) setState(() => _pressed = pressed);
            },
            onTap: widget.onTap,
            child: AnimatedContainer(
              duration: AppAnimations.toggle,
              width: 100,
              decoration: BoxDecoration(
                color: widget.isHighlighted
                    ? p.brandColor.withValues(alpha: 0.13)
                    : Colors.white.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(AppRadius.m),
                border: Border.all(
                  color: widget.isHighlighted
                      ? p.brandColor.withValues(alpha: 0.6)
                      : Colors.white.withValues(alpha: 0.09),
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  ShareDestinationIcon(
                    assetPath: p.assetPath,
                    brandColor: p.brandColor,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    p.label,
                    maxLines: 2,
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.micro,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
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

/// QR Code widget with save functionality.
class _QrCodeWidget extends ConsumerStatefulWidget {
  const _QrCodeWidget({super.key, required this.data, required this.onToggle});

  final String data;
  final VoidCallback onToggle;

  @override
  ConsumerState<_QrCodeWidget> createState() => _QrCodeWidgetState();
}

class _QrCodeWidgetState extends ConsumerState<_QrCodeWidget> {
  final GlobalKey _qrKey = GlobalKey();

  Future<void> _saveQrCode() async {
    try {
      final boundary =
          _qrKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return;
      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return;
      final bytes = byteData.buffer.asUint8List();

      final dir = await getApplicationDocumentsDirectory();
      final file = File(
        '${dir.path}/qr_code_${DateTime.now().millisecondsSinceEpoch}.png',
      );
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
      debugPrint('[share] Failed to save QR: $e');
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

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        RepaintBoundary(
          key: _qrKey,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(AppRadius.m),
            ),
            child: QrImageView(
              data: widget.data,
              size: 180,
              backgroundColor: Colors.white,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.m),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            GestureDetector(
              onTap: _saveQrCode,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.m,
                  vertical: AppSpacing.s,
                ),
                decoration: BoxDecoration(
                  color: AppColors.eco.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(AppRadius.circle),
                  border: Border.all(
                    color: AppColors.eco.withValues(alpha: 0.4),
                  ),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.save_alt_rounded,
                      size: 14,
                      color: AppColors.ecoLight,
                    ),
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
            const SizedBox(width: AppSpacing.m),
            GestureDetector(
              onTap: widget.onToggle,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.m,
                  vertical: AppSpacing.s,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(AppRadius.circle),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.12),
                  ),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.close_rounded,
                      size: 14,
                      color: AppColors.textTertiary,
                    ),
                    SizedBox(width: 6),
                    Text(
                      'Close',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.meta,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textTertiary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
