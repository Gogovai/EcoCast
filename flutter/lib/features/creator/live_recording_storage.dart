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
    throw StateError('Private recording path is invalid or belongs to another creator.');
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
