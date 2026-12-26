import 'dart:math' as math;

int automaticInventoryPrice(num cost, Map rule) {
  if (cost <= 0 || rule['pricing_mode'] != 'automatic') return 0;
  final markup = num.tryParse('${rule['markup_percent']}') ?? 0;
  final minimum = num.tryParse('${rule['minimum_profit']}') ?? 0;
  final rounding = math.max(1, num.tryParse('${rule['rounding']}') ?? 1);
  return (math.max(cost * (1 + markup / 100), cost + minimum) / rounding)
          .ceil() *
      rounding.toInt();
}

String inventoryStockStatus(Map product) {
  final stock = num.tryParse('${product['stock']}') ?? 0;
  final threshold = num.tryParse('${product['low_stock_threshold']}') ?? 0;
  return stock <= 0
      ? 'Out of stock'
      : threshold > 0 && stock <= threshold
      ? 'Low stock'
      : 'In stock';
}

List<Map<String, dynamic>> inventoryPrices(Map product) {
  final source = product['prices'];
  final rows =
      (source is List && source.isNotEmpty
              ? source.whereType<Map>().map((p) => Map<String, dynamic>.from(p))
              : [
                  <String, dynamic>{
                    'name': 'Retail',
                    'price': product['price'],
                  },
                ])
          .where(
            (p) =>
                (p['name'] ?? '').toString().trim().isNotEmpty &&
                (num.tryParse('${p['price']}') ?? 0) > 0,
          )
          .toList();
  const order = {'retail': 0, 'wholesale': 1, 'credit': 2};
  rows.sort((a, b) {
    final an = a['name'].toString().trim().toLowerCase(),
        bn = b['name'].toString().trim().toLowerCase();
    final priority = (order[an] ?? 99).compareTo(order[bn] ?? 99);
    return priority == 0 ? an.compareTo(bn) : priority;
  });
  return rows;
}
