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
import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform, TargetPlatform;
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
  /// [openExternalUrl] can be injected for regression tests.
  ProductionShareService({Future<bool> Function(Uri)? openExternalUrl})
      : _openExternalUrl = openExternalUrl ?? _launchExternalUrl;

  final Future<bool> Function(Uri) _openExternalUrl;

  static Future<bool> _launchExternalUrl(Uri uri) =>
      launchUrl(uri, mode: LaunchMode.externalApplication);

  Future<bool> _tryOpen(Uri uri) async {
    try {
      return await _openExternalUrl(uri);
    } catch (_) {
      // An unavailable app must not prevent the web/fallback route.
      return false;
    }
  }

  static String _shareText(ShareContent content, String link) => [
        if (content.title.trim().isNotEmpty) content.title.trim(),
        if (content.description?.trim().isNotEmpty ?? false)
          content.description!.trim(),
        link,
      ].join('\n');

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
      // Build the destination intent from the canonical link. Previously a
      // timestamp/referral URL bypassed platform.buildUrl and opened EcoCast
      // instead of the selected sharing app.
      final canonicalUrl =
          positionSeconds != null && content.type == ShareContentType.episode
              ? generateTimestampShareUrl(content, positionSeconds)
              : referrerId != null
                  ? generateReferralShareUrl(content, referrerId)
                  : generateShareUrl(content);
      if (platform == SharePlatform.copyLink) {
        await Clipboard.setData(ClipboardData(text: canonicalUrl));
        return ShareResult.copied();
      }
      if (platform == SharePlatform.qrCode) {
        // QR is an in-sheet action, never an external browser launch.
        return ShareResult.success(platform);
      }
      if (platform.requiresNativeSheet) {
        // There is no reliable public WhatsApp Business text-share URL.
        // Let the user select an installed target (including Business).
        try {
          final outcome = await SharePlus.instance.share(
            ShareParams(
              text: _shareText(content, canonicalUrl),
              subject: content.title,
            ),
          );
          if (outcome.status == ShareResultStatus.dismissed) {
            return ShareResult.failure('Share cancelled');
          }
          if (outcome.status == ShareResultStatus.success) {
            return ShareResult.success(platform);
          }
        } catch (_) {
          // Native share may be unsupported by some browsers/devices.
        }
        await Clipboard.setData(ClipboardData(text: canonicalUrl));
        return ShareResult.copied();
      }
      if (!platform.supportsDirectUrl) {
        // Instagram has no generic text/link intent. Copy for pasting.
        await Clipboard.setData(ClipboardData(text: canonicalUrl));
        return ShareResult.copied();
      }

      // Open WhatsApp's own composer on Android/iOS. The official wa.me
      // HTTPS URL below is the fallback if the app is not installed.
      // On web, immediately launch the HTTPS URL, without an async
      // canLaunchUrl() check that may lose browser user activation.
      if (platform == SharePlatform.whatsApp &&
          !kIsWeb &&
          (defaultTargetPlatform == TargetPlatform.android ||
              defaultTargetPlatform == TargetPlatform.iOS)) {
        final message = content.title + '\n' + canonicalUrl;
        final appUrl = Uri.parse(
          'whatsapp://send?text=' + Uri.encodeComponent(message),
        );
        if (await _tryOpen(appUrl)) {
          return ShareResult.success(platform);
        }
      }

      // Telegram documents tg://msg_url for its native chat picker. Use the
      // official HTTPS share link if that app scheme is unavailable.
      if (platform == SharePlatform.telegram &&
          !kIsWeb &&
          (defaultTargetPlatform == TargetPlatform.android ||
              defaultTargetPlatform == TargetPlatform.iOS)) {
        final appUrl = Uri.parse(
          'tg://msg_url?url=' +
              Uri.encodeComponent(canonicalUrl) +
              '&text=' +
              Uri.encodeComponent(content.title),
        );
        if (await _tryOpen(appUrl)) {
          return ShareResult.success(platform);
        }
      }

      final destination = Uri.parse(platform.buildUrl(content, canonicalUrl));
      if (await _tryOpen(destination)) {
        // The destination was opened; this does not prove the message was sent.
        return ShareResult.success(platform);
      }
      await Clipboard.setData(ClipboardData(text: canonicalUrl));
      return ShareResult.copied();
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
      try {
        final outcome = await SharePlus.instance.share(
          ShareParams(
            text: _shareText(content, url),
            subject: content.title,
          ),
        );
        if (outcome.status == ShareResultStatus.dismissed) {
          return ShareResult.failure('Share cancelled');
        }
        if (outcome.status == ShareResultStatus.success) {
          return ShareResult.success(SharePlatform.nativeShare);
        }
      } catch (_) {
        // Some web contexts cannot show the system sharing surface.
      }
      await Clipboard.setData(ClipboardData(text: url));
      return ShareResult.copied();
    } catch (e) {
      return ShareResult.failure('Unable to share: ${e.toString()}');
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