import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/network/api_client.dart';
import 'barcode_layout.dart';

class BarcodePaper {
  final List<double> mm;
  final bool name, value;
  BarcodePaper._(this.mm, this.name, this.value);
  factory BarcodePaper(Map settings, String format) {
    final defaults = barcodeLayouts['sheet_a4_3x8']!;
    var sizes =
        barcodeLayouts[format]?.map((n) => n.toDouble()).toList() ??
        [
          for (final (i, k) in barcodeGeometryKeys.indexed)
            double.tryParse('${settings['barcode_${k}_mm']}') ??
                defaults[i].toDouble(),
        ];
    if (format == 'custom_roll') {
      sizes = [sizes[2], sizes[3], sizes[2], sizes[3], 0, 0, 0, 0];
    }
    bool flag(String k) =>
        settings[k] == null || settings[k] == true || '${settings[k]}' == '1';
    if (sizes.any((n) => !n.isFinite || n < 0) ||
        sizes[0] > 400 ||
        sizes[1] > 600 ||
        sizes[2] < 15 ||
        sizes[3] < 18 ||
        sizes[2] + 2 * sizes[4] > sizes[0] ||
        sizes[3] + 2 * sizes[5] > sizes[1]) {
      throw const ApiException('The sticker and margins must fit on the page.');
    }
    return BarcodePaper._(
      sizes,
      flag('barcode_show_name'),
      flag('barcode_show_value'),
    );
  }
  int _across(int i) =>
      ((mm[i] - 2 * mm[4 + i] + mm[6 + i]) / (mm[2 + i] + mm[6 + i]) + 1e-8)
          .floor();
  int get columns => _across(0);
  int get capacity => columns * _across(1);
  PdfPageFormat get page => PdfPageFormat(
    mm[0] * PdfPageFormat.mm,
    mm[1] * PdfPageFormat.mm,
    marginAll: 0,
  );
  Future<Uint8List> render(List<Map<String, dynamic>> products) async {
    const unit = PdfPageFormat.mm;
    final font = pw.Font.ttf(
      await rootBundle.load('assets/fonts/NotoSansMyanmar.ttf'),
    );
    final doc = pw.Document(theme: pw.ThemeData.withFont(base: font));
    final code = pw.Barcode.code128();
    final width = (mm[2] - 6) * unit;
    final height = (mm[3] - 4 - (name ? 5 : 0) - (value ? 4 : 0)) * unit;
    pw.Widget text(String s, double h) => pw.SizedBox(
      width: width,
      height: h * unit,
      child: pw.FittedBox(
        fit: pw.BoxFit.scaleDown,
        child: pw.Text(s, style: const pw.TextStyle(fontSize: 9), maxLines: 1),
      ),
    );
    for (int offset = 0; offset < products.length; offset += capacity) {
      final batch = products.sublist(
        offset,
        math.min(offset + capacity, products.length),
      );
      doc.addPage(
        pw.Page(
          pageFormat: page,
          margin: pw.EdgeInsets.zero,
          build: (_) => pw.Stack(
            fit: pw.StackFit.expand,
            children: [
              for (final (j, row) in batch.indexed)
                pw.Positioned(
                  left: (mm[4] + (j % columns) * (mm[2] + mm[6]) + 3) * unit,
                  top: (mm[5] + (j ~/ columns) * (mm[3] + mm[7]) + 2) * unit,
                  child: pw.Column(
                    children: [
                      if (name) text('${row['name'] ?? ''}', 5),
                      pw.BarcodeWidget(
                        barcode: code,
                        data: row['barcode'].toString(),
                        drawText: false,
                        width: width,
                        height: height,
                      ),
                      if (value) text(row['barcode'].toString(), 4),
                    ],
                  ),
                ),
            ],
          ),
        ),
      );
    }
    return doc.save();
  }
}
