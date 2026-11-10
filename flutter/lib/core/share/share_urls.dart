/// Canonical, validated HTTPS deep links for public EcoCast content.
library;

import 'share_models.dart';

const String _productionBaseUrl = String.fromEnvironment(
  'ECOCAST_BASE_URL',
  defaultValue: 'https://ecocast.vercel.app',
);

/// A fixed trust boundary: a build-time override cannot silently point shared
/// links at an attacker-controlled host.
const Set<String> _trustedHosts = {'ecocast.vercel.app'};

Uri get _origin {
  final uri = Uri.tryParse(_productionBaseUrl);
  if (uri == null ||
      uri.scheme != 'https' ||
      !_trustedHosts.contains(uri.host.toLowerCase()) ||
      uri.userInfo.isNotEmpty ||
      uri.hasPort ||
      uri.path.isNotEmpty && uri.path != '/' ||
      uri.hasQuery ||
      uri.hasFragment) {
    throw StateError(
      'Invalid ECOCAST_BASE_URL; expected the trusted HTTPS origin.',
    );
  }
  return uri;
}

bool _validId(String id) =>
    id.isNotEmpty &&
    id.length <= 128 &&
    !id.contains('/') &&
    !id.contains('\\') &&
    !id.contains('%') &&
    !id.contains('?') &&
    !id.contains('#') &&
    !id.contains('..') &&
    !id.contains(RegExp(r'[\x00-\x1f\x7f]')) &&
    RegExp(r'^[a-zA-Z0-9_@.-]+$').hasMatch(id);

Uri _contentUri(ShareContent content) {
  if (!content.isPublic) {
    throw StateError(
      'Private content cannot be shared with a public deep link.',
    );
  }
  if (!_validId(content.id)) {
    throw ArgumentError.value(
      content.id,
      'content.id',
      'Invalid public content ID',
    );
  }
  return _origin.replace(pathSegments: [content.type.pathSegment, content.id]);
}

/// Safe HTTPS links work as browser fallbacks and verified app links.
String generateShareUrl(ShareContent content) =>
    _contentUri(content).toString();

/// Do not emit a spoofable custom-scheme URL; use the same verified HTTPS link.
String generateDeepLinkUrl(ShareContent content) => generateShareUrl(content);

String generateTimestampShareUrl(ShareContent content, int positionSeconds) {
  return generateContextualShareUrl(content, positionSeconds: positionSeconds);
}

String generateReferralShareUrl(ShareContent content, String referrerId) {
  return generateContextualShareUrl(content, referrerId: referrerId);
}

/// Display, copy and destination intents use the same validated context.
String generateContextualShareUrl(
  ShareContent content, {
  int? positionSeconds,
  String? referrerId,
}) {
  final uri = _contentUri(content);
  if (referrerId != null && !_validId(referrerId)) {
    throw ArgumentError.value(referrerId, 'referrerId', 'Invalid referral ID');
  }
  final query = <String, String>{
    if (content.type == ShareContentType.episode &&
        positionSeconds != null &&
        positionSeconds > 0)
      't': positionSeconds.toString(),
    'ref': ?referrerId,
  };
  return query.isEmpty
      ? uri.toString()
      : uri.replace(queryParameters: query).toString();
}

/// Accept only a complete, canonical public URL on the trusted HTTPS origin.
/// Reject lookalike domains, credentials, encoded path separators and extra
/// path segments. Query parameters are allowlisted to avoid token leakage.
bool isValidEcoCastShareUrl(String url) => _parseTrustedShareUrl(url) != null;

(ShareContentType, String)? _parseTrustedShareUrl(String url) {
  try {
    final uri = Uri.parse(url);
    if (uri.scheme != 'https' ||
        !_trustedHosts.contains(uri.host.toLowerCase()) ||
        uri.userInfo.isNotEmpty ||
        uri.hasPort ||
        uri.hasFragment ||
        uri.pathSegments.length != 2 ||
        uri.queryParameters.keys.any((key) => key != 't' && key != 'ref') ||
        uri.queryParametersAll.values.any((values) => values.length != 1)) {
      return null;
    }
    final type = ShareContentType.values.where(
      (value) => value.pathSegment == uri.pathSegments.first,
    );
    if (type.length != 1 || !_validId(uri.pathSegments.last)) return null;
    final t = uri.queryParameters['t'];
    if (t != null &&
        (type.single != ShareContentType.episode ||
            t.length > 10 ||
            int.tryParse(t) == null ||
            int.parse(t) <= 0)) {
      return null;
    }
    final ref = uri.queryParameters['ref'];
    if (ref != null && !_validId(ref)) return null;
    return (type.single, uri.pathSegments.last);
  } catch (_) {
    return null;
  }
}

/// Never parse untrusted external URLs as internal navigation destinations.
(ShareContentType?, String?) parseShareUrl(String url) {
  final result = _parseTrustedShareUrl(url);
  return result ?? (null, null);
}

String _publicUrl(ShareContentType type, String id) =>
    generateShareUrl(ShareContent(type: type, id: id, title: ''));

String podcastShareUrl(String podcastId) =>
    _publicUrl(ShareContentType.podcast, podcastId);
String episodeShareUrl(String episodeId) =>
    _publicUrl(ShareContentType.episode, episodeId);
String creatorProfileShareUrl(String username) =>
    _publicUrl(ShareContentType.creatorProfile, username);
String liveRoomShareUrl(String roomId) =>
    _publicUrl(ShareContentType.liveRoom, roomId);
String playlistShareUrl(String playlistId) =>
    _publicUrl(ShareContentType.playlist, playlistId);
String audiobookShareUrl(String audiobookId) =>
    _publicUrl(ShareContentType.audiobook, audiobookId);
String communityPostShareUrl(String postId) =>
    _publicUrl(ShareContentType.communityPost, postId);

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
  return Uri.parse(baseUrl).replace(queryParameters: queryParams).toString();
}
