import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../core/ui/mk_ui.dart';
import '../../core/ui/reference_icon.dart';
import '../../core/theme/sell_theme.dart';
import 'sell_controller.dart';
import 'sell_copy.dart';
import 'sell_widgets.dart';
import 'sale_models.dart';

class SellCartScreen extends StatefulWidget {
  final SellController controller;
  final bool embedded;
  const SellCartScreen({
    super.key,
    required this.controller,
    this.embedded = false,
  });
  @override
  State<SellCartScreen> createState() => _SellCartScreenState();
}

class _SellCartScreenState extends State<SellCartScreen> {
  SellController get c => widget.controller;
  @override
  void initState() {
    super.initState();
    if (widget.embedded) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(c.ensureLoaded());
    });
  }

  void _products() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/sell');
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([c, c.workspace.auth]),
    builder: (context, _) => Theme(
      data: MkSellStyle.theme(Theme.of(context)),
      child: Builder(
        builder: (context) {
          final t = SellCopy(c.workspace.auth.myanmar),
              colors = Theme.of(context).colorScheme;
          return Column(
            children: [
              Expanded(
                child: MkPageBody(
                  scrollKey: const PageStorageKey('sell-cart-scroll'),
                  refreshApp: () => c.refresh(catalog: false),
                  child: MkStack(
                    gap: MkSpace.sm,
                    children: [
                      if (widget.embedded)
                        Text(
                          t('cartTitle', 'Cart'),
                          style: MkTypography.listItemTitle,
                        )
                      else
                        SellNotices(controller: c),
                      Text(
                        t(
                          'retailCartSummary',
                          '{lines} product lines · {units} sold units',
                          {
                            'lines': c.cart.length,
                            'units': quantityLabel(c.soldUnits),
                          },
                        ),
                        style: MkSellStyle.label.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      _CartRows(
                        rows: [
                          for (var index = 0; index < c.cart.length; index++)
                            KeyedSubtree(
                              key: ValueKey((
                                c.cart[index].id,
                                c.cart[index].priceType,
                              )),
                              child: _line(index, t),
                            ),
                        ],
                      ),
                      if (c.cart.isEmpty)
                        MkEmptyState(
                          title: t('cartEmpty', 'Cart is empty'),
                          message: t(
                            'chooseBeforeQuantity',
                            'Choose at least one product before setting quantities.',
                          ),
                          icon: MkIcons.sell,
                          action: widget.embedded
                              ? null
                              : MkButton(
                                  label: t('chooseProducts', 'Choose products'),
                                  onPressed: _products,
                                ),
                        ),
                      if (!widget.embedded &&
                          (c.cart.isNotEmpty || c.held.isNotEmpty))
                        Row(
                          children: [
                            if (c.cart.isNotEmpty)
                              Expanded(
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: TextButton(
                                    onPressed: _products,
                                    child: Text(
                                      t('addMoreProducts', 'Add more products'),
                                      style: const TextStyle(
                                        fontSize: 12,
                                        decoration: TextDecoration.underline,
                                      ),
                                    ),
                                  ),
                                ),
                              )
                            else
                              const Spacer(),
                            HeldSaleButton(c),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
              if (c.cart.isNotEmpty)
                SellSummaryBar(
                  label: t('subtotal', 'Subtotal'),
                  amount: saleMoney(c.totals.subtotal, c.currency),
                  action: t('continueCheckout', 'Continue to checkout'),
                  singleLineAction: true,
                  onPressed: c.saving
                      ? null
                      : () => context.push('/sell/checkout'),
                ),
            ],
          );
        },
      ),
    ),
  );
  Widget _line(int index, SellCopy t) {
    final line = c.cart[index], colors = Theme.of(context).colorScheme;
    final identity = <Widget>[
      LayoutBuilder(
        builder: (context, box) => Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                line.name,
                key: ValueKey('cart-product-name-${line.id}'),
                style: MkSellStyle.productTitle,
              ),
            ),
            const SizedBox(width: 7),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: box.maxWidth * .45),
              child: SellStockBadge(
                key: ValueKey('cart-stock-${line.id}'),
                stock: line.stock,
                t: t,
                showLabel: false,
              ),
            ),
          ],
        ),
      ),
      Text(saleMoney(line.unitPrice, c.currency), style: MkSellStyle.price),
      Text(
        '${t.option(line.priceType)} \u00b7 ${line.baseUnit}',
        style: MkSellStyle.label.copyWith(color: colors.onSurfaceVariant),
      ),
    ];
    final controls = <Widget>[
      LayoutBuilder(
        builder: (context, box) => Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            for (final free in [false, true]) ...[
              SizedBox(
                width: box.maxWidth < 306
                    ? box.maxWidth
                    : (box.maxWidth - 10) / 2,
                child: MkStack(
                  gap: MkSpace.xs,
                  children: [
                    Text(
                      t(
                        free ? 'freeLabel' : 'soldLabel',
                        free ? 'Free (FOC)' : 'Sold quantity',
                      ),
                      style: MkTypography.caption,
                    ),
                    SellQuantityControl(
                      key: ValueKey('${free ? 'free' : 'quantity'}-${line.id}'),
                      value: free ? line.free : line.quantity,
                      label:
                          '${line.name} ${free ? 'free quantity' : 'quantity'}',
                      enabled: !c.saving && !c.uncertain,
                      onChanged: (value) =>
                          c.quantity(index, value, free: free),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.end,
        spacing: 8,
        runSpacing: 4,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t('lineTotalLabel', 'Line total'), style: MkSellStyle.small),
              Text(
                saleMoney(line.lineTotal, c.currency),
                style: MkSellStyle.price,
              ),
            ],
          ),
          TextButton(
            onPressed: c.saving || c.uncertain ? null : () => c.remove(index),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                MkReferenceIcon('trash-2', size: 18, color: colors.error),
                const SizedBox(width: 4),
                Text(
                  t('removeLabel', 'Remove'),
                  style: TextStyle(fontSize: 12, color: colors.error),
                ),
              ],
            ),
          ),
        ],
      ),
      if ((line.product['purchase_unit'] ?? '').toString().trim().isNotEmpty &&
          saleNumber(line.product['purchase_conversion_factor']) > 1)
        TextButton(
          onPressed: c.saving || c.uncertain
              ? null
              : () => c.quantity(
                  index,
                  line.quantity +
                      saleNumber(line.product['purchase_conversion_factor']),
                ),
          child: Text(
            '+1 ${line.product['purchase_unit']} (×${quantityLabel(saleNumber(line.product['purchase_conversion_factor']))})',
            style: MkSellStyle.small,
          ),
        ),
      if (line.overStock)
        Text(
          t('quantityExceedsStock', 'Quantity exceeds stock ({stock})', {
            'stock': quantityLabel(line.stock),
          }),
          style: MkSellStyle.small.copyWith(color: colors.error),
        ),
      if (line.belowCost)
        Text(
          t('sellingBelowCost', 'Selling below cost'),
          style: MkSellStyle.small.copyWith(color: colors.error),
        ),
    ];
    final narrow = widget.embedded || MediaQuery.sizeOf(context).width <= 450;
    final photo = SellPhoto(
      controller: c,
      product: line.product,
      width: widget.embedded || MediaQuery.sizeOf(context).width <= 370
          ? 64
          : MkSellStyle.cartImage.width,
      height: MkSellStyle.cartImage.height,
    );
    return SellPanel(
      key: ValueKey('cart-line-${line.id}-${line.priceType}'),
      child: MkStack(
        gap: MkSpace.sm,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              photo,
              const SizedBox(width: 12),
              Expanded(
                child: MkStack(
                  gap: MkSpace.sm,
                  children: [...identity, if (!narrow) ...controls],
                ),
              ),
            ],
          ),
          if (narrow) ...controls,
        ],
      ),
    );
  }
}

/// Keep the deleted line's last visual while the model and totals update
/// immediately. Never read a removed cart index from an exit animation.
class _CartRows extends StatefulWidget {
  const _CartRows({required this.rows});
  final List<KeyedSubtree> rows;
  @override
  State<_CartRows> createState() => _CartRowsState();
}

class _CartRowsState extends State<_CartRows> {
  final _departing = <Key, (int, Widget)>{};
  @override
  void didUpdateWidget(_CartRows oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (MediaQuery.disableAnimationsOf(context)) {
      _departing.clear();
      return;
    }
    final keys = widget.rows.map((e) => e.key).toSet();
    _departing.removeWhere((key, _) => keys.contains(key));
    for (final (index, row) in oldWidget.rows.indexed) {
      if (!keys.contains(row.key)) _departing[row.key!] = (index, row);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[...widget.rows];
    for (final entry in _departing.entries) {
      final (index, row) = entry.value;
      rows.insert(
        index.clamp(0, rows.length),
        TweenAnimationBuilder<double>(
          key: ValueKey(entry.key),
          duration: mkDuration(context, 180),
          curve: Curves.easeOutCubic,
          tween: Tween(begin: 1, end: 0),
          onEnd: () {
            if (mounted) setState(() => _departing.remove(entry.key));
          },
          child: ExcludeFocus(
            child: ExcludeSemantics(child: IgnorePointer(child: row)),
          ),
          builder: (_, v, child) => ClipRect(
            child: Align(
              alignment: Alignment.topCenter,
              heightFactor: v,
              child: Opacity(opacity: v, child: child),
            ),
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, row) in rows.indexed)
          Padding(
            key: row.key,
            padding: EdgeInsets.only(top: i == 0 ? 0 : MkSpace.sm),
            child: row,
          ),
      ],
    );
  }
}
