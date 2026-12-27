// Run on Android using flutter run -t tool/printer_smoke.dart.
// No login, real printers, saved profiles, or business data are involved.
import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:image/image.dart' as img;
import 'package:mkpos_mobile/features/printing/receipt_printer.dart';
import 'package:mkpos_mobile/features/settings/settings.dart' show localSample;

void verify(bool pass, String reason) {
  if (!pass) throw StateError(reason);
}

Future<void> exercise() async {
  final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final requests = StreamController<List<int>>();
  server.listen((socket) async {
    final bytes = await socket.fold<List<int>>(
      [],
      (b, chunk) => b..addAll(chunk),
    );
    requests.add(bytes);
    await socket.close();
  });
  final jobs = StreamIterator(requests.stream);
  try {
    final profile = ReceiptPrinter.validate({
      'connection': 'tcp',
      'host': '127.0.0.1',
      'port': server.port,
      'paper': '58mm',
      'cut': true,
      'copies': 2,
    });
    await ReceiptPrinter.check(profile);
    verify(await jobs.moveNext() && jobs.current.isEmpty, 'Check wrote data');
    debugPrint('MKPRINT_SMOKE check passed');
    for (final (paper, width) in [
      ('58mm', 384),
      ('80mm', 576),
      ('a5', 1000),
      ('a4', 1000),
    ]) {
      final png = await ReceiptPrinter.preview(localSample, {}, {
        ...ReceiptPrinter.defaults,
        'paper': paper,
      });
      final picture = img.decodePng(png)!;
      verify(
        picture.width == width && picture.where((p) => p.r < 160).length > 800,
        'Empty or incorrectly sized preview',
      );
      await File('${Directory.systemTemp.path}/mkprint-$paper.png')
          .writeAsBytes(png);
      debugPrint('MKPRINT_SMOKE $paper $width x ${picture.height}');
    }
    final result = await ReceiptPrinter.print(
      localSample,
      {},
      profile: profile,
      title: 'Local test',
      allowed: () => true,
    );
    verify(result == 'sent' && await jobs.moveNext(), 'Missing output');
    final bytes = jobs.current;
    var pos = 0;
    void command(List<int> cmd) {
      for (final b in cmd) {
        verify(bytes[pos++] == b, 'Invalid command');
      }
    }

    for (var copy = 0; copy < 2; copy++) {
      command([27, 64]);
      var ink = 0;
      while (bytes[pos] == 29) {
        command([29, 118, 48, 0, 48, 0]);
        final rows = bytes[pos] + 256 * bytes[pos + 1];
        pos += 2;
        final end = pos + 48 * rows;
        while (pos < end) {
          if (bytes[pos++] != 0) ink++;
        }
      }
      verify(ink > 300, 'Empty raster');
      command([27, 100, 3, 29, 86, 0]);
    }
    verify(bytes.length == pos, 'Unexpected extra output');
    debugPrint('MKPRINT_SMOKE PASS $pos bytes');
  } finally {
    await jobs.cancel();
    await server.close();
    await requests.close();
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final status = ValueNotifier('Testing local printer output…');
  runApp(
    Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: ValueListenableBuilder(
          valueListenable: status,
          builder: (_, value, _) => Text(value),
        ),
      ),
    ),
  );
  try {
    await exercise().timeout(const Duration(seconds: 70));
    status.value = 'Printer loopback passed';
    if (const bool.fromEnvironment('CHECK_A5_DIALOG')) {
      final result = await ReceiptPrinter.print(
        localSample,
        {},
        profile: {'paper': 'a5'},
        title: 'MKPOS A5 sample',
        allowed: () => true,
      );
      debugPrint('MKPRINT_SMOKE A5 dialog $result');
    }
  } catch (e) {
    debugPrint('MKPRINT_SMOKE FAIL $e');
    status.value = 'Printer loopback failed';
  }
}
