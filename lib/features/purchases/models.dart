part of '../transactions/transactions.dart';

class PurchaseController extends TransactionController {
  PurchaseController(InventoryController inventory)
    : super(inventory, 'purchases');
}

Future<bool> _delete(BuildContext context, PurchaseController c, int id) async {
  if (c.busy || !c.can('delete')) return false;
  final confirmed = await showMkConfirmation(
    context,
    title: 'Delete purchase #$id?',
    message: 'This will reverse the received stock and remove the purchase.',
    confirmLabel: 'Delete purchase',
    danger: true,
  );
  if (!confirmed || !context.mounted) return false;
  try {
    final result = await c.submit(context, 'DELETE', id, {});
    return result != null;
  } catch (e) {
    if (context.mounted) {
      showMkSnackBar(context, e.toString(), tone: MkTone.danger);
    }
    return false;
  }
}

class PurchaseLine {
  final PurchaseRow product;
  final int? id;
  late String unit;
  final units = <String, double>{};
  final qty = TextEditingController(),
      free = TextEditingController(),
      cost = TextEditingController();
  PurchaseLine(this.product, [PurchaseRow? saved]) : id = saved?['id'] as int? {
    units[base] = 1;
    final pack = (product['purchase_unit'] ?? '').toString().trim();
    if (pack.isNotEmpty &&
        saleNumber(product['purchase_conversion_factor']) > 1) {
      units[pack] = saleNumber(product['purchase_conversion_factor']);
    }
    unit = (saved?['unit_name'] ?? units.keys.last).toString();
    if (saved != null) units[unit] = saleNumber(saved['conversion_factor']);
    qty.text = quantityLabel(saleNumber(saved?['quantity'] ?? 1));
    // The web form displays FOC in base units. Laravel accepts buying units.
    free.text = quantityLabel(
      saleNumber(
        saved?['base_foc_quantity'] ??
            (saleNumber(saved?['foc_quantity']) * factor),
      ),
    );
    cost.text =
        (saved?['unit_cost'] ?? (saleNumber(product['cost']) * factor).round())
            .toString();
  }
  String get base => (product['base_unit'] ?? 'Unit').toString();
  double get factor => units[unit]!;
  double get amount => saleNumber(qty.text) * saleNumber(cost.text);
  double get received =>
      ((saleNumber(qty.text) * factor * 1000).round() +
          (saleNumber(free.text) * 1000).round()) /
      1000;
  double get effective => received > 0 ? amount.round() / received : 0;
  bool get valid =>
      saleNumber(qty.text) > 0 &&
      received > 0 &&
      saleNumber(free.text) >= 0 &&
      (int.tryParse(cost.text) ?? -1) >= 0;
  bool get warning {
    final prices = product['prices'];
    final rows = prices is List && prices.isNotEmpty
        ? prices.whereType<Map>()
        : [product];
    return rows.any(
      (p) =>
          p['is_manual'] != false &&
          p['is_manual'] != 0 &&
          saleNumber(p['price']) > 0 &&
          saleNumber(p['price']) < effective,
    );
  }

  void changeUnit(String next) {
    unit = next;
    cost.text = (saleNumber(product['cost']) * factor).round().toString();
  }

  PurchaseRow get payload => {
    'id': ?id,
    'product_id': product['id'],
    'unit_name': unit,
    'quantity': saleNumber(qty.text),
    'foc_quantity': saleNumber(free.text) / factor,
    'unit_cost': int.parse(cost.text),
  };
  void dispose() {
    qty.dispose();
    free.dispose();
    cost.dispose();
  }
}
