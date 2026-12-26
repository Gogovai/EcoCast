import 'dart:js_interop';
import 'package:web/web.dart' as web;
import 'dart:typed_data';
import 'package:file_selector/file_selector.dart';

Future<Duration> pickedDuration(XFile file, Uint8List bytes,
    Future<Duration> Function(String) parse) async {
  // A file picker may revoke its temporary URL before metadata is ready.
  final blob = web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: file.mimeType ?? ''));
  final url = web.URL.createObjectURL(blob);
  final audio = web.HTMLAudioElement()..preload = 'metadata';
  try {
    final loaded = audio.onLoadedMetadata.first;
    audio.src = url;
    await loaded.timeout(const Duration(seconds: 8));
    final seconds = audio.duration;
    if (seconds.isFinite && seconds > 0) {
      return Duration(milliseconds: (seconds * 1000).round());
    }
    return await parse(url);
  } finally {
    audio.removeAttribute('src');
    audio.load();
    web.URL.revokeObjectURL(url);
  }
}
