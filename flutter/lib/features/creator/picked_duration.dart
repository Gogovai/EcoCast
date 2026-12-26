import 'dart:typed_data';
import 'package:file_selector/file_selector.dart';

Future<Duration> pickedDuration(XFile file, Uint8List bytes,
    Future<Duration> Function(String) parse) => parse(file.path);
