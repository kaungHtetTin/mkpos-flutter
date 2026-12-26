// Generated from assets/branding/mkpos-mark.svg by tool/configure-platforms.mjs.
import 'dart:ui' as ui;

abstract final class MkposMark {
  static const size = 128.0;
  static final _letter = ui.Path()
    ..moveTo(0.2, 83.2)
    ..lineTo(7, 4.6)
    ..quadraticBezierTo(7.4, 0, 12, 0)
    ..lineTo(25.2, 0)
    ..quadraticBezierTo(28, 0, 29.8, 2.3)
    ..lineTo(64, 45.1)
    ..lineTo(98.2, 2.3)
    ..quadraticBezierTo(100, 0, 102.8, 0)
    ..lineTo(116, 0)
    ..quadraticBezierTo(120.6, 0, 121, 4.6)
    ..lineTo(127.8, 83.2)
    ..quadraticBezierTo(128.2, 88.4, 123, 88.4)
    ..lineTo(108.9, 88.4)
    ..quadraticBezierTo(104.4, 88.4, 104, 84)
    ..lineTo(99.4, 34.1)
    ..lineTo(68, 73.7)
    ..cubicTo(66, 76.4, 62, 76.4, 60, 73.7)
    ..lineTo(28.6, 34.1)
    ..lineTo(24, 84)
    ..quadraticBezierTo(23.6, 88.4, 19.1, 88.4)
    ..lineTo(5, 88.4)
    ..quadraticBezierTo(-0.2, 88.4, 0.2, 83.2)
    ..close();
  static final _smile = ui.Path()
    ..moveTo(0.8, 97.5)
    ..cubicTo(-0.5, 95.7, 1.3, 93.8, 3.2, 95.3)
    ..cubicTo(18.2, 107.4, 41.5, 116, 64, 116)
    ..cubicTo(86.5, 116, 109.8, 107.4, 124.8, 95.3)
    ..cubicTo(126.7, 93.8, 128.5, 95.7, 127.2, 97.5)
    ..cubicTo(112.8, 117, 88.4, 128, 64, 128)
    ..cubicTo(39.6, 128, 15.2, 117, 0.8, 97.5)
    ..close();
  static final _ink = ui.Paint()
    ..shader = ui.Gradient.linear(
      const ui.Offset(12, 116),
      const ui.Offset(112, 4),
      const [ui.Color(0xff64A6DE), ui.Color(0xffA6CEEE)],
    );
  static void paint(ui.Canvas canvas, {double smileLift = 0}) {
    canvas.drawPath(_letter, _ink);
    canvas.save();
    canvas.translate(0, size);
    canvas.scale(1, 1 + smileLift);
    canvas.translate(0, -size);
    canvas.drawPath(_smile, _ink);
    canvas.restore();
  }
}
