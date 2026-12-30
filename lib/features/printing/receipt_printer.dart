import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../core/network/api_client.dart';
import 'barcode_document.dart';
import 'barcode_layout.dart';
import 'receipt_document.dart';

part 'barcode_printer.dart';

typedef PrinterConfig = Map<String, dynamic>;

class ReceiptPrinter {
  static const channel = MethodChannel('mkpos/printer');
  static const storageKey = 'mkpos.device.printer.v1';
  static const _storage = FlutterSecureStorage(
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.unlocked_this_device,
    ),
  );
  static bool get android =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  static bool _busy = false;
  static const defaults = <String, dynamic>{
    'connection': 'system',
    'paper': '80mm',
    'host': '',
    'port': 9100,
    'address': '',
    'copies': 1,
    'cut': false,
    'color': true,
    'landscape': false,
    'bluetooth_mode': 'standard',
  };

  static bool supportsPaper(String connection, String paper) =>
      receiptWidths.containsKey(paper) &&
      (connection == 'system' || paper.endsWith('mm'));

  static PrinterConfig validate(Map input) {
    final c = <String, dynamic>{
      for (final e in defaults.entries) e.key: input[e.key] ?? e.value,
    };
    final mode = c['connection'], paper = c['paper'];
    if (!['system', 'bluetooth', 'tcp'].contains(mode) ||
        (!android && mode != 'system')) {
      throw const ApiException('Choose a supported connection.');
    }
    if (paper is! String || !supportsPaper(mode, paper)) {
      throw const ApiException('Choose a supported paper size.');
    }
    c['host'] = c['host'].toString().trim();
    if (mode == 'tcp' &&
        !RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9.-]{0,252}$').hasMatch(c['host'])) {
      throw const ApiException(
        'Enter an IP address or hostname without a URL or path.',
      );
    }
    if (mode == 'bluetooth' &&
        !RegExp(r'^([A-F0-9]{2}:){5}[A-F0-9]{2}$').hasMatch(c['address'])) {
      throw const ApiException('Select a paired Bluetooth printer.');
    }
    if (!['standard', 'compatibility'].contains(c['bluetooth_mode'])) {
      throw const ApiException('Choose a Bluetooth print mode.');
    }
    for (final (k, max) in const [('port', 65535), ('copies', 10)]) {
      final n = int.tryParse(c[k].toString());
      if (n == null || n < 1 || n > max) {
        if (k == 'port' && mode != 'tcp' || k == 'copies' && mode == 'system') {
          c[k] = defaults[k];
          continue;
        }
        throw ApiException(
          '${k == 'port' ? 'Port' : 'Copies'} must be a whole number from 1 to $max.',
        );
      }
      c[k] = n;
    }
    for (final k in ['cut', 'landscape', 'color']) {
      if (c[k] is! bool) throw const ApiException('Invalid print options.');
    }
    return c;
  }

  static Future<PrinterConfig> load() async {
    final raw = await _storage.read(key: storageKey);
    if (raw == null) return {...defaults};
    try {
      return validate(jsonDecode(raw) as Map);
    } catch (_) {
      throw const ApiException(
        'Printer settings are invalid. Save a new setup on this device.',
      );
    }
  }

  static Future<void> save(PrinterConfig c) async {
    if (_busy) throw const ApiException('Finish the current print job first.');
    await _storage.write(key: storageKey, value: jsonEncode(validate(c)));
  }

  static Future<T> invoke<T>(String method, [Map? args]) async {
    try {
      return await channel.invokeMethod<T>(method, args) as T;
    } on PlatformException catch (e) {
      throw ApiException(e.message ?? 'Printer operation failed.');
    } on MissingPluginException {
      throw const ApiException('Android printer service is unavailable.');
    }
  }

  static Future<String> check(PrinterConfig profile) async {
    final c = validate(profile);
    if (c['connection'] == 'system') {
      return 'Use Test print to open the system print dialog.';
    }
    return invoke<String>('check', c);
  }

  static ReceiptDocument document(
    Map receipt,
    Map settings,
    PrinterConfig profile,
  ) => ReceiptDocument(
    receipt,
    settings,
    profile['paper'],
    landscape: profile['paper'] == 'a4' && profile['landscape'] == true,
  );
  static Future<Uint8List> preview(
    Map receipt,
    Map settings,
    PrinterConfig profile,
  ) async {
    final doc = document(receipt, settings, profile);
    if (android) {
      return invoke<Uint8List>('preview', {
        ...profile,
        'html': await doc.build(),
      });
    }
    final bytes = await _pdf(doc);
    final image = await Printing.raster(bytes, pages: [0], dpi: 144).first;
    return image.toPng();
  }

  static Future<String> print(
    Map receipt,
    Map settings, {
    required String title,
    required bool Function() allowed,
    PrinterConfig? profile,
  }) async {
    if (_busy) throw const ApiException('Another print job is active.');
    _busy = true;
    try {
      final c = validate(profile ?? await load());
      final doc = document(receipt, settings, c);
      if (android) {
        final html = await doc.build();
        if (!allowed()) return 'cancelled';
        return await invoke<String>('print', {
          ...c,
          'html': html,
          'title': title,
        });
      }
      final pdf = await _pdf(doc);
      if (!allowed()) return 'cancelled';
      final completed = await Printing.layoutPdf(
        name: title,
        format: _format(doc),
        dynamicLayout: false,
        onLayout: (_) => pdf,
      );
      return completed ? 'completed' : 'cancelled';
    } finally {
      _busy = false;
    }
  }

  static PdfPageFormat _format(ReceiptDocument doc) => PdfPageFormat(
    doc.paperWidth * PdfPageFormat.mm,
    (doc.paper == 'a5' ? 210 : 297) * PdfPageFormat.mm,
    marginAll: 0,
  );
  static Future<Uint8List> _pdf(ReceiptDocument doc) async {
    final format = _format(doc);
    if ((await Printing.info()).canConvertHtml) {
      // The bundled printing plugin exposes WebKit HTML rendering on iOS.
      // ignore: deprecated_member_use
      return Printing.convertHtml(html: await doc.build(), format: format);
    }
    final text = doc.receipt['text']?.toString() ?? '';
    if (text.isEmpty) {
      throw const ApiException(
        'This device needs a text fallback for printing.',
      );
    }
    final font = pw.Font.ttf(
      await rootBundle.load('assets/fonts/NotoSansMyanmar.ttf'),
    );
    final pdf = pw.Document();
    pdf.addPage(
      pw.MultiPage(
        pageFormat: format,
        margin: pw.EdgeInsets.fromLTRB(
          doc.marginLeft * PdfPageFormat.mm,
          8,
          doc.marginRight * PdfPageFormat.mm,
          8,
        ),
        build: (_) => [
          for (final (i, line) in text.split('\n').indexed)
            pw.SizedBox(
              width: double.infinity,
              child: pw.Text(
                line,
                style: pw.TextStyle(
                  font: font,
                  fontSize: (i == 0 ? doc.headerFontSize : doc.bodyFontSize)
                      .toDouble(),
                  lineSpacing:
                      doc.bodyFontSize * (doc.lineHeight - 1).toDouble(),
                ),
                textAlign: i != 0
                    ? pw.TextAlign.left
                    : switch (doc.headerAlignment) {
                        'right' => pw.TextAlign.right,
                        'center' => pw.TextAlign.center,
                        _ => pw.TextAlign.left,
                      },
              ),
            ),
        ],
      ),
    );
    return pdf.save();
  }
}
