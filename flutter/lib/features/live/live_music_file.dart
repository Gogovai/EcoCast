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
