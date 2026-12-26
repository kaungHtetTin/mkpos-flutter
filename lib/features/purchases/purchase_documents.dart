import 'dart:convert';

import '../../core/network/api_client.dart';

import 'package:flutter/services.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../sell/sale_models.dart';

Future<void> printPurchase(Map row, String Function(Object?) money) async {
  final font = pw.Font.ttf(
    await rootBundle.load('assets/fonts/NotoSansMyanmar.ttf'),
  );
  final pdf = pw.Document(
    theme: pw.ThemeData.withFont(base: font, bold: font),
  );
  pdf.addPage(
    pw.MultiPage(
      build: (_) => [
        pw.Header(text: 'Purchase #${row['id']}'),
        for (final key in [
          'supplier_name',
          'reference_no',
          'purchase_date',
          'payment_method',
        ])
          if (row[key] != null) pw.Text(row[key].toString()),
        pw.Divider(),
        for (final i in row['items'] as List)
          pw.Text(
            '${i['product_name']}  ${i['quantity']} ${i['unit_name']} + ${i['foc_quantity'] ?? 0} FOC  x  ${money(i['unit_cost'])}   ${money(i['line_total'])}',
          ),
        pw.Divider(),
        pw.Text('Total: ${money(row['total_cost'])}'),
        pw.Text('Paid: ${money(row['paid_amount'])}'),
        pw.Text('Balance: ${money(row['credit_amount'])}'),
        pw.Text(row['note'] ?? ''),
      ],
    ),
  );
  final bytes = await pdf.save();
  await Printing.layoutPdf(
    name: 'Purchase-${row['id']}',
    onLayout: (_) async => bytes,
  );
}

String csvCell(Object? value) {
  var text = (value ?? '').toString();
  if (RegExp(r'^\d{4}-\d{2}-\d{2}(?:[ T]\d{2}:\d{2}(?::\d{2})?)?$')
      .hasMatch(text)) {
    text = "'${text.replaceFirst('T', ' ')}";
  } else if (RegExp(r'^\s*[=+@-]').hasMatch(text)) {
    text = "'$text";
  }
  return text.contains(RegExp(r'[",\r\n]'))
      ? '"${text.replaceAll('"', '""')}"'
      : text;
}

Future<({Uint8List bytes, String filename, int count})> purchaseCsv(
  Map<String, String> filters,
  Future<Object?> Function(String) read,
) => transactionCsv('purchases', filters, read);
Future<({Uint8List bytes, String filename, int count})> transactionCsv(
  String resource,
  Map<String, String> filters,
  Future<Object?> Function(String) read,
) async {
  final sales = resource == 'sales';
  final output = StringBuffer(
    sales
        ? '\ufeffSale ID,Date,Receipt,Customer,Product,Product ID,Price Type,Paid Quantity,FOC Quantity,Issued Quantity,Unit Price,Unit Cost,Line Total,Sale Subtotal,Discount,Sale Total,Sale Paid,Sale Credit,Payment Type,Payment Method,Status\r\n'
        : '\ufeffPurchase ID,Date,Reference No.,Expected Delivery,Supplier,Product,Product ID,Unit,Paid Quantity,FOC Quantity,Received Base Quantity,Unit Cost,Effective Unit Cost,Line Total,Purchase Total,Purchase Paid,Purchase Credit,Payment Method,Status,Note\r\n',
  );
  final ids = <Object>{};
  var offset = 0, count = 0;
  while (true) {
    final query = Uri(
      queryParameters: {
        ...filters,
        'limit': '100',
        'offset': '$offset',
        'with_total': 'true',
      },
    ).query;
    final page = await read('/$resource?$query') as Map;
    final rows = page['items'] as List;
    final total = page['total'] as int?;
    if ((total ?? 0) > 50000 || offset + rows.length > 50000) {
      throw ApiException(
        'Export is limited to 50,000 $resource. Narrow your filters.',
      );
    }
    if (rows.isEmpty && offset < (total ?? 0)) {
      throw const ApiException(
        'Transaction history changed. Please retry the export.',
      );
    }
    final unique = rows.cast<Map>().where((r) => ids.add(r['id'])).toList();
    // Keep the web export's ordering and limit simultaneous detail requests.
    for (var start = 0; start < unique.length; start += 6) {
      final details = await Future.wait(
        unique
            .skip(start)
            .take(6)
            .map(
              (r) async => r['items'] is List
                  ? r
                  : await read('/$resource/${r['id']}') as Map,
            ),
      );
      for (final row in details) {
        final items = row['items'] as List;
        for (final item in items.isEmpty ? [null] : items) {
          output.write(
            (sales
                    ? [
                        row['id'],
                        row['created_at'],
                        row['receipt_no'],
                        row['customer_name'],
                        item?['product_name'],
                        item?['product_id'],
                        item?['price_type'],
                        item?['quantity'],
                        item?['foc_quantity'] ?? 0,
                        item == null
                            ? ''
                            : quantityLabel(
                                saleNumber(item['quantity']) +
                                    saleNumber(item['foc_quantity']),
                              ),
                        item?['unit_price'],
                        item?['unit_cost'],
                        item?['line_total'],
                        row['subtotal'],
                        row['discount'],
                        row['total'],
                        row['paid_amount'],
                        row['credit_amount'],
                        row['payment_type'],
                        row['payment_method'],
                        row['status'] ?? 'completed',
                      ]
                    : [
                        row['id'],
                        row['purchase_date'] ?? row['created_at'],
                        row['reference_no'],
                        row['expected_delivery'],
                        row['supplier_name'],
                        item?['product_name'],
                        item?['product_id'],
                        item?['unit_name'],
                        item?['quantity'],
                        item?['foc_quantity'] ?? 0,
                        item == null
                            ? ''
                            : quantityLabel(
                                saleNumber(item['base_quantity']) +
                                    saleNumber(item['base_foc_quantity']),
                              ),
                        item?['unit_cost'],
                        item?['effective_unit_cost'] ?? item?['unit_cost'],
                        item?['line_total'],
                        row['total_cost'],
                        row['paid_amount'],
                        row['credit_amount'],
                        row['payment_method'],
                        row['status'] ?? 'completed',
                        row['note'],
                      ])
                .map(csvCell)
                .join(','),
          );
          output.write('\r\n');
          count++;
        }
      }
    }
    offset += rows.length;
    if (rows.isEmpty || (total != null ? offset >= total : rows.length < 100)) {
      break;
    }
  }
  final timestamp = DateTime.now().toUtc().toIso8601String().replaceAll(
    RegExp('[:.]'),
    '-',
  );
  return (
    bytes: utf8.encode(output.toString()),
    filename: 'mkpos-$resource-$timestamp.csv',
    count: count,
  );
}

Uint8List contactCsvBytes(List<List<Object?>> rows) => Uint8List.fromList(
  utf8.encode(
    '\ufeff${rows.map((r) => r.map(csvCell).join(',')).join('\r\n')}\r\n',
  ),
);

Future<void> printCustomerStatement(
  String business,
  Map statement,
  String Function(Object?) money,
) async {
  final font = pw.Font.ttf(
    await rootBundle.load('assets/fonts/NotoSansMyanmar.ttf'),
  );
  final pdf = pw.Document(
    theme: pw.ThemeData.withFont(base: font, bold: font),
  );
  final customer = statement['customer'] as Map;
  final sales = statement['sales'] as List,
      payments = statement['payments'] as List;
  pdf.addPage(
    pw.MultiPage(
      maxPages: 500,
      build: (_) => [
        pw.Header(text: business),
        pw.Text("Customer statement · ${customer['name']}"),
        if (customer['phone'] != null) pw.Text(customer['phone'].toString()),
        pw.Divider(),
        pw.Text('Credit sales'),
        for (final row in sales)
          pw.Text(
            "${row['created_at']}   ${row['receipt_no']}   ${money(row['credit_amount'])}",
          ),
        pw.Divider(),
        pw.Text('Payments'),
        for (final row in payments)
          pw.Text(
            "${row['created_at']}   ${row['direction'] == 'shop_to_customer' ? 'Shop payout' : 'Customer payment'}   ${money(row['amount'])}   ${row['note'] ?? ''}",
          ),
        pw.Divider(),
        pw.Text(
          "Current balance   ${money(statement['summary']?['balance'] ?? customer['balance'])}",
        ),
      ],
    ),
  );
  final bytes = await pdf.save();
  await Printing.layoutPdf(
    name: 'Customer-statement',
    onLayout: (_) async => bytes,
  );
}
