part of '../transactions/transactions.dart';

typedef SaleRow = TransactionRow;
String _receipt(Map r) => r['receipt_no']?.toString() ?? 'Sale #${r['id']}';
String _customer(BuildContext context, Map r) =>
    (r['customer_name'] ?? '').toString().trim().isEmpty
    ? context.tr('Walk-in customer')
    : r['customer_name'].toString();
String _saleDate(Map r) {
  final value = r['created_at']?.toString() ?? '';
  final date = DateTime.tryParse(value);
  if (date == null) return value;
  final d = date.toLocal();
  return "${_displayDate(d)} · ${d.hour % 12 == 0 ? 12 : d.hour % 12}:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'AM' : 'PM'}";
}

class SalesController extends TransactionController {
  final SellServices services;
  late int posted;
  SalesController(InventoryController inventory, this.services)
    : super(inventory, 'sales') {
    posted = inventory.sell.postedSales;
    inventory.sell.addListener(onPosted);
  }
  void onPosted() {
    if (posted == inventory.sell.postedSales) return;
    posted = inventory.sell.postedSales;
    if (enabled && started) unawaited(history.refreshLoaded());
  }

  @override
  void dispose() {
    inventory.sell.removeListener(onPosted);
    super.dispose();
  }

  bool editable(Map r) =>
      can('update') && r['source'] != 'ecommerce' && r['status'] != 'voided';
  List<String> get paymentMethods => SellController.methodsFrom(
    settings.isEmpty ? inventory.sell.settings : settings,
  );
  List<String> get priceTypes => SellController.typesFrom(
    settings.isEmpty ? inventory.sell.settings : settings,
  );
  List<String> get methods => [...paymentMethods, 'Credit', 'FOC'];
  Future<void> loadSettings() async {
    try {
      await configure();
    } on ApiException {
      /* History remains readable with the session currency. */
    }
  }

  @override
  Future<void> refresh() async {
    await super.refresh();
    if (enabled) {
      await loadSettings();
    }
  }

  Future<void> printSale(BuildContext context, int id) async {
    final ticket = epoch;
    while (context.mounted &&
        ticket == epoch &&
        can('receipt') &&
        !services.printing) {
      try {
        final ok = await services.printReceipt(
          inventory.sell,
          historyReceipt: () async =>
              await read('/sales/$id/receipt') as SaleRow,
        );
        if (context.mounted && ok && services.lastPrintStatus == 'sent') {
          showMkSnackBar(
            context,
            'Receipt sent. Check the printer before printing again.',
            tone: MkTone.success,
          );
        }
        return;
      } catch (e) {
        if (!context.mounted || ticket != epoch || !enabled) return;
        final row =
            records[id] ??
            history.items.where((r) => r['id'] == id).firstOrNull;
        final retry = await showMkSheet<bool>(
          context,
          title: 'Print receipt',
          child: Builder(
            builder: (sheet) => MkStack(
              children: [
                if (row != null)
                  MkPanel(
                    title: workspace.auth.session?.businessName,
                    subtitle: _receipt(row),
                    child: MkStack(
                      gap: MkSpace.sm,
                      children: [
                        for (final item
                            in (row['items'] as List? ?? [])
                                .whereType<Map>()
                                .take(4))
                          _total(
                            sheet,
                            item['product_name'] ?? 'Product',
                            quantityLabel(saleNumber(item['quantity'])),
                          ),
                        const Divider(),
                        _total(sheet, 'Total', money(row['total'])),
                      ],
                    ),
                  ),
                MkNotice(
                  message: e is ApiException ? e.message : 'Could not print the receipt. Check your printer and try again.',
                  tone: MkTone.danger,
                ),
                MkFormActions(
                  secondary: MkButton(
                    label: 'Close',
                    variant: MkButtonVariant.cancel,
                    onPressed: () => Navigator.pop(sheet, false),
                  ),
                  primary: MkButton(
                    label: 'Retry print',
                    icon: MkIcons.printer,
                    onPressed: () => Navigator.pop(sheet, true),
                  ),
                ),
              ],
            ),
          ),
        );
        if (retry != true) return;
      }
    }
  }
}

class SalesHistory extends StatefulWidget {
  final SalesController controller;
  const SalesHistory({super.key, required this.controller});
  @override
  State<SalesHistory> createState() => _SalesHistoryState();
}

class _SalesHistoryState extends State<SalesHistory> {
  SalesController get c => widget.controller;
  final scroll = ScrollController(), search = TextEditingController();
  Timer? timer;
  @override
  void initState() {
    super.initState();
    search.text = c.search;
    scroll.addListener(() {
      if (scroll.position.extentAfter < 300 && c.history.error == null) {
        c.history.loadMore();
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || c.started) return;
      c.started = true;
      if (!c.inventory.sell.enabled || c.inventory.sell.settings.isEmpty) {
        unawaited(c.loadSettings());
      }
      c.reload();
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    scroll.dispose();
    search.dispose();
    super.dispose();
  }

  void apply() {
    timer?.cancel();
    c.search = search.text;
    if (scroll.hasClients) scroll.jumpTo(0);
    c.reload();
  }

  Future<void> filters() async {
    final result = await _showFilters(
      context,
      c.filters,
      saleMethods: c.methods,
    );
    if (!mounted || result == null) return;
    c.filters = result;
    apply();
  }

  Future<void> actions(SaleRow row) async {
    final id = row['id'] as int;
    final action = await showMkSheet<String>(
      context,
      title: _receipt(row),
      layout: MkSheetLayout.menu,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const MkSheetAction(
            value: 'view',
            label: 'View details',
            icon: MkIcons.eye,
          ),
          if (c.can('receipt'))
            const MkSheetAction(
              value: 'print',
              label: 'Print receipt',
              icon: MkIcons.printer,
            ),
          if (c.editable(row))
            const MkSheetAction(
              value: 'edit',
              label: 'Edit sale',
              icon: MkIcons.edit,
            ),
          if (c.can('delete')) ...[
            const Divider(height: 1),
            const MkSheetAction(
              value: 'delete',
              label: 'Delete sale',
              icon: MkIcons.delete,
              destructive: true,
            ),
          ],
        ],
      ),
    );
    if (!mounted || action == null) return;
    if (action == 'print') return c.printSale(context, id);
    if (action != 'delete') {
      context.push('/sales/$id${action == 'edit' ? '/edit' : ''}');
      return;
    }
    final ok = await showMkConfirmation(
      context,
      title: 'Delete ${_receipt(row)}?',
      message:
          'This removes the sale and restores the issued stock.${row['source'] == 'ecommerce' ? ' The online order will be marked refund pending.' : ''}',
      confirmLabel: 'Delete sale',
      danger: true,
    );
    if (!mounted || !ok) return;
    try {
      final result = await c.submit(context, 'DELETE', id, {});
      if (mounted && result != null) {
        showMkSnackBar(context, 'Sale deleted.', tone: MkTone.success);
      }
    } catch (e) {
      if (mounted) showMkSnackBar(context, e.toString(), tone: MkTone.danger);
    }
  }

  Widget summary() {
    final l = c.history;
    final count = l.total ?? l.items.length;
    final period =
        c.filters.containsKey('start') || c.filters.containsKey('end')
        ? "${c.filters['start'] ?? 'Beginning'} – ${c.filters['end'] ?? 'Today'}"
        : 'All dates';
    final theme = Theme.of(context);
    final metrics = <Widget>[];
    for (final (label, key) in [
      ('Sales', 'total'),
      ('Paid', 'paid_amount'),
      ('Credit', 'credit_amount'),
    ]) {
      final values = l.items.map((r) => saleNumber(r[key]));
      final n = key == 'total'
          ? l.items.length
          : values.where((v) => v > 0).length;
      metrics.add(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            MkLabel(
              l.hasMore && l.items.isNotEmpty
                  ? 'Loaded ${label.toLowerCase()}'
                  : label,
              style: MkSellStyle.small.copyWith(color: MkSurfaceStyle.onHero),
            ),
            const SizedBox(height: MkSpace.xs),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: MkAmount(
                c.money(values.fold<double>(0, (a, b) => a + b)),
                style: theme.textTheme.titleSmall?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            const SizedBox(height: MkSpace.xs),
            MkLabel(
              '$n ${n == 1 ? 'transaction' : 'transactions'}',
              style: MkSellStyle.small.copyWith(color: MkSurfaceStyle.onHero),
            ),
          ],
        ),
      );
    }
    return MkStack(
      gap: MkSpace.sm,
      children: [
        _caption(context, '$period / $count ${count == 1 ? 'sale' : 'sales'}'),
        MkHighlightPanel(
          child: Padding(
            padding: MkSpace.cardPadding,
            child: LayoutBuilder(
              builder: (ctx, box) {
                if (box.maxWidth < 275 ||
                    MediaQuery.textScalerOf(ctx).scale(14) > 19) {
                  return MkStack(children: metrics);
                }
                return IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final m in metrics) ...[
                        if (m != metrics.first)
                          const VerticalDivider(
                            width: MkSpace.lg,
                            color: Colors.white24,
                          ),
                        Expanded(child: m),
                      ],
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget record(SaleRow r, bool table) {
    final id = r['id'], theme = Theme.of(context);
    final paid = saleNumber(r['paid_amount']),
        due = saleNumber(r['credit_amount']);
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(_receipt(r), style: theme.textTheme.titleSmall),
        if (!table) Text(_customer(context, r), style: MkSellStyle.label),
        if (!table)
          MkLabel(
            _saleDate(r),
            style: MkSellStyle.small.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        if (r['item_count'] != null || r['reference_no'] != null)
          _caption(
            context,
            [
              if (r['item_count'] != null)
                "${r['item_count']} ${r['item_count'] == 1 ? 'item' : 'items'}",
              if (r['reference_no'] != null) r['reference_no'],
            ].join(' · '),
          ),
        if (r['source'] == 'ecommerce')
          const MkBadge('Online', tone: MkTone.info),
      ],
    );
    final method = [
      context.paymentLabel(r['payment_method'] ?? 'Cash'),
      if (paid > 0 && due > 0) context.tr('Credit'),
    ].join(' + ');
    if (table) {
      return _table.row(
        context,
        onTap: () => context.push('/sales/$id'),
        onActions: c.busy ? null : () => actions(r),
        action: IconButton(
          tooltip: context.tr('Actions for sale ${_receipt(r)}'),
          icon: const MkIcon(MkIcons.chevronRight),
          onPressed: c.busy ? null : () => actions(r),
        ),
        cells: [
          details,
          Text(_customer(context, r)),
          MkLabel(_saleDate(r)),
          Text(method),
          _badge(r),
          Text(
            c.money(r['total']),
            style: theme.textTheme.titleSmall,
            textAlign: TextAlign.end,
          ),
        ],
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: MkSpace.sm),
      child: Card(
        child: RecordActions(
          open: c.busy ? null : () => actions(r),
          child: InkWell(
            onTap: () => context.push('/sales/$id'),
            borderRadius: BorderRadius.circular(MkRadius.card),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                MkSpace.md,
                MkSpace.md,
                0,
                MkSpace.md,
              ),
              child: LayoutBuilder(
                builder: (ctx, box) {
                  final narrow =
                      box.maxWidth < 300 ||
                      MediaQuery.textScalerOf(ctx).scale(14) > 18;
                  final payment = Column(
                    crossAxisAlignment: narrow
                        ? CrossAxisAlignment.start
                        : CrossAxisAlignment.end,
                    children: [
                      _badge(r),
                      const SizedBox(height: MkSpace.xs),
                      Text(
                        c.money(r['total']),
                        style: theme.textTheme.titleSmall,
                        textAlign: TextAlign.end,
                      ),
                      _caption(ctx, method, end: !narrow),
                    ],
                  );
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _mark(ctx, MkIcons.sales, size: 35),
                      const SizedBox(width: MkSpace.sm),
                      Expanded(
                        flex: 7,
                        child: narrow
                            ? MkStack(
                                gap: MkSpace.sm,
                                children: [details, payment],
                              )
                            : details,
                      ),
                      if (!narrow) ...[
                        const SizedBox(width: MkSpace.xs),
                        Expanded(flex: 5, child: payment),
                      ],
                      IconButton(
                        tooltip: context.tr('Actions for sale ${_receipt(r)}'),
                        icon: const MkIcon(MkIcons.chevronRight),
                        onPressed: c.busy ? null : () => actions(r),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  static const _table = MkRecordTable(
    [
      ('Receipt', 21),
      ('Customer', 19),
      ('Date', 16),
      ('Payment method', 15),
      ('Status', 13),
      ('Total', 16),
    ],
    numeric: {5},
  );

  @override
  Widget build(BuildContext context) => _table.layout(_list);

  Widget _list(bool table) => ListenableBuilder(
    listenable: Listenable.merge([c, c.history, c.workspace]),
    builder: (context, _) {
      final list = c.history;
      return MkRefreshIndicator(
        onRefresh: c.refresh,
        child: MkResults(
          filters: c.filters.toString(),
          count: list.items.length,
          child: MkSearchList.builder(
            afterSearch: c.filters.isEmpty
                ? null
                : MkActiveFilters(c.filters, (next) {
                    c.filters = next;
                    apply();
                  }),
            search: Row(
              children: [
                Expanded(
                  child: MkSearchField(
                    label: 'Search sales',
                    controller: search,
                    onChanged: (_) {
                      timer?.cancel();
                      timer = Timer(const Duration(milliseconds: 300), apply);
                    },
                    onClear: apply,
                    onSubmitted: (_) => apply(),
                  ),
                ),
                const SizedBox(width: MkSpace.sm),
                MkFilterButton(
                  label: 'Filter sales',
                  count: c.filters.length,
                  onPressed: filters,
                ),
              ],
            ),
            key: const PageStorageKey('sales-history'),
            physics: const AlwaysScrollableScrollPhysics(),
            controller: scroll,
            padding: const EdgeInsets.fromLTRB(
              MkSpace.pageEdge,
              4,
              MkSpace.pageEdge,
              12,
            ),
            itemCount: list.items.length + 2,
            itemBuilder: (context, i) {
              if (i == 0) {
                return Padding(
                  padding: EdgeInsets.only(bottom: table ? 0 : MkSpace.md),
                  child: MkStack(
                    gap: MkSpace.md,
                    children: [
                      if (list.items.isNotEmpty) summary(),
                      if (list.refreshing) const MkLoadingState(),
                      if (table && list.items.isNotEmpty) _table.header(),
                    ],
                  ),
                );
              }
              if (i <= list.items.length) {
                return MkMotion(
                  effect: MkEffect.row,
                  value: list.items[i - 1]['id'],
                  child: record(list.items[i - 1], table),
                );
              }
              if (list.items.isEmpty) {
                if (list.refreshing) return const SizedBox.shrink();
                if (list.loading || !c.started) {
                  return const MkLoadingState();
                }
                if (list.error == null) {
                  return c.search.trim().isNotEmpty || c.filters.isNotEmpty
                      ? MkEmptyState.filtered(
                          title: 'No sales found',
                          icon: MkIcons.sales,
                          onClear: () {
                            search.clear();
                            c.filters = {};
                            apply();
                          },
                        )
                      : const MkEmptyState(
                          title: 'No sales yet',
                          message: 'Completed sales will appear here.',
                          icon: MkIcons.sales,
                        );
                }
              }
              return _footer(list);
            },
          ),
        ),
      );
    },
  );
}
