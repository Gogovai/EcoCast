import 'dart:typed_data';

import 'package:crop_your_image/crop_your_image.dart';
import 'package:flutter/material.dart';

/// Lets the creator move/zoom a portrait behind a circular avatar guide.
/// A square image is saved so it displays consistently as a circle in every
/// EcoCast avatar surface; nothing is uploaded until the profile is saved.
class AvatarCropDialog extends StatefulWidget {
  const AvatarCropDialog({super.key, required this.imageBytes});

  final Uint8List imageBytes;

  @override
  State<AvatarCropDialog> createState() => _AvatarCropDialogState();
}

class _AvatarCropDialogState extends State<AvatarCropDialog> {
  final CropController _cropController = CropController();
  bool _cropping = false;
  String? _error;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440, maxHeight: 640),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Adjust profile picture',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              const Text(
                'Drag the photo and pinch or scroll to zoom. Keep your face '
                'inside the circle before saving.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              Flexible(
                child: AspectRatio(
                  aspectRatio: 1,
                  child: Crop(
                    key: const Key('avatar_crop_editor'),
                    image: widget.imageBytes,
                    controller: _cropController,
                    interactive: true,
                    fixCropRect: true,
                    withCircleUi: true,
                    aspectRatio: 1,
                    baseColor: Colors.black,
                    maskColor: Colors.black54,
                    progressIndicator: const Center(
                      child: CircularProgressIndicator(),
                    ),
                    onCropped: (result) {
                      if (!mounted) return;
                      switch (result) {
                        case CropResult.success(:final croppedImage):
                          Navigator.of(context).pop(croppedImage);
                        case CropResult.error(:final error):
                          setState(() {
                            _cropping = false;
                            _error = 'Could not crop this photo: $error';
                          });
                      }
                    },
                  ),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(_error!, style: const TextStyle(color: Colors.red)),
              ],
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _cropping
                          ? null
                          : () => Navigator.of(context).pop(),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      key: const Key('save_avatar_crop'),
                      onPressed: _cropping
                          ? null
                          : () {
                              setState(() {
                                _cropping = true;
                                _error = null;
                              });
                              // crop() returns a square image; the circular
                              // guide is a preview, not a transparent mask.
                              _cropController.crop();
                            },
                      icon: _cropping
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.crop),
                      label: Text(_cropping ? 'Processing…' : 'Use photo'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Opens the crop editor and returns only an explicitly approved square crop.
Future<Uint8List?> showAvatarCropDialog(
  BuildContext context,
  Uint8List imageBytes,
) =>
    showDialog<Uint8List>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AvatarCropDialog(imageBytes: imageBytes),
    );
