double saleNumber(Object? value) => value is num
    ? value.toDouble()
    : double.tryParse(value?.toString().replaceAll(',', '') ?? '') ?? 0;
String quantityLabel(num value) =>
    value.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');
String saleMoney(num value, String currency) {
  final integer = value.round().toString().replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
    (m) => '${m[1]},',
  );
  return '$integer $currency';
}

double productPrice(Map product, String type) {
  final rows = product['prices'];
  if (rows is List) {
    for (final row in rows.whereType<Map>()) {
      if (row['name'].toString().toLowerCase() == type.toLowerCase()) {
        return saleNumber(row['price']).clamp(0, double.infinity);
      }
    }
  }
  return type.toLowerCase() == 'retail'
      ? saleNumber(product['price']).clamp(0, double.infinity)
      : 0;
}

class SaleLine {
  final Map<String, dynamic> product;
  final String priceType;
  final double unitPrice, quantity, free;
  SaleLine({
    required Map<String, dynamic> product,
    required this.priceType,
    required this.unitPrice,
    this.quantity = 1,
    this.free = 0,
  }) : product = Map.unmodifiable(product);
  Object get id => product['id'];
  String get name => product['name'].toString();
  String get baseUnit => (product['base_unit'] ?? 'Unit').toString();
  double get stock => saleNumber(product['stock']);
  bool get belowCost =>
      unitPrice > 0 && unitPrice < saleNumber(product['cost']);
  bool get overStock => quantity + free > stock;
  double get lineTotal => quantity * unitPrice;
  SaleLine copyWith({
    double? quantity,
    double? free,
    String? type,
    double? price,
    Map<String, dynamic>? product,
  }) => SaleLine(
    product: product ?? this.product,
    priceType: type ?? priceType,
    unitPrice: price ?? unitPrice,
    quantity: quantity ?? this.quantity,
    free: free ?? this.free,
  );
  Map<String, dynamic> toPayload() => {
    'product_id': id,
    'price_type': priceType,
    'quantity': quantity,
    'foc_quantity': free,
    'unit_price': unitPrice.round(),
  };
}

class SaleTotals {
  // Web bit shifts use 32-bit operands, so use the safe integer limit directly.
  static const _maxTender = 9007199254740991;

  final int subtotal, discount, total, paid, unpaid, change;
  SaleTotals._(
    this.subtotal,
    this.discount,
    this.total,
    this.paid,
    this.unpaid,
    this.change,
  );
  factory SaleTotals(List<SaleLine> cart, Object? discount, Object? tendered) {
    final subtotal = cart
        .fold<double>(0, (sum, line) => sum + line.lineTotal)
        .round();
    final reduction = saleNumber(discount).round().clamp(0, subtotal);
    final total = subtotal - reduction;
    final tender = saleNumber(tendered).round().clamp(0, _maxTender);
    final paid = tender.clamp(0, total);
    return SaleTotals._(
      subtotal,
      reduction,
      total,
      paid,
      total - paid,
      tender - paid,
    );
  }
}
