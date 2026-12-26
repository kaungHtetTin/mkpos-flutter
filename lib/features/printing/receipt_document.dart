import 'dart:convert';

import 'package:flutter/services.dart';

import '../../core/network/api_client.dart';

part 'receipt_css.dart';

const receiptWidths = {
  '50mm': 50,
  '58mm': 58,
  '80mm': 80,
  '85mm': 85,
  'a5': 148,
  'a4': 210,
};

/// The server supplies the escaped fragment and the layout for the sale.
/// A printer's paper belongs to this device and takes priority over both.
class ReceiptDocument {
  ReceiptDocument(
    this.receipt,
    this.settings,
    this.paper, {
    this.landscape = false,
  });
  final Map receipt, settings;
  final String paper;
  final bool landscape;
  bool get documentPaper => paper == 'a4' || paper == 'a5';
  int get paperWidth =>
      landscape && paper == 'a4' ? 297 : receiptWidths[paper] ?? 80;
  int get contentWidth => paper == 'a4'
      ? 148
      : paper == 'a5'
      ? 118
      : paperWidth;
  Object? _get(String key) =>
      receipt['layout']?[key] ?? settings['receipt_$key'];
  num bound(String key, num fallback, num min, num max) {
    final n = num.tryParse(_get(key).toString());
    return n != null && n.isFinite ? n.clamp(min, max) : fallback;
  }

  num get marginLeft => bound('margin_left', 3, 0, documentPaper ? 30 : 12);
  num get marginRight => bound('margin_right', 3, 0, documentPaper ? 30 : 12);
  num get headerFontSize => bound('header_font_size', 11, 7, 24);
  num get bodyFontSize => bound(
    'body_font_size',
    switch (paper) {
      '50mm' || '58mm' => 7.5,
      '85mm' => 8.5,
      'a5' => 10,
      'a4' => 10.5,
      _ => 8.2,
    },
    6,
    18,
  );
  num get lineHeight => bound('line_height', 1.45, 1, 2.2);
  String get headerAlignment => switch (_get('header_alignment')) {
    'left' => 'left',
    'right' => 'right',
    _ => 'center',
  };

  static String? _fontCss;
  static Future<String> _fonts() async {
    final rules = StringBuffer();
    for (final (lang, range) in const [
      ('myanmar', 'U+1000-109F,U+200C-200D,U+25CC,U+A9E0-A9FF,U+AA60-AA7F'),
      ('latin', 'U+0000-00FF,U+2000-206F,U+20A0-20CF'),
    ]) {
      for (final weight in [400, 700]) {
        final bytes = await rootBundle.load(
          'assets/receipt/$lang-$weight-normal.woff2',
        );
        final data = base64Encode(
          bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
        );
        rules.writeln(
          "@font-face{font-family:MKPOSReceipt;font-weight:$weight;src:url('data:font/woff2;base64,$data') format('woff2');unicode-range:$range}",
        );
      }
    }
    return rules.toString();
  }

  // Accept only the static tags used by ReceiptRenderer and inline shop logos.
  static final _tags = RegExp(r'<[^>]*>');
  static final _allowed = RegExp(
    r'^</?(?:div|header|span|strong|table|thead|tbody|tr|th|td|br|b|p|h2|hr|small|pre)(?: class="[a-zA-Z0-9_ -]+")?\s*/?>$',
  );
  static final _logo = RegExp(
    r'^<img class="receipt-logo" src="data:image/(?:png|jpeg|webp);base64,[A-Za-z0-9+/=]+" alt="">$',
  );
  String get fragment {
    final html = (receipt['html'] ?? receipt['receipt_html'] ?? '')
        .toString()
        .trim();
    if (html.isNotEmpty &&
        !html.replaceAll(_tags, '').contains('<') &&
        _tags
            .allMatches(html)
            .every((m) => _allowed.hasMatch(m[0]!) || _logo.hasMatch(m[0]!))) {
      return html;
    }
    final text = (receipt['text'] ?? receipt['receipt_text'] ?? '').toString();
    if (text.isEmpty) {
      throw const ApiException(
        'The server did not provide a printable receipt.',
      );
    }
    return '<pre class="receipt-document receipt-text-fallback">${const HtmlEscape().convert(text)}</pre>';
  }

  Future<String> build() async {
    final content = fragment;
    final page = documentPaper
        ? '${paper.toUpperCase()}${landscape && paper == "a4" ? " landscape" : ""}'
        : 'auto';
    final kind = documentPaper
        ? 'receipt-document-paper'
        : 'receipt-thermal-paper';
    final table = content.contains('class="receipt-items-table"')
        ? ' has-table'
        : '';
    final fonts = _fontCss ??= await _fonts();
    return """<!doctype html><html><head><meta charset="utf-8">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; font-src data:; img-src data:; script-src 'none'; base-uri 'none'; form-action 'none'">
<meta name="viewport" content="width=device-width">
<style>$fonts
@page { size: $page; margin: ${documentPaper ? '0 0 18mm' : '0'}; }
$css
</style></head><body><div class="receipt-shell $kind$table">$content</div></body></html>""";
  }
}
