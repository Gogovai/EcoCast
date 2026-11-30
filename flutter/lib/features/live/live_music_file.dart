import 'package:file_selector/file_selector.dart';

const liveMusicMaxBytes = 25 * 1024 * 1024;

const liveMusicFileTypes = XTypeGroup(
  label: 'Background music',
  extensions: ['mp3', 'wav', 'm4a', 'aac', 'ogg'],
  mimeTypes: ['audio/mpeg', 'audio/wav', 'audio/mp4', 'audio/aac', 'audio/ogg'],
  // iOS requires a uniform type identifier. The extension is validated
  // after selection on every platform.
  uniformTypeIdentifiers: ['public.audio'],
);

/// Keep the last upload's display name in this app session. The public object
/// URL deliberately uses a generated key rather than the user's filename.
({String url, String name})? _lastLiveMusicUpload;

void rememberLiveMusicName(String url, String name) {
  _lastLiveMusicUpload = (url: url, name: name);
}

String? liveMusicDisplayName(String? url) {
  if (url == null) return null;
  final upload = _lastLiveMusicUpload;
  if (upload != null && upload.url == url) return upload.name;
  final parts = Uri.tryParse(url)?.pathSegments;
  if (parts == null || parts.isEmpty || parts.last.isEmpty)
    return 'Background audio';
  if (parts.contains('bg-music') &&
      RegExp(r'^\d+\.\w+$').hasMatch(parts.last)) {
    return 'Uploaded background track';
  }
  return parts.last;
}
