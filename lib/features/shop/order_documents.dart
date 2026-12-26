import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../core/network/api_client.dart';
import '../purchases/purchase_documents.dart' show csvCell;
import 'order_controller.dart';
import 'customer_controller.dart';

Future<({Uint8List bytes, int count})> ordersCsv(
  Map<String, String> filters,
  Future<OrderData> Function(String) read, {
  String path = orderBase,
}) async {
  final customers = path == buyerBase, reviews = path == reviewBase;
  final output = StringBuffer(
    reviews
        ? '\ufeffReview ID,Customer,Review type,Product,Product unit,Rating,Comment,Reply,Created at (UTC),Replied at (UTC)\r\n'
        : customers
        ? '\ufeffName,Type,Phone,Email,Blocked,Orders,Completed spending by currency\r\n'
        : '\ufeffOrder ID,Reference,Customer,Created at (UTC),Order status,Payment status,Fulfillment,Payment method,Currency,Total,Requests needing review\r\n',
  );
  final seen = <Object>{};
  int offset = 0;
  while (true) {
    final query = Uri(
      queryParameters: {
        ...filters,
        'limit': reviews ? '50' : '100',
        'offset': '$offset',
      },
    ).query;
    final page = await read('$path?$query');
    final rows = orderRows(page['items']);
    final total = page['total'] as int?;
    if ((total ?? 0) > 50000 || offset + rows.length > 50000) {
      throw const ApiException(
        'Narrow the filters to export at most 50,000 records.',
      );
    }
    final before = seen.length;
    for (final r in rows) {
      if (r['id'] == null || !seen.add(r['id'])) continue;
      output.writeln(
        (reviews
                ? [
                    r['id'],
                    r['customer_name'],
                    (int.tryParse(r['target_id'].toString()) ?? 0) > 0
                        ? 'Product'
                        : 'Shop',
                    r['product_name'],
                    r['product_unit'],
                    r['rating'],
                    r['comment'],
                    r['reply'],
                    r['created_at'],
                    r['replied_at'],
                  ]
                : customers
                ? [
                    r['customer_name'],
                    r['account_type'],
                    r['phone'],
                    r['email'],
                    r['blocked'] == true ? 'Yes' : 'No',
                    r['purchase_count'],
                    orderRows(r['spending'])
                        .map((s) => orderMoney(s, s['completed_spend'] ?? 0))
                        .join('; '),
                  ]
                : [
                    r['id'],
                    r['reference'],
                    r['customer_name'],
                    r['created_at'],
                    r['status'],
                    r['payment_status'],
                    r['fulfillment'],
                    r['payment_method']?['name'],
                    r['currency'],
                    r['total'],
                    r['request_count'] ?? 0,
                  ])
            .map(csvCell)
            .join(','),
      );
    }
    offset += rows.length;
    if (total != null ? offset >= total : page['has_more'] != true) break;
    if (seen.length == before) {
      throw const ApiException('Records changed during export. Please retry.');
    }
  }
  return (
    bytes: Uint8List.fromList(utf8.encode(output.toString())),
    count: seen.length,
  );
}

Future<String?> saveOrders(
  ShopOrdersController c, {
  BuyerResults? buyers,
}) async {
  final directory = buyers?.path == buyerBase;
  final filename = directory
      ? 'shop-customers'
      : buyers == null
      ? 'online-orders'
      : 'buyer-orders';
  final noun = directory ? 'customers' : 'orders';
  final ticket = c.epoch;
  final result = await ordersCsv(buyers?.query ?? c.query, (path) {
    c.guard(ticket);
    return c.read(path);
  }, path: buyers?.path ?? orderBase);
  c.guard(ticket);
  if (result.count == 0) return 'No $noun match the current filters.';
  final path = await FilePicker.saveFile(
    dialogTitle: 'Save $noun CSV',
    fileName:
        '$filename-${DateTime.now().toIso8601String().substring(0, 10)}.csv',
    bytes: result.bytes,
    mimeType: 'text/csv',
  );
  return path == null ? null : 'Saved ${result.count} $noun to CSV.';
}

Future<Uint8List> orderPdf(ShopOrdersController c, OrderData row) async {
  final font = pw.Font.ttf(
    await rootBundle.load('assets/fonts/NotoSansMyanmar.ttf'),
  );
  final pdf = pw.Document(
    theme: pw.ThemeData.withFont(base: font, bold: font),
  );
  pdf.addPage(
    pw.MultiPage(
      build: (_) => [
        pw.Header(text: 'Order ${orderRef(row)}'),
        if (row['store_name'] != null) pw.Text(row['store_name']),
        pw.Text(c.date(row['created_at'])),
        pw.Text(
          '${prettyOrder(row['status'])} / ${prettyOrder(row['payment_status'])}',
        ),
        pw.SizedBox(height: 12),
        pw.Text(orderBuyer(row)),
        for (final key in ['phone', 'address'])
          if (row[key] != null) pw.Text(row[key]),
        pw.SizedBox(height: 12),
        pw.TableHelper.fromTextArray(
          headers: const ['Item', 'Quantity', 'Amount'],
          data: [
            for (final item in orderRows(row['items']))
              [
                item['name'],
                '${item['quantity']} ${item['unit_name'] ?? ''}',
                orderMoney(row, item['line_total'] ?? 0),
              ],
          ],
        ),
        pw.SizedBox(height: 12),
        for (final (key, title) in [
          ('subtotal', 'Subtotal'),
          ('delivery_fee', 'Delivery fee'),
          ('discount', 'Discount'),
          ('total', 'Total'),
        ])
          if (row[key] != null) pw.Text('$title: ${orderMoney(row, row[key])}'),
        if (row['delivery_fee_recipient'] == 'delivery_service')
          pw.Text('Delivery is paid directly to the delivery service.'),
        pw.Text(prettyOrder(row['fulfillment'])),
        if (row['fulfillment_instructions'] != null)
          pw.Text(row['fulfillment_instructions']),
        pw.SizedBox(height: 16),
        pw.Text('Order record. Payment status is shown above.'),
      ],
    ),
  );
  return pdf.save();
}

Future<void> printOrder(ShopOrdersController c, OrderData row) async {
  final ticket = c.epoch;
  final bytes = await orderPdf(c, row);
  c.guard(ticket);
  await Printing.layoutPdf(
    name: 'Order-${orderRef(row)}',
    onLayout: (_) async => bytes,
  );
}
