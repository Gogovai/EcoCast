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
