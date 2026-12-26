// Render the store artwork directly from the app's vector mark and demo catalogue.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mkpos_mobile/core/ui/mkpos_mark.g.dart';

import 'ui_fonts.dart';

import 'package:image/image.dart' as png;

const path = '../playstore';
Future<void> save(ui.PictureRecorder rec, String name, int w, int h) async {
  final pic = rec.endRecording();
  final img = await pic.toImage(w, h);
  final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
  await File('$path/graphics/$name.png').writeAsBytes(
    png.encodePng(
      png.Image.fromBytes(
        width: w,
        height: h,
        bytes: data!.buffer,
        numChannels: 4,
      ).convert(numChannels: name.startsWith('icon') ? 4 : 3),
      level: 4,
    ),
  );
  img.dispose();
  pic.dispose();
}

void mark(Canvas canvas, double cx, double cy, double extent) {
  canvas.save();
  canvas.translate(cx - extent / 2, cy - extent / 2);
  canvas.scale(extent / MkposMark.size);
  MkposMark.paint(canvas);
  canvas.restore();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  useUiFonts();
  test('Play graphics', () async {
    final icon = ui.PictureRecorder();
    final view = Canvas(icon);
    view.drawColor(Colors.white, BlendMode.src);
    mark(view, 256, 256, 334);
    await save(icon, 'icon-512', 512, 512);
    final photos = <int, ui.Image>{};
    for (final id in [1, 2, 4, 5]) {
      final codec = await ui.instantiateImageCodec(
        File('$path/product-photos/$id.jpg').readAsBytesSync(),
      );
      photos[id] = (await codec.getNextFrame()).image;
      codec.dispose();
    }
    for (final my in [false, true]) {
      final rec = ui.PictureRecorder();
      final c = Canvas(rec);
      const b = Rect.fromLTWH(0, 0, 1024, 500);
      c.drawRect(
        b,
        Paint()
          ..shader = const LinearGradient(
            colors: [Color(0xff082f31), Color(0xff045445), Color(0xff0a8264)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ).createShader(b),
      );
      for (int i = 0; i < 10; i++) {
        final x = 350 + i * 24.0;
        c.drawPath(
          Path()
            ..moveTo(x, 501)
            ..cubicTo(x + 275, 352, x + 130, 131, x + 420, -2),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.3
            ..color = const Color(0x17c3ffe2),
        );
      }
      void tile(int id, double x, double y, double side, double r) {
        c.save();
        c.translate(x, y);
        c.rotate(r);
        final box = Rect.fromCenter(
          center: Offset.zero,
          width: side,
          height: side,
        );
        final rect = RRect.fromRectAndRadius(box, Radius.circular(side * .17));
        c.drawShadow(
          Path()..addRRect(rect),
          const Color(0xaa001c16),
          16,
          false,
        );
        c.drawRRect(rect, Paint()..color = const Color(0xfff7fdf9));
        c.clipRRect(rect.deflate(5));
        final img = photos[id]!;
        c.drawImageRect(
          img,
          Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
          box,
          Paint()..filterQuality = FilterQuality.high,
        );
        c.restore();
      }

      tile(1, 674, 143, 185, -.12);
      tile(2, 866, 169, 168, .105);
      tile(4, 650, 337, 170, .10);
      tile(5, 843, 357, 185, -.105);
      c.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(76, 111, 84, 84),
          const Radius.circular(24),
        ),
        Paint()..color = Colors.white,
      );
      mark(c, 118, 153, 54);
      void line(TextSpan span, double top) {
        final text = TextPainter(text: span, textDirection: TextDirection.ltr)
          ..layout();
        expect(text.width, lessThan(477));
        text.paint(c, Offset(74, top));
        text.dispose();
      }

      line(
        const TextSpan(
          text: 'MKPOS',
          style: TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w800,
            fontSize: 72,
            letterSpacing: -3,
            color: Colors.white,
          ),
          children: [
            TextSpan(
              text: ' Plus',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: Color(0xffa0f3d4),
              ),
            ),
          ],
        ),
        217,
      );
      line(
        TextSpan(
          text: my
              ? 'အရောင်း၊ ကုန်ပစ္စည်းနဲ့ အွန်လိုင်းဆိုင်'
              : 'Sales, stock and your online shop',
          style: TextStyle(
            fontFamily: my ? 'NotoSansMyanmar' : 'Inter',
            fontWeight: FontWeight.w500,
            fontSize: my ? 25 : 26,
            color: const Color(0xffddf5ec),
          ),
        ),
        326,
      );
      await save(rec, my ? 'feature-my' : 'feature-en', 1024, 500);
    }
    for (final img in photos.values) {
      img.dispose();
    }
  });
}
