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
import '../config/supabase_config.dart';
import 'content_key.dart';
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

/// A cold link or a long session may leave the numeric route outside the
/// bounded cache. Resolve it as the current user before opening any chooser.
Future<void> prepareShareKey(ShareContent content) async {
  if (!content.isPublic) throw StateError('Private content');
  final kind = content.type.pathSegment;
  if (!ContentKey.needsLookup(kind, content.id)) return;
  final client = SupabaseConfig.tryResolveClient();
  if (client == null) throw StateError('Unavailable');
  final id = int.parse(content.id);
  final column = ContentKey.idColumn(kind);
  var query = client.from(ContentKey.tables[kind]!).select(column).eq('PublicId', id);
  if (kind == 'playlist') query = query.eq('is_public', true);
  if (kind == 'live-room') query = query.eq('Status', 'live');
  if (kind == 'podcast') query = query.eq('IsPublic', true).eq('Status', 'published');
  if (kind == 'episode') query = query.eq('IsPublished', true).eq('Status', 'published');
  final row = await query.maybeSingle().timeout(const Duration(seconds: 6));
  if (row == null) throw StateError('Unavailable');
  ContentKey.remember(kind, id, row[column]);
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
      if (ContentKey.needsLookup(content.type.pathSegment, content.id)) {
        await prepareShareKey(content);
      }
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
              // Copy from the OS sheet should copy the *link*, not a long
              // title/description block. The OS uses title/subject as
              // additional context where supported.
              text: canonicalUrl,
              title: content.title,
              subject: content.title,
              // Never download an incidental text file or open an email-only
              // fallback when native/Web Share API is unavailable. We copy
              // the canonical URL to the clipboard below instead.
              downloadFallbackEnabled: false,
              mailToFallbackEnabled: false,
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
        final message = '${content.title}\n$canonicalUrl';
        final appUrl = Uri.parse(
          'whatsapp://send?text=${Uri.encodeComponent(message)}',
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
          'tg://msg_url?url=${Uri.encodeComponent(canonicalUrl)}'
          '&text=${Uri.encodeComponent(content.title)}',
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
      return ShareResult.failure('Could not share. Please try again.');
    }
  }

  @override
  Future<ShareResult> copyLink(ShareContent content) async {
    try {
      await prepareShareKey(content);
      final url = generateShareUrl(content);
      await Clipboard.setData(ClipboardData(text: url));
      return ShareResult.copied();
    } catch (e) {
      return ShareResult.failure('Could not copy the link. Please try again.');
    }
  }

  @override
  Future<ShareResult> openNativeShareSheet(ShareContent content) =>
      shareToPlatform(SharePlatform.nativeShare, content);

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
    await prepareShareKey(content);
    final url = generateShareUrl(content);
    // Return the URL - QR code generation will be handled by a QR code widget
    return url;
  }
}

/// Riverpod provider for the share service.
final shareServiceProvider = Provider<ShareService>((ref) => ProductionShareService());