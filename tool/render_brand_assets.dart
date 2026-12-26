// Run with flutter test --no-pub tool/render_brand_assets.dart after configuring
// the platforms. Use Flutter's renderer for the legacy and iOS raster assets.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as image;
import 'package:mkpos_mobile/core/ui/mkpos_mark.g.dart';

Future<void> render(String file, int pixels, {double fraction = 1}) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  final opaque = fraction < 1;
  if (opaque) canvas.drawColor(const ui.Color(0xffffffff), ui.BlendMode.src);
  final inset = pixels * (1 - fraction) / 2;
  canvas.translate(inset, inset);
  canvas.scale(pixels * fraction / MkposMark.size);
  MkposMark.paint(canvas);
  final picture = recorder.endRecording();
  final result = await picture.toImage(pixels, pixels);
  final bytes = await result.toByteData(format: ui.ImageByteFormat.png);
  result.dispose();
  picture.dispose();
  final png = bytes!.buffer.asUint8List();
  // The App Store disallows an alpha channel, even with fully opaque pixels.
  File(file).writeAsBytesSync(
    opaque
        ? image.encodePng(image.decodePng(png)!.convert(numChannels: 3))
        : png,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('Render platform icons and launch images', () async {
    const res = 'android/app/src/main/res';
    for (final entry in const {
      'mdpi': 48,
      'hdpi': 72,
      'xhdpi': 96,
      'xxhdpi': 144,
      'xxxhdpi': 192,
    }.entries) {
      await render(
        '$res/mipmap-${entry.key}/ic_launcher.png',
        entry.value,
        fraction: .64,
      );
    }
    const assets = 'ios/Runner/Assets.xcassets';
    for (final scale in [1, 2, 3]) {
      final suffix = scale == 1 ? '' : '@${scale}x';
      await render(
        '$assets/LaunchImage.imageset/LaunchImage$suffix.png',
        128 * scale,
      );
    }
    const dir = '$assets/AppIcon.appiconset';
    final entries =
        jsonDecode(File('$dir/Contents.json').readAsStringSync())['images']
            as List;
    for (final icon in entries) {
      final points = double.parse(icon['size'].split('x').first);
      final scale = int.parse(icon['scale'][0]);
      await render(
        "$dir/${icon['filename']}",
        (points * scale).round(),
        fraction: .64,
      );
    }
  });
}
