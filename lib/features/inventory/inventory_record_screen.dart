import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../core/ui/mk_ui.dart';
import '../../core/theme/sell_theme.dart';
import '../../core/network/paged_controller.dart';
import '../sell/sale_models.dart';
import 'inventory_controller.dart';
import 'inventory_widgets.dart';

class InventoryRecordScreen extends StatefulWidget {
  final InventoryController controller;
  final int productId;
  final bool stockMode;
  const InventoryRecordScreen({
    super.key,
    required this.controller,
    required this.productId,
    this.stockMode = false,
  });
  @override
  State<InventoryRecordScreen> createState() => _InventoryRecordScreenState();
}

class _InventoryRecordScreenState extends State<InventoryRecordScreen> {
  InventoryController get c => widget.controller;
  Map<String, dynamic>? row;
  String? error;
  bool loading = true, busy = false, remove = false;
  final quantity = TextEditingController(),
      reason = TextEditingController(),
      scroll = ScrollController();
  late final PagedController movements;
  @override
  void initState() {
    super.initState();
    movements = PagedController(
      fetch: (q) => c.api.request(
        '/products/${widget.productId}/stock-movements?${Uri(queryParameters: q).query}',
      ),
    );
    scroll.addListener(() {
      if (widget.stockMode && scroll.position.extentAfter < 200) {
        unawaited(movements.loadMore());
      }
    });
    unawaited(load());
  }

  Future<void> load() async {
    setState(() => loading = true);
    try {
      await c.ensureLoaded();
      final product = await c.product(widget.productId, reload: true);
      if (mounted) {
        setState(() {
          row = product;
          error = null;
        });
      }
      if (widget.stockMode) unawaited(movements.reload());
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  double get signed => (remove ? -1 : 1) * saleNumber(quantity.text);
  bool get valid =>
      double.tryParse(quantity.text)?.isFinite == true &&
      saleNumber(quantity.text) > 0 &&
      (saleNumber(row?['stock']) + signed) >= 0;
  void back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/products');
    }
  }

  Future<void> adjust() async {
    if (busy || !valid || !c.can('products.adjust_stock')) return;
    FocusScope.of(context).unfocus();
    setState(() => busy = true);
    try {
      final result = await inventoryAction(
        context,
        (pin) =>
            c.mutation('/products/${widget.productId}/adjust-stock', 'POST', {
              'quantity': (signed * 1000).round() / 1000,
              'reason': reason.text.trim(),
            }, pin: pin),
      );
      if (result == null || !mounted) return;
      if (result is Map) {
        setState(() {
          row = Map<String, dynamic>.from(result);
          quantity.clear();
          error = null;
        });
      }
      await c.reconcile();
      await movements.refreshLoaded();
      if (mounted) {
        showMkSnackBar(context, 'Stock adjustment saved', tone: MkTone.success);
      }
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    quantity.dispose();
    reason.dispose();
    scroll.dispose();
    movements.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: c,
    builder: (context, _) {
      row = c.records[widget.productId] ?? row;
      return Theme(
        data: MkSellStyle.theme(Theme.of(context)),
        child: PopScope(
          canPop: !busy,
          child: Column(
            children: [
              Expanded(
                child: MkRefreshIndicator(
                  onRefresh: () async {
                    await c.workspace.refresh();
                    await load();
                  },
                  child: SingleChildScrollView(
                    controller: scroll,
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: MkSpace.pagePadding,
                    child: MkStack(
                      gap: MkSpace.sectionGap,
                      children: [
                        if (loading) const MkLoadingState(),
                        if (error != null)
                          MkNotice(message: error!, tone: MkTone.danger),
                        if (row == null && !loading)
                          MkButton(label: 'Retry', onPressed: load),
                        if (row != null) ...[
                          InventoryProfile(
                            controller: c,
                            product: row!,
                            detail: true,
                          ),
                          if (widget.stockMode) ...[
                            MkPanel(
                              child: MkStack(
                                children: [
                                  MkLabel(
                                    'Adjustment',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium,
                                  ),
                                  Wrap(
                                    spacing: 8,
                                    children: [
                                      MkChoiceButton(
                                        label: 'Add stock',
                                        selected: !remove,
                                        onPressed: busy
                                            ? null
                                            : () => setState(
                                                () => remove = false,
                                              ),
                                      ),
                                      MkChoiceButton(
                                        label: 'Remove stock',
                                        selected: remove,
                                        onPressed: busy
                                            ? null
                                            : () =>
                                                  setState(() => remove = true),
                                      ),
                                    ],
                                  ),
                                  MkTextField(
                                    key: const ValueKey(
                                      'stock-adjustment-quantity',
                                    ),
                                    label:
                                        'Quantity (${row!['base_unit'] ?? 'Unit'})',
                                    controller: quantity,
                                    stackedLabel: true,
                                    enabled: !busy,
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                          decimal: true,
                                        ),
                                    onChanged: (_) => setState(() {}),
                                  ),
                                  if (quantity.text.isNotEmpty)
                                    MkLabel(
                                      'Final quantity: ${quantityLabel(saleNumber(row!['stock']) + signed)} ${row!['base_unit'] ?? 'Unit'}${!valid ? ' - Final quantity cannot be below zero.' : ''}',
                                    ),
                                  MkTextField(
                                    label: 'Reason (optional)',
                                    hint: 'Optional',
                                    controller: reason,
                                    enabled: !busy,
                                    stackedLabel: true,
                                  ),
                                ],
                              ),
                            ),
                            MkLabel(
                              'Movement history',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            ListenableBuilder(
                              listenable: movements,
                              builder: (context, _) => MkStack(
                                gap: MkSpace.sm,
                                children: [
                                  for (final move in movements.items)
                                    MkPanel(
                                      padding: const EdgeInsets.all(MkSpace.md),
                                      child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          MkIcon(
                                            saleNumber(
                                                      move['quantity_change'],
                                                    ) >=
                                                    0
                                                ? MkIcons.arrowUp
                                                : MkIcons.arrowDown,
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  '${saleNumber(move['quantity_change']) > 0 ? '+' : ''}${quantityLabel(saleNumber(move['quantity_change']))} ${row!['base_unit'] ?? 'Unit'}',
                                                  style: MkSellStyle.heading,
                                                ),
                                                Text(
                                                  (move['note'] ??
                                                          move['movement_type'] ??
                                                          'Stock movement')
                                                      .toString(),
                                                ),
                                                if (move['reference_type'] !=
                                                    null)
                                                  Text(
                                                    '${move['reference_type']} ${move['reference_id'] ?? ''}',
                                                    style: MkSellStyle.small,
                                                  ),
                                                Text(
                                                  (move['created_at'] ?? '')
                                                      .toString(),
                                                  style: MkSellStyle.small,
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  InventoryListFooter(
                                    list: movements,
                                    empty: const MkEmptyState(
                                      title: 'No stock movements yet',
                                      message: 'Stock changes for this product will appear here.',
                                      icon: MkIcons.arrowsDownUp,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ] else
                            MkResponsiveColumns.form(
                              primary: MkPanel(
                                child: MkStack(
                                  children: [
                                    for (final key in [
                                      'sku',
                                      'barcode',
                                      'category',
                                      'base_unit',
                                      'purchase_unit',
                                      'purchase_conversion_factor',
                                      'stock',
                                      'cost',
                                      'low_stock_threshold',
                                    ])
                                      MkKeyValue(
                                        key.replaceAll('_', ' '),
                                        (row![key] ?? 'Not set').toString(),
                                      ),
                                    if ((row!['online_description'] ?? '')
                                        .toString()
                                        .isNotEmpty)
                                      MkKeyValue(
                                        'Description',
                                        row!['online_description'].toString(),
                                      ),
                                  ],
                                ),
                              ),
                              secondary: MkPanel(
                                title: 'Selling prices',
                                child: MkStack(
                                  children: [
                                    for (final price
                                        in row!['prices'] is List
                                            ? row!['prices']
                                            : [])
                                      MkKeyValue(
                                        price['name'].toString(),
                                        saleMoney(
                                          saleNumber(price['price']),
                                          c.currency,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              if (widget.stockMode)
                MkFormActions(
                  secondary: MkButton(
                    label: 'Cancel',
                    variant: MkButtonVariant.cancel,
                    onPressed: busy ? null : back,
                  ),
                  primary: MkButton(
                    label: 'Save adjustment',
                    busy: busy,
                    onPressed: valid && !busy && c.can('products.adjust_stock')
                        ? adjust
                        : null,
                  ),
                )
              else
                MkFormActions(
                  secondary: MkButton(
                    label: 'Stock',
                    variant: MkButtonVariant.cancel,
                    onPressed: c.can('products.adjust_stock')
                        ? () => context.push(
                            '/products/${widget.productId}/stock',
                          )
                        : null,
                  ),
                  primary: MkButton(
                    label: 'Edit product',
                    onPressed: c.can('products.update')
                        ? () =>
                              context.push('/products/${widget.productId}/edit')
                        : null,
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}
