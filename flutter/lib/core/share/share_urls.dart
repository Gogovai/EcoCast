/// Canonical URL generation for all EcoCast shareable content.
///
/// This is the single authoritative source for generating share URLs.
/// All share flows (custom sheet, native share, deep links) must use
/// these functions to ensure consistency.
library;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'share_models.dart';

/// Base production URL for EcoCast.
/// Configured via --dart-define or environment variable.
const String _productionBaseUrl = String.fromEnvironment(
  'ECOCAST_BASE_URL',
  defaultValue: 'https://ecocast.vercel.app',
);

/// Returns the appropriate base URL for the current environment.
String get _baseUrl {
  if (kIsWeb) {
    // In web, we can detect from the current window location
    // For production builds, use the production URL
    return _productionBaseUrl;
  }
  // For native apps, use production URL
  return _productionBaseUrl;
}

/// Generates the canonical share URL for any shareable content.
///
/// This is the ONLY function that should be used to generate share URLs.
/// It ensures all share flows (custom sheet, native share, QR codes, deep links)
/// produce identical URLs.
String generateShareUrl(ShareContent content) {
  final path = '/${content.type.pathSegment}/${content.id}';
  return Uri.parse('$_baseUrl$path').toString();
}

/// Generates a deep link URL that opens the EcoCast app.
///
/// Used for app-to-app sharing and universal links.
String generateDeepLinkUrl(ShareContent content) {
  final path = '/${content.type.pathSegment}/${content.id}';
  return Uri.parse('ecocast://$path').toString();
}

/// Generates a share URL with a specific timestamp position.
///
/// For episodes, this includes the playback position as a query parameter.
String generateTimestampShareUrl(ShareContent content, int positionSeconds) {
  if (content.type != ShareContentType.episode || positionSeconds <= 0) {
    return generateShareUrl(content);
  }
  final path = '/${content.type.pathSegment}/${content.id}';
  return Uri.parse('$_baseUrl$path')
      .replace(queryParameters: {'t': positionSeconds.toString()})
      .toString();
}

/// Generates a share URL for a specific user's referral.
String generateReferralShareUrl(ShareContent content, String referrerId) {
  final url = generateShareUrl(content);
  return Uri.parse(url)
      .replace(queryParameters: {'ref': referrerId})
      .toString();
}

/// Validates that a URL is a valid EcoCast share URL.
bool isValidEcoCastShareUrl(String url) {
  try {
    final uri = Uri.parse(url);
    if (uri.host != Uri.parse(_baseUrl).host) return false;
    final segments = uri.pathSegments;
    if (segments.length < 2) return false;
    final typeSegment = segments[0];
    return ShareContentType.values.any((t) => t.pathSegment == typeSegment);
  } catch (_) {
    return false;
  }
}

/// Extracts content type and ID from a share URL.
(ShareContentType?, String?) parseShareUrl(String url) {
  try {
    final uri = Uri.parse(url);
    final segments = uri.pathSegments;
    if (segments.length < 2) return (null, null);
    final typeSegment = segments[0];
    ShareContentType? type;
    for (final t in ShareContentType.values) {
      if (t.pathSegment == typeSegment) {
        type = t;
        break;
      }
    }
    return (type, segments[1]);
  } catch (_) {
    return (null, null);
  }
}

/// Generates the canonical URL for a podcast.
String podcastShareUrl(String podcastId) =>
    '$_baseUrl/podcast/$podcastId';

/// Generates the canonical URL for an episode.
String episodeShareUrl(String episodeId) =>
    '$_baseUrl/episode/$episodeId';

/// Generates the canonical URL for a creator profile.
String creatorProfileShareUrl(String username) =>
    '$_baseUrl/profile/$username';

/// Generates the canonical URL for a live room.
String liveRoomShareUrl(String roomId) =>
    '$_baseUrl/live-room/$roomId';

/// Generates the canonical URL for a playlist.
String playlistShareUrl(String playlistId) =>
    '$_baseUrl/playlist/$playlistId';

/// Generates the canonical URL for an audiobook.
String audiobookShareUrl(String audiobookId) =>
    '$_baseUrl/audiobook/$audiobookId';

/// Generates the canonical URL for a community post.
String communityPostShareUrl(String postId) =>
    '$_baseUrl/post/$postId';

/// Builds a share URL with UTM parameters for analytics.
String buildTrackedShareUrl({
  required String baseUrl,
  required String source,
  String? medium,
  String? campaign,
  String? content,
}) {
  final queryParams = <String, String>{
    'utm_source': source,
    'utm_medium': ?medium,
    'utm_campaign': ?campaign,
    'utm_content': ?content,
  };
  return Uri.parse(baseUrl)
      .replace(queryParameters: queryParams)
      .toString();
}