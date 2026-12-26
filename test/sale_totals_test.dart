import 'package:flutter_test/flutter_test.dart';
import 'package:mkpos_mobile/features/sell/sale_models.dart';

void main() {
  // Run on Chrome too. Dart VM and JavaScript differ on large bit shifts.
  test('Checkout applies exact, partial and excess cash to the same order', () {
    final cart = [
      for (final price in [164000, 180000, 3000, 75000])
        SaleLine(product: {}, priceType: 'Retail', unitPrice: price.toDouble()),
    ];
    for (final (input, paid, due, change) in [
      ('422000', 422000, 0, 0),
      ('422,000', 422000, 0, 0),
      ('400000', 400000, 22000, 0),
      ('500000', 422000, 0, 78000),
    ]) {
      final totals = SaleTotals(cart, 0, input);
      expect(totals.total, 422000);
      expect(
        (totals.paid, totals.unpaid, totals.change),
        (paid, due, change),
        reason: input,
      );
    }
  });
}
