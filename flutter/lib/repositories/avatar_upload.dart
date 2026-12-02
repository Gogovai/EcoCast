import 'dart:typed_data';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<String> uploadProfileAvatar(SupabaseClient client, Uint8List croppedJpeg) async {
  final response = await client.functions.invoke('upload-avatar', body: croppedJpeg,
    headers: {'Content-Type': 'image/jpeg'});
  final url = response.data is Map ? response.data['url'] : null;
  if (url is! String || url.isEmpty) throw StateError('Could not save the profile picture.');
  return url;
}
