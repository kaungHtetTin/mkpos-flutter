part of 'receipt_printer.dart';

/// Device-local destination. Stock and label content still belong to Settings > Barcode.
class BarcodePrinter {
  static const storageKey = 'mkpos.device.barcode-printer.v1';
  static const protocols = {'tspl': 'TSPL', 'zpl': 'ZPL', 'escpos': 'ESC/POS'};
  static const resolutions = {'203': '203 dpi', '300': '300 dpi'};
  static const defaults = {
    ...ReceiptPrinter.defaults,
    'protocol': 'tspl',
    'dpi': '203',
    'testFormat': 'roll_40x30',
  };

  static PrinterConfig validate(Map input) {
    final c = ReceiptPrinter.validate({
      ...input,
      'paper': '80mm',
      'copies': 1,
      'cut': false,
    });
    for (final key in ['protocol', 'dpi', 'testFormat']) {
      c[key] = input[key] ?? defaults[key];
    }
    if (!protocols.containsKey(c['protocol']) ||
        !resolutions.containsKey(c['dpi']) ||
        !barcodeLayouts.containsKey(c['testFormat']) ||
        !c['testFormat'].startsWith('roll_')) {
      throw const ApiException('Check the barcode printer settings.');
    }
    return c;
  }

  static Future<PrinterConfig> load() async {
    final raw = await ReceiptPrinter._storage.read(key: storageKey);
    if (raw == null) return {...defaults};
    try {
      return validate(jsonDecode(raw) as Map);
    } catch (_) {
      throw const ApiException(
        'Printer settings are invalid. Save a new setup on this device.',
      );
    }
  }

  static Future<void> save(PrinterConfig profile) async {
    if (ReceiptPrinter._busy) {
      throw const ApiException('Finish the current print job first.');
    }
    await ReceiptPrinter._storage.write(
      key: storageKey,
      value: jsonEncode(validate(profile)),
    );
  }

  // The Code 128 start pattern always includes a one-module run. Keep every
  // bar on whole printer dots and reserve ten quiet modules on each side.
  static Map<String, dynamic> _label(
    BarcodePaper paper,
    Map product,
    int width,
  ) {
    final value = product['barcode'].toString();
    final code = pw.Barcode.code128();
    if (!code.isValid(value) || value.trim().isEmpty) {
      throw const ApiException('Invalid barcode.');
    }
    final bars = code
        .make(value, width: 1, height: 1, drawText: false)
        .whereType<pw.BarcodeBar>()
        .toList();
    final unit = bars.map((bar) => bar.width).reduce((a, b) => a < b ? a : b);
    final modules = (1 / unit).round();
    if (width < modules + 20) {
      throw const ApiException(
        'Barcode too long. Choose a wider roll or higher printer resolution.',
      );
    }
    return {
      'name': paper.name ? product['name']?.toString() ?? '' : '',
      'value': paper.value ? value : '',
      'modules': modules,
      'bars': Int32List.fromList([
        for (final bar in bars)
          if (bar.black) ...[
            (bar.left / unit).round(),
            (bar.right / unit).round(),
          ],
      ]),
    };
  }

  static Future<String> print({
    required Map settings,
    required String format,
    required List<Map<String, dynamic>> products,
    required int copies,
    required String title,
    required bool Function() allowed,
    PrinterConfig? profile,
  }) async {
    if (ReceiptPrinter._busy) {
      throw const ApiException('Another print job is active.');
    }
    ReceiptPrinter._busy = true;
    try {
      final c = profile == null ? await load() : validate(profile);
      if (!allowed()) return 'cancelled';
      if (products.isEmpty ||
          copies < 1 ||
          copies > 99 ||
          !barcodeFormats.containsKey(format)) {
        throw const ApiException('Check the barcode printer settings.');
      }
      final paper = BarcodePaper(settings, format);
      if (c['connection'] == 'system') {
        final bytes = await paper.render([
          for (final p in products)
            for (var i = 0; i < copies; i++) p,
        ]);
        if (!allowed()) return 'cancelled';
        final completed = await Printing.layoutPdf(
          name: title,
          format: paper.page,
          dynamicLayout: false,
          onLayout: (_) => bytes,
        );
        return completed ? 'completed' : 'cancelled';
      }
      if (!format.startsWith('roll_') && format != 'custom_roll') {
        throw const ApiException(
          'Choose a thermal roll for direct printing or use System print for sheets.',
        );
      }
      final dots = c['dpi'] == '300' ? 12 : 8;
      final width = (paper.mm[0] * dots).round();
      final height = (paper.mm[1] * dots).round();
      if (width > (c['protocol'] == 'escpos' ? 832 : 108 * dots) ||
          height > 200 * dots) {
        throw const ApiException('Roll size exceeds the direct printer limit.');
      }
      return await ReceiptPrinter.invoke<String>('labels', {
        ...c,
        'widthDots': width,
        'heightDots': height,
        'dotsPerMm': dots,
        'labelCopies': copies,
        'labels': [for (final p in products) _label(paper, p, width)],
      });
    } finally {
      ReceiptPrinter._busy = false;
    }
  }
}
