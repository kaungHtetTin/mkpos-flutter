import 'dart:convert';
import 'dart:typed_data';

import '../../core/network/api_client.dart';
import '../purchases/purchase_documents.dart' show csvCell;

const productCsvLimit = 5 * 1024 * 1024;

Future<({Uint8List bytes, int count})> productCsv(
  Map<String, String> filters,
  List<String> types,
  Future<Object?> Function(String) read,
) async {
  final out = StringBuffer('\ufeff');
  void line(List<Object?> values) => out.write(
    '${values.map((v) => v is num ? v.toString() : csvCell(v)).join(',')}\r\n',
  );
  line([
    'Name',
    'SKU',
    'Barcode',
    'Category',
    'Base Unit',
    'Purchase Unit',
    'Units per Purchase Unit',
    'Cost',
    'Stock',
    'Low Stock Alert',
    ...types,
  ]);
  final seen = <Object>{};
  var offset = 0;
  while (true) {
    final params = {
      ...filters,
      'limit': '500',
      'offset': '$offset',
      'with_total': 'true',
    };
    final page = await read('/products?${Uri(queryParameters: params).query}');
    if (page is! Map || page['items'] is! List || page['total'] is! num) {
      throw const ApiException('Invalid product list.');
    }
    final rows = page['items'] as List;
    final before = seen.length;
    for (final row in rows.cast<Map>()) {
      if (row['id'] == null || !seen.add(row['id'])) continue;
      final prices = {
        for (final p in (row['prices'] as List? ?? []).whereType<Map>())
          '${p['name']}'.toLowerCase(): p['price'],
      };
      final purchase = row['purchase_unit'] ?? '';
      num number(Object? v) => num.tryParse('$v') ?? 0;
      line([
        row['name'],
        row['sku'],
        row['barcode'],
        row['category'],
        row['base_unit'] ?? 'Unit',
        purchase,
        purchase == '' ? 1 : row['purchase_conversion_factor'] ?? 1,
        number(row['cost']),
        number(row['stock']),
        number(row['low_stock_threshold']),
        for (final type in types)
          number(
            prices[type.toLowerCase()] ??
                (type.toLowerCase() == 'retail' ? row['price'] : 0),
          ),
      ]);
    }
    offset += rows.length;
    if (offset >= page['total']) break;
    if (before == seen.length) {
      throw const ApiException('Invalid product list.');
    }
  }
  return (bytes: utf8.encode(out.toString()), count: seen.length);
}

// Parse records, including doubled quotes, embedded line breaks and CRLF.
List<Map<String, dynamic>> reviewProducts(Uint8List bytes) {
  if (bytes.isEmpty || bytes.length > productCsvLimit) {
    throw const ApiException('Choose a UTF-8 CSV up to 5 MB.');
  }
  final String text;
  try {
    text = utf8.decode(bytes);
  } on FormatException {
    throw const ApiException('Choose a UTF-8 CSV up to 5 MB.');
  }
  final result = <Map<String, dynamic>>[];
  final seen = {'sku': <String>{}, 'barcode': <String>{}};
  final cell = StringBuffer();
  var cells = <String>[], headers = <String>[];
  bool quoted = false, closed = false;
  int record = 0;
  void endCell() {
    cells.add(cell.toString().trim());
    cell.clear();
    closed = false;
  }

  void endRow() {
    endCell();
    record++;
    final values = cells;
    cells = [];
    if (record == 1) {
      headers = values.map((s) => s.toLowerCase()).toList();
      if (!headers.contains('name') ||
          headers.contains('') ||
          headers.toSet().length != headers.length) {
        throw const ApiException('Use unique column headings including Name.');
      }
      return;
    }
    if (values.every((s) => s.isEmpty)) return;
    if (result.length >= 5000) {
      throw const ApiException('Import at most 5,000 products at a time.');
    }
    final row = {
      for (var i = 0; i < headers.length; i++)
        headers[i]: i < values.length ? values[i] : '',
    };
    String get(List<String> names) => names
        .map((k) => row[k] ?? '')
        .firstWhere((v) => v.isNotEmpty, orElse: () => '');
    final errors = <String>[];
    if (values.length != headers.length) {
      errors.add('Column count does not match.');
    }
    if (row['name']!.isEmpty) errors.add('Product name is required.');
    if ([
      'name',
      'sku',
      'barcode',
      'category',
    ].any((k) => (row[k] ?? '').runes.length > 255)) {
      errors.add('Product details exceed 255 characters.');
    }
    num number(
      List<String> keys, {
      bool whole = false,
      num? min,
      num? max,
      num fallback = 0,
    }) {
      var raw = get(keys);
      if (raw.isEmpty) return fallback;
      if (RegExp(r'^-?\d{1,3}(,\d{3})+(\.\d+)?$').hasMatch(raw)) {
        raw = raw.replaceAll(',', '');
      }
      final n = num.tryParse(raw);
      if (n == null ||
          !n.isFinite ||
          raw.toLowerCase().contains('x') ||
          whole && n % 1 != 0 ||
          min != null && n < min ||
          max != null && n > max) {
        errors.add('Invalid number in ${keys.first}.');
      }
      return n ?? fallback;
    }

    final stock = number(['stock']);
    final cost = number(['cost'], whole: true, min: 0);
    final prices = <String, num>{};
    number([
      'low stock alert',
      'low_stock_alert',
      'low_stock_threshold',
    ], min: 0);
    for (final k in headers.where(
      (k) =>
          const {'price', 'retail', 'wholesale', 'credit'}.contains(k) ||
          k.endsWith(' price'),
    )) {
      prices[k] = number([k], whole: true, min: 0);
    }
    final base = get(['base unit', 'base_unit']),
        purchase = get(['purchase unit', 'purchase_unit']);
    final factor = number(
      ['units per purchase unit', 'purchase_conversion_factor'],
      min: 1,
      max: 1000000,
      fallback: 1,
    );
    if (base.runes.length > 50 ||
        purchase.runes.length > 50 ||
        purchase.isNotEmpty &&
            (factor <= 1 ||
                purchase.toLowerCase() ==
                    (base.isEmpty ? 'unit' : base.toLowerCase()))) {
      errors.add('Check purchase unit and conversion.');
    }
    var status = errors.isEmpty ? 'valid' : 'invalid';
    if (errors.isEmpty) {
      for (final entry in seen.entries) {
        final value = (row[entry.key] ?? '').toLowerCase();
        if (value.isNotEmpty && entry.value.contains(value)) {
          status = 'skipped';
          errors.add('Duplicate SKU or barcode.');
          break;
        }
      }
      if (status == 'valid') {
        for (final entry in seen.entries) {
          entry.value.add((row[entry.key] ?? '').toLowerCase());
        }
      }
    }
    result.add({
      'row_number': record,
      'sku': row['sku'],
      'barcode': row['barcode'],
      'stock': get(['stock']).isEmpty ? stock : row['stock'],
      'cost': get(['cost']).isEmpty ? cost : row['cost'],
      'prices': prices,
      'name': row['name'],
      'status': status,
      'errors': errors,
    });
  }

  for (var i = 0; i < text.length; i++) {
    final ch = text[i];
    if (quoted) {
      if (ch != '"') {
        cell.write(ch);
      } else if (i + 1 < text.length && text[i + 1] == '"') {
        cell.write('"');
        i++;
      } else {
        quoted = false;
        closed = true;
      }
    } else if (ch == ',') {
      endCell();
    } else if (ch == '\n' || ch == '\r') {
      endRow();
      if (ch == '\r' && i + 1 < text.length && text[i + 1] == '\n') i++;
    } else if (ch == '"' && cell.isEmpty && !closed) {
      quoted = true;
    } else if (ch == '"' || closed && ch.trim().isNotEmpty) {
      throw const ApiException('Invalid CSV quoting.');
    } else {
      cell.write(ch);
    }
  }
  if (quoted) throw const ApiException('Invalid CSV quoting.');
  if (cells.isNotEmpty || cell.isNotEmpty || closed) endRow();
  if (result.isEmpty) throw const ApiException('No products in this file.');
  return result;
}
