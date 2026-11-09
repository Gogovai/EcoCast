import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

/// A private recording is identified by an internal storage locator, not
/// a public URL. Only an owner may promote this object to public audio.
const String privateRecordingPrefix = 'recording-drafts/';

/// Returns the path within the owner-only draft bucket, or null when the
/// episode already points to a published/public audio URL.
String? privateRecordingPath(String audioUrl, String ownerId) {
  if (!audioUrl.startsWith(privateRecordingPrefix)) return null;
  final relativePath = audioUrl.substring(privateRecordingPrefix.length);
  final parts = relativePath.split('/');
  if (ownerId.isEmpty ||
      parts.length != 2 ||
      parts[0] != ownerId ||
      parts[1].isEmpty ||
      parts[1] == '.' ||
      parts[1] == '..' ||
      parts[1].contains('\\') ||
      parts[1].contains('%') ||
      parts[1].contains('?') ||
      parts[1].contains('#')) {
    throw StateError(
      'Private recording path is invalid or belongs to another creator.',
    );
  }
  return relativePath;
}

/// Recognize a legacy publicly accessible recording ONLY on EcoCast's own
/// Storage origin and in the authenticated creator's folder. Never use URLs
/// from arbitrary hosts for destructive moves or updates.
String? legacyPublicRecordingPath(String audioUrl, String ownerId) {
  final uri = Uri.tryParse(audioUrl);
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.host != 'rxhtbajuimtfnjbqhfji.supabase.co' ||
      uri.hasPort ||
      uri.userInfo.isNotEmpty ||
      uri.hasQuery ||
      uri.hasFragment) {
    return null;
  }
  const prefix = '/storage/v1/object/public/audio/';
  if (!uri.path.startsWith(prefix)) return null;
  final path = uri.path.substring(prefix.length);
  final parts = path.split('/');
  if (ownerId.isEmpty ||
      parts.length != 2 ||
      parts[0] != ownerId ||
      parts[1].isEmpty ||
      parts[1] == '.' ||
      parts[1] == '..' ||
      parts[1].contains('%') ||
      parts[1].contains('\\') ||
      parts[1].contains('?') ||
      parts[1].contains('#')) {
    throw StateError('Legacy recording path is not safe for migration.');
  }
  return path;
}

/// Review copies deliberately retain their historic public source. Keep the
/// warning after reload; a private locator alone cannot prove its revocation.
bool legacyRecordingCleanupMayBePending(String audioUrl, String ownerId) {
  final privatePath = privateRecordingPath(audioUrl, ownerId);
  if (privatePath != null) {
    return privatePath.split('/').last.startsWith('review-');
  }
  return legacyPublicRecordingPath(audioUrl, ownerId) != null;
}

/// Storage and Postgres do not share a transaction. Keep source objects on
/// failure (including a lost response) so a concurrent save cannot lose media.
/// Removing old public copies needs a separate, coordinated server operation.
class LiveRecordingStorage {
  LiveRecordingStorage(this.client, {String Function()? newId})
    : _newId = newId ?? const Uuid().v4;

  final SupabaseClient client;
  final String Function() _newId;

  Future<String> prepareLegacyDraft({
    required int episodeId,
    required String ownerId,
    required String audioUrl,
  }) async {
    final sourcePath = legacyPublicRecordingPath(audioUrl, ownerId);
    if (sourcePath == null) return audioUrl;

    // A distinct destination avoids trusting a same-sized but unrelated
    // object left by an older attempt. Copy only needs SELECT + INSERT;
    // cross-bucket move is prohibited by the audio UPDATE policy.
    final privatePath =
        '$ownerId/review-${_newId()}-${sourcePath.split('/').last}';
    await client.storage
        .from('audio')
        .copy(sourcePath, privatePath, destinationBucket: 'recording-drafts');
    final locator = '$privateRecordingPrefix$privatePath';
    final updated = await client
        .from('episodes')
        .update({'AudioUrl': locator})
        .eq('PublicId', episodeId)
        .eq('CreatorId', ownerId)
        .eq('AudioUrl', audioUrl)
        .eq('IsPublished', false)
        .select('"AudioUrl"')
        .maybeSingle();
    if (updated == null || updated['AudioUrl'] != locator) {
      throw StateError(
        'Recording changed while preparing its private review copy. '
        'Reload to continue. The original audio has been preserved.',
      );
    }
    // Do not delete either object. Another tab may be publishing, or the
    // database response may have been lost after committing the change.
    return locator;
  }

  Future<String> copyForPublication({
    required String draftLocator,
    required String ownerId,
  }) async {
    final sourcePath = privateRecordingPath(draftLocator, ownerId);
    if (sourcePath == null) {
      throw StateError('A private draft recording is required.');
    }
    // Every attempt owns a fresh object. Never accept an existing object
    // based only on byte length, and never overwrite another attempt's audio.
    final publicPath =
        '$ownerId/published-${_newId()}-${sourcePath.split('/').last}';
    await client.storage
        .from('recording-drafts')
        .copy(sourcePath, publicPath, destinationBucket: 'audio');
    return client.storage.from('audio').getPublicUrl(publicPath);
  }
}
