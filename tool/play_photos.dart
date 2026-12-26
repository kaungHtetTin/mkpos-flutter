import 'dart:io';

import 'package:image/image.dart' as img;

void main() {
  const path = '../playstore/product-photos';
  final atlas = img.decodePng(File('$path/cafe-atlas.png').readAsBytesSync())!;
  for (int i = 0; i < 16; i++) {
    final unit = atlas.width / 4;
    final tile = img.copyCrop(
      atlas,
      x: ((i % 4) * unit).round() + 2,
      y: ((i ~/ 4) * unit).round() + 2,
      width: unit.floor() - 4,
      height: unit.floor() - 4,
    );
    File('$path/${i + 1}.jpg')
        .writeAsBytesSync(img.encodeJpg(tile, quality: 97));
  }
}
