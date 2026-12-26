import 'dart:convert';

import 'offline_store.dart' show Row;
import '../sell/sale_models.dart';

String localNumber(Map row) => 'OFF-${row['id'].toString().padLeft(6, '0')}';
DateTime localDate(Map row) =>
    DateTime.parse(row['payload']['offline_created_at']).toLocal();
String localTime(Map row) => localDate(row).toString().substring(0, 16);

Row offlineReceipt(Row row, Map settings, Map business) {
  final payload = row['payload'],
      currency = (settings['currency'] ?? business['currency'] ?? 'Ks')
          .toString();
  final total = payload['paid_amount'] as int,
      discount = payload['discount'] as int;
  final number = localNumber(row);
  final lines = <String>[];
  String escape(Object? text) => const HtmlEscape().convert(text.toString());
  String money(num n) => saleMoney(n, currency);
  String pair(String label, Object? value, {String style = ''}) {
    lines.add('$label: $value');
    return '<div class="receipt-row$style"><span>${escape(label)}</span><strong>${escape(value)}</strong></div>';
  }

  String line(String style, Object value) {
    lines.add(value.toString());
    return '<div class="$style">${escape(value)}</div>';
  }

  bool show(String key) => ![
    '0',
    'false',
    'off',
    'no',
  ].contains(settings['receipt_show_$key'].toString().toLowerCase());
  const rule = '<div class="receipt-rule"></div>';
  final html = StringBuffer(
    '<div class="receipt-document"><div class="receipt-document-heading"><header class="receipt-shop-header">',
  );
  final logo = settings['receipt_logo_data_url']?.toString();
  if (logo != null &&
      RegExp(r'^data:image/(?:png|jpeg|webp);base64,[A-Za-z0-9+/=]+$')
          .hasMatch(logo)) {
    html.write('<img class="receipt-logo" src="$logo" alt="">');
  }
  html.write(
    line(
      'shop-name',
      settings['shop_name'] ?? business['name'] ?? 'MKPOS Shop',
    ),
  );
  for (final key in ['title', 'address', 'phone']) {
    final text = settings['shop_$key'];
    if (text != null && text.toString().trim().isNotEmpty) {
      html.write(line('shop-$key', text));
    }
  }
  html.write('</header><div class="receipt-meta">');
  html.write(pair('Invoice', number));
  if ((row['receipt_no'] ?? '').toString().isNotEmpty) {
    html.write(pair('Server receipt', row['receipt_no']));
  }
  html.write(pair('Date', localTime(row)));
  html.write(pair('Sale mode', 'Offline'));
  if (show('payment_method')) {
    html.write(pair('Payment', payload['payment_method']));
  }
  html.write('</div></div>$rule<div class="receipt-items">');
  final table = StringBuffer(
    '<table class="receipt-items-table"><thead><tr><th>Product</th><th>Type</th><th>Qty</th><th>FOC</th><th>Price</th><th>Amount</th></tr></thead><tbody>',
  );
  for (final item in payload['items']) {
    final qty = item['quantity'] as num,
        free = item['foc_quantity'] as num,
        unit = item['unit_price'] as num;
    final name = item['product_name'], type = item['price_type'];
    html.write('<div class="receipt-item">');
    html.write(line('receipt-item-name', name));
    if (show('price_type')) html.write(pair('Price type', type));
    html.write(
      pair(
        '${quantityLabel(qty)} × $unit',
        money(qty * unit),
        style: ' receipt-item-amount',
      ),
    );
    if (free > 0) {
      html.write(line('receipt-foc', 'FOC: ${quantityLabel(free)}'));
    }
    html.write('</div>');
    table.write(
      '<tr><td>${escape(name)}</td><td>${show('price_type') ? escape(type) : ''}</td>',
    );
    for (final n in [
      quantityLabel(qty),
      quantityLabel(free),
      money(unit),
      money(qty * unit),
    ]) {
      table.write('<td class="numeric">${escape(n)}</td>');
    }
    table.write('</tr>');
  }
  html.write('</div>$table</tbody></table>$rule<div class="receipt-totals">');
  html.write(pair('Subtotal', money(total + discount)));
  if (discount > 0) html.write(pair('Discount', '-${money(discount)}'));
  html.write(pair('Total', money(total), style: ' receipt-total'));
  html.write(pair('Paid', money(total)));
  html.write('</div>$rule');
  html.write(line('receipt-footer', settings['receipt_footer'] ?? 'Thank you'));
  html.write('</div>');
  return {
    'offline': true,
    'html': html.toString(),
    'text': lines.join('\n'),
    'sale': {
      'receipt_no': number,
      'created_at': payload['offline_created_at'],
      'total': total,
      'subtotal': total + discount,
      'paid_amount': total,
      'credit_amount': 0,
      'change': 0,
      'customer_name': 'Walk-in customer',
      'payment_method': payload['payment_method'],
      'items': payload['items'],
      'discount': discount,
    },
  };
}
