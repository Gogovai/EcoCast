/// Share Service - Centralized sharing logic for EcoCast.
///
/// This service handles all sharing operations including:
/// - URL generation
/// - Platform-specific share URLs
/// - Native share integration (Web Share API)
/// - Clipboard operations
/// - Share analytics
library;

import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart' hide ShareResult;
import 'package:url_launcher/url_launcher.dart';

import 'share_models.dart';
import 'share_urls.dart' as share_urls;

/// Abstract interface for the share service.
abstract class ShareService {
  /// Generates the canonical share URL for content.
  String generateShareUrl(ShareContent content);

  /// Generates a share URL with timestamp for episodes.
  String generateTimestampShareUrl(ShareContent content, int positionSeconds);

  /// Generates a referral share URL.
  String generateReferralShareUrl(ShareContent content, String referrerId);

  /// Gets the platform-specific share URL.
  String getPlatformUrl(SharePlatform platform, ShareContent content);

  /// Shares content to a specific platform.
  Future<ShareResult> shareToPlatform(
    SharePlatform platform,
    ShareContent content, {
    int? positionSeconds,
    String? referrerId,
  });

  /// Copies the share URL to clipboard.
  Future<ShareResult> copyLink(ShareContent content);

  /// Opens the native share sheet.
  Future<ShareResult> openNativeShareSheet(ShareContent content);

  /// Checks if native share is available.
  Future<bool> canShareNatively();

  /// Generates a QR code data URL for the share link.
  Future<String> generateQrCodeDataUrl(ShareContent content);
}

/// Production share service implementation.
class ProductionShareService implements ShareService {
  ProductionShareService();

  @override
  String generateShareUrl(ShareContent content) =>
      share_urls.generateShareUrl(content);

  @override
  String generateTimestampShareUrl(ShareContent content, int positionSeconds) =>
      share_urls.generateTimestampShareUrl(content, positionSeconds);

  @override
  String generateReferralShareUrl(ShareContent content, String referrerId) =>
      share_urls.generateReferralShareUrl(content, referrerId);

  @override
  String getPlatformUrl(SharePlatform platform, ShareContent content) {
    final canonicalUrl = generateShareUrl(content);
    return platform.buildUrl(content, canonicalUrl);
  }

  @override
  Future<ShareResult> shareToPlatform(
    SharePlatform platform,
    ShareContent content, {
    int? positionSeconds,
    String? referrerId,
  }) async {
    try {
      String url;
      if (positionSeconds != null && content.type == ShareContentType.episode) {
        url = generateTimestampShareUrl(content, positionSeconds);
      } else if (referrerId != null) {
        url = generateReferralShareUrl(content, referrerId);
      } else {
        url = getPlatformUrl(platform, content);
      }

      if (platform.requiresNativeSheet) {
        return await openNativeShareSheet(content);
      }

      if (!platform.supportsDirectUrl) {
        // For Instagram, we copy the link and tell user to paste
        await Clipboard.setData(ClipboardData(text: url));
        return ShareResult.success(platform);
      }

      final uri = Uri.parse(url);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
        return ShareResult.success(platform);
      } else {
        // Fallback to copy link
        await Clipboard.setData(ClipboardData(text: url));
        return ShareResult.copied();
      }
    } catch (e) {
      return ShareResult.failure('Failed to share: ${e.toString()}');
    }
  }

  @override
  Future<ShareResult> copyLink(ShareContent content) async {
    try {
      final url = generateShareUrl(content);
      await Clipboard.setData(ClipboardData(text: url));
      return ShareResult.copied();
    } catch (e) {
      return ShareResult.failure('Failed to copy link: ${e.toString()}');
    }
  }

  @override
  Future<ShareResult> openNativeShareSheet(ShareContent content) async {
    try {
      final url = generateShareUrl(content);
      final title = content.title;
      final text = content.description ?? '';
      
      // Use share_plus for native sharing
      await SharePlus.instance.share(
        ShareParams(text: '$title\n$text\n$url', subject: title),
      );
      return ShareResult.success(SharePlatform.nativeShare);
    } catch (e) {
      return ShareResult.failure('Native share not available: ${e.toString()}');
    }
  }

  @override
  Future<bool> canShareNatively() async {
    try {
      // Check if share_plus is available
      return true; // share_plus handles platform detection
    } catch (_) {
      return false;
    }
  }

  @override
  Future<String> generateQrCodeDataUrl(ShareContent content) async {
    final url = generateShareUrl(content);
    // Return the URL - QR code generation will be handled by a QR code widget
    return url;
  }
}

/// Riverpod provider for the share service.
final shareServiceProvider = Provider<ShareService>((ref) => ProductionShareService());