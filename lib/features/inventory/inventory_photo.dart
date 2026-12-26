import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

import '../../core/ui/mk_ui.dart';

typedef InventoryPhotoPicker = Future<Uint8List?> Function(
  BuildContext context,
  ImageSource source,
);

Uint8List compressInventoryPhoto(Map<String, dynamic> request) {
  var image = img.decodeImage(request['bytes'] as Uint8List);
  if (image == null) {
    throw const FormatException(
      'This photo format is not supported. Choose JPEG, PNG or WebP.',
    );
  }
  image = img.bakeOrientation(image);
  final size =
      (math.min(image.width, image.height) / (request['zoom'] as double))
          .floor()
          .clamp(1, 100000);
  final crop = img.copyCrop(
    image,
    x: (image.width - size) ~/ 2,
    y: (image.height - size) ~/ 2,
    width: size,
    height: size,
  );
  for (final dimension in [512, 384, 256, 192, 128]) {
    final resized = img.copyResize(crop, width: dimension, height: dimension);
    for (final quality in [85, 70, 55, 40]) {
      final bytes = img.encodeJpg(resized, quality: quality);
      if (bytes.length <= 50 * 1024) return bytes;
    }
  }
  throw const FormatException('Unable to prepare a photo smaller than 50 KB.');
}

Future<Uint8List?> pickInventoryPhoto(
  BuildContext context,
  ImageSource source,
) async {
  final selected = await ImagePicker().pickImage(
    source: source,
    maxWidth: 1600,
    maxHeight: 1600,
    imageQuality: 95,
    requestFullMetadata: false,
  );
  if (selected == null || !context.mounted) return null;
  final bytes = await selected.readAsBytes();
  if (!context.mounted) return null;
  return showMkSheet<Uint8List>(
    context,
    title: 'Crop product photo',
    closeLabel: 'Close photo editor',
    child: _PhotoCrop(bytes: bytes),
  );
}

class _PhotoCrop extends StatefulWidget {
  final Uint8List bytes;
  const _PhotoCrop({required this.bytes});
  @override
  State<_PhotoCrop> createState() => _PhotoCropState();
}

class _PhotoCropState extends State<_PhotoCrop> {
  double zoom = 1;
  bool busy = false;
  String? error;
  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: MkStack(
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 320),
          child: AspectRatio(
            aspectRatio: 1,
            child: ClipRect(
              child: Transform.scale(
                scale: zoom,
                child: Image.memory(widget.bytes, fit: BoxFit.cover),
              ),
            ),
          ),
        ),
        Slider(
          value: zoom,
          min: 1,
          max: 3,
          label: 'Zoom',
          onChanged: busy ? null : (v) => setState(() => zoom = v),
        ),
        const MkLabel('Square photo, maximum 50 KB'),
        if (error != null) MkNotice(message: error!, tone: MkTone.danger),
        Row(
          children: [
            Expanded(
              child: MkButton(
                label: 'Reset',
                variant: MkButtonVariant.cancel,
                onPressed: busy ? null : () => setState(() => zoom = 1),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: MkButton(
                label: 'Use photo',
                busy: busy,
                onPressed: busy
                    ? null
                    : () async {
                        setState(() => busy = true);
                        try {
                          final result = await compute(compressInventoryPhoto, {
                            'bytes': widget.bytes,
                            'zoom': zoom,
                          });
                          if (context.mounted) Navigator.pop(context, result);
                        } catch (e) {
                          if (mounted) setState(() => error = e.toString());
                        } finally {
                          if (mounted) setState(() => busy = false);
                        }
                      },
              ),
            ),
          ],
        ),
      ],
    ),
  );
}
