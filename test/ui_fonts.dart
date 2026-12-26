import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void useUiFonts() {
  setUpAll(() async {
    await (FontLoader(
      'MkPhosphor',
    )..addFont(rootBundle.load('assets/fonts/MkPhosphor.ttf'))).load();
    await (FontLoader(
      'Inter',
    )..addFont(rootBundle.load('assets/fonts/Inter.ttf'))).load();
    await (FontLoader(
      'NotoSansMyanmar',
    )..addFont(rootBundle.load('assets/fonts/NotoSansMyanmar.ttf'))).load();
    if (Platform.environment['MKPOS_UI_SCREENSHOTS'] == '1') {
      var dir = File(Platform.resolvedExecutable).parent;
      while (!Directory('${dir.path}/artifacts/material_fonts').existsSync() &&
          dir.parent.path != dir.path) {
        dir = dir.parent;
      }
      for (final font in [
        ('Roboto', 'roboto-regular.ttf'),
        ('MaterialIcons', 'materialicons-regular.otf'),
      ]) {
        await (FontLoader(font.$1)..addFont(
              Future.value(
                ByteData.sublistView(
                  File('${dir.path}/artifacts/material_fonts/${font.$2}')
                      .readAsBytesSync(),
                ),
              ),
            ))
            .load();
      }
    }
  });
}
