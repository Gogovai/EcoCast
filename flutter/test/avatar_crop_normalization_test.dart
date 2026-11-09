import 'dart:typed_data';

import 'package:ecocast/features/profile/avatar_crop_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as image;

void main() {
  test('Approved square crop becomes a small 512px JPEG', () {
    final picture = image.Image(width: 900, height: 900);
    final bytes = Uint8List.fromList(image.encodePng(picture));
    final result = optimizeAvatarCrop(bytes);
    final decoded = image.decodeJpg(result);

    expect(decoded, isNotNull);
    expect(decoded!.width, 512);
    expect(decoded.height, 512);
    expect(result.lengthInBytes, lessThan(5 * 1024 * 1024));
  });

  test('Invalid and non-square images cannot silently upload', () {
    expect(
      () => optimizeAvatarCrop(Uint8List.fromList([1, 2, 3])),
      throwsStateError,
    );
    final portrait = image.Image(width: 150, height: 300);
    expect(
      () => optimizeAvatarCrop(
        Uint8List.fromList(image.encodePng(portrait)),
      ),
      throwsStateError,
    );
  });
}
