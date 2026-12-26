import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

const liveMusicMaxBytes = 500 * 1024 * 1024;
const livePartSize = 5 * 1024 * 1024;

int musicPartCount(int size) {
  if (size < 1 || size > liveMusicMaxBytes)
    throw const FormatException('Select audio up to 500 MB.');
  return (size + livePartSize - 1) ~/ livePartSize;
}

Future<String> uploadLiveTrack(
  SupabaseClient client,
  int room,
  XFile file,
  bool Function() active,
  void Function(int) progress,
) async {
  final owner = client.auth.currentUser?.id;
  if (owner == null || room <= 0) throw StateError('No active room.');
  final extension = file.name.split('.').last.toLowerCase();
  const types = {
    'mp3': 'audio/mpeg',
    'aac': 'audio/aac',
    'm4a': 'audio/mp4',
    'ogg': 'audio/ogg',
    'wav': 'audio/wav',
  };
  final type = types[extension];
  if (!file.name.contains('.') || type == null)
    throw const FormatException('Choose MP3, WAV, M4A, AAC or OGG.');
  final size = await file.length();
  final count = musicPartCount(size);
  final base = '$owner/bg-music/$room/${const Uuid().v4()}_${size}_';
  final storage = client.storage.from('audio');
  final created = <String>[];
  try {
    for (var i = 0; i < count; i++) {
      if (!active()) throw StateError('Upload cancelled.');
      final start = i * livePartSize;
      final end = (start + livePartSize).clamp(0, size);
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in file.openRead(start, end)) {
        if (bytes.length + chunk.length > end - start)
          throw StateError('Invalid audio range.');
        bytes.add(chunk);
      }
      if (bytes.length != end - start) throw StateError('Incomplete audio.');
      final path = '$base$i.$extension';
      created.add(path);
      await storage.uploadBinary(
        path,
        bytes.takeBytes(),
        fileOptions: FileOptions(contentType: type, cacheControl: '0'),
      );
      if (!active()) throw StateError('Room closed.');
      progress((end * 100 / size).floor());
    }
    return storage.getPublicUrl(created.first);
  } catch (_) {
    if (created.isNotEmpty) {
      try {
        await storage.remove(created);
      } catch (_) {}
    }
    rethrow;
  }
}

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
  if (parts.contains('bg-music')) {
    return 'Uploaded background track';
  }
  return parts.last;
}
