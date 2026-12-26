part of '../transactions/transactions.dart';

class PurchaseHistory extends StatefulWidget {
  final PurchaseController controller;
  const PurchaseHistory({super.key, required this.controller});
  @override
  State<PurchaseHistory> createState() => _PurchaseHistoryState();
}

class _PurchaseHistoryState extends State<PurchaseHistory> {
  PurchaseController get c => widget.controller;
  final search = TextEditingController();
  final scroll = ScrollController();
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
      c.reload();
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    search.dispose();
    scroll.dispose();
    super.dispose();
  }

  void apply() {
    timer?.cancel();
    c.search = search.text;
    if (scroll.hasClients) scroll.jumpTo(0);
    c.reload();
  }

  Future<void> filters() async {
    final result = await _showFilters(context, c.filters);
    if (!mounted || result == null) return;
    c.filters = result;
    apply();
  }

  Future<void> actions(PurchaseRow row) async {
    final id = row['id'] as int;
    final action = await showMkSheet<String>(
      context,
      title: 'Purchase #$id',
      layout: MkSheetLayout.menu,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const MkSheetAction(
            value: 'view',
            label: 'View details',
            icon: MkIcons.sales,
          ),
          if (c.can('update') && row['status'] != 'voided')
            const MkSheetAction(
              value: 'edit',
              label: 'Edit purchase',
              icon: MkIcons.edit,
            ),
          if (c.can('delete')) ...[
            const Divider(height: 1),
            const MkSheetAction(
              value: 'delete',
              label: 'Delete purchase',
              icon: MkIcons.delete,
              destructive: true,
            ),
          ],
        ],
      ),
    );
    if (!mounted || action == null) return;
    if (action == 'delete') {
      await _delete(context, c, id);
      return;
    }
    context.push('/purchases/$id${action == 'edit' ? '/edit' : ''}');
  }

  Widget record(PurchaseRow row, bool table) {
    final id = row['id'];
    if (table) {
      return _table.row(
        context,
        onTap: () => context.push('/purchases/$id'),
        onActions: () => actions(row),
        action: IconButton(
          tooltip: context.tr('Actions for purchase #$id'),
          icon: const MkIcon(MkIcons.more),
          onPressed: () => actions(row),
        ),
        cells: [
          MkStack(
            gap: MkSpace.xs,
            children: [
              Text(
                _supplier(row),
                style: Theme.of(context).textTheme.titleSmall,
              ),
              _caption(context, _code(id)),
            ],
          ),
          Text(_displayDate(row['purchase_date'] ?? row['created_at'])),
          _badge(row),
          for (final key in ['total_cost', 'paid_amount', 'credit_amount'])
            Text(
              c.money(row[key]),
              textAlign: TextAlign.end,
              style: key == 'total_cost'
                  ? Theme.of(context).textTheme.titleSmall
                  : null,
            ),
        ],
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: MkSpace.sm),
      child: Card(
        child: RecordActions(
          open: () => actions(row),
          child: InkWell(
            borderRadius: BorderRadius.circular(MkRadius.card),
            onTap: () => context.push('/purchases/$id'),
            child: Padding(
              padding: const EdgeInsets.all(MkSpace.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: _identity(
                          context,
                          _supplier(row),
                          lines: [
                            _code(id),
                            _displayDate(
                              row['purchase_date'] ?? row['created_at'],
                            ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          IconButton(
                            tooltip: context.tr('Actions for purchase #$id'),
                            icon: const MkIcon(MkIcons.more),
                            onPressed: () => actions(row),
                          ),
                          _badge(row),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: MkSpace.xs),
                  _pair(
                    _amount(
                      context,
                      'Total amount',
                      c.money(row['total_cost']),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        _caption(
                          context,
                          'Paid ${c.money(row['paid_amount'])}',
                          end: true,
                        ),
                        _caption(
                          context,
                          'Balance ${c.money(row['credit_amount'])}',
                          end: true,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget summary(PagedController list, num total) {
    final hasMore = list.hasMore && list.items.isNotEmpty;
    final count = list.total ?? list.items.length;
    return MkStack(
      children: [
        LayoutBuilder(
          builder: (context, box) {
            final small =
                box.maxWidth < 295 ||
                MediaQuery.textScalerOf(context).scale(14) > 17;
            return _identity(
              context,
              context.tr(_period(c.filters)),
              leading: _mark(context, MkIcons.product),
              lines: [
                hasMore
                    ? '${list.items.length} loaded / $count'
                    : '$count ${count == 1 ? 'purchase' : 'purchases'}',
              ],
              trailing: small
                  ? IconButton(
                      tooltip: context.tr('Change period'),
                      onPressed: filters,
                      icon: const MkIcon(MkIcons.calendarDots),
                    )
                  : MkButton(
                      label: 'Change period',
                      icon: MkIcons.calendarBlank,
                      variant: MkButtonVariant.secondary,
                      onPressed: filters,
                    ),
            );
          },
        ),
        MkMetricPair(
          MkMetricCard(
            label: hasMore ? 'Loaded purchase amount' : 'Total purchase amount',
            value: c.money(total),
            icon: const MkIcon(MkIcons.shoppingBag),
            tone: MkTone.primary,
            amount: true,
          ),
          MkMetricCard(
            label: 'Current unpaid balance',
            value: c.payable == null ? '—' : c.money(c.payable),
            icon: const MkIcon(MkIcons.wallet),
            tone: MkTone.danger,
            amount: true,
            hint: 'All suppliers / all dates',
          ),
        ),
      ],
    );
  }

  static const _table = MkRecordTable(
    [
      ('Supplier', 22),
      ('Date', 16),
      ('Status', 14),
      ('Total amount', 16),
      ('Paid', 16),
      ('Balance', 16),
    ],
    numeric: {3, 4, 5},
  );

  @override
  Widget build(BuildContext context) => _table.layout(_list);

  Widget _list(bool table) => ListenableBuilder(
    listenable: Listenable.merge([c, c.history, c.workspace]),
    builder: (context, _) {
      final list = c.history;
      final total = list.items.fold<double>(
        0,
        (sum, r) => sum + saleNumber(r['total_cost']),
      );

      return Stack(
        children: [
          MkRefreshIndicator(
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
                        controller: search,
                        label: 'Search purchases',
                        onSubmitted: (_) => apply(),
                        onClear: apply,
                        onChanged: (_) {
                          timer?.cancel();
                          timer = Timer(
                            const Duration(milliseconds: 300),
                            apply,
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: MkSpace.sm),
                    MkFilterButton(
                      count: c.filters.length,
                      label: 'Filter purchases',
                      onPressed: filters,
                    ),
                  ],
                ),
                beforeSearch: summary(list, total),
                key: const PageStorageKey('purchase-history'),
                controller: scroll,
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(
                  MkSpace.pageEdge,
                  4,
                  MkSpace.pageEdge,
                  88,
                ),
                itemCount: list.items.length + 2,
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return MkStack(
                      gap: MkSpace.md,
                      children: [
                        if (list.refreshing) const MkLoadingState(),
                        if (table && list.items.isNotEmpty)
                          _table.header()
                        else
                          const SizedBox.shrink(),
                      ],
                    );
                  }
                  if (index <= list.items.length) {
                    return MkMotion(
                      effect: MkEffect.row,
                      value: list.items[index - 1]['id'],
                      child: record(list.items[index - 1], table),
                    );
                  }
                  if (list.items.isEmpty) {
                    if (list.refreshing) return const SizedBox.shrink();
                    if (list.loading || !c.started) {
                      return const MkLoadingState();
                    }
                    if (list.error == null) {
                      return c.query.isNotEmpty
                          ? MkEmptyState.filtered(
                              title: 'No matching purchases',
                              icon: MkIcons.truck,
                              onClear: () {
                                search.clear();
                                c.filters = {};
                                apply();
                              },
                            )
                          : MkEmptyState(
                              title: 'No purchases yet',
                              message: 'Received stock and supplier payments will appear here.',
                              icon: MkIcons.truck,
                              action: c.can('create')
                                  ? MkButton(
                                      label: 'New purchase',
                                      onPressed: () =>
                                          context.push('/purchases/new'),
                                    )
                                  : null,
                            );
                    }
                  }
                  return _footer(list);
                },
              ),
            ),
          ),
          if (c.can('create'))
            Positioned(
              right: MkSpace.lg,
              bottom: MkSpace.lg,
              child: MkToolbarItem(
                action: true,
                child: MkAddButton(
                  tooltip: context.tr('New purchase'),
                  onPressed: () => context.push('/purchases/new'),
                ),
              ),
            ),
        ],
      );
    },
  );
}

class PurchaseDetail extends StatefulWidget {
  final PurchaseController controller;
  final int id;
  const PurchaseDetail({super.key, required this.controller, required this.id});
  @override
  State<PurchaseDetail> createState() => _PurchaseDetailState();
}

class _PurchaseDetailState extends State<PurchaseDetail> {
  PurchaseController get c => widget.controller;
  String? error;
  bool printing = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) load();
    });
  }

  Future<void> load({bool refresh = false}) async {
    setState(() => error = null);
    try {
      if (refresh) await c.workspace.refresh();
      if (mounted) await c.detail(widget.id, force: refresh);
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    }
  }

  Future<void> printRow(PurchaseRow row) async {
    setState(() => printing = true);
    try {
      await printPurchase(row, c.money);
    } catch (e) {
      if (mounted) showMkSnackBar(context, e.toString(), tone: MkTone.danger);
    } finally {
      if (mounted) setState(() => printing = false);
    }
  }

  Widget contents(PurchaseRow row) {
    final items = (row['items'] as List).whereType<Map>().toList();
    final date = _displayDate(row['purchase_date'] ?? row['created_at']),
        method = (row['payment_method'] ?? 'Cash').toString();
    final paid = saleNumber(row['paid_amount']),
        due = saleNumber(row['credit_amount']);
    final supplierLink =
        row['supplier_id'] != null && c.workspace.allowed('/suppliers');
    final time = DateTime.tryParse(row['created_at']?.toString() ?? '');
    Widget field(String label, Widget value) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [_caption(context, label), value],
    );
    final data = [
      field(
        'Purchase date',
        MkLabel(date, style: Theme.of(context).textTheme.titleSmall),
      ),
      field(
        'Payment method',
        MkLabel(method, style: Theme.of(context).textTheme.titleSmall),
      ),
      field('Status', _badge(row)),
    ];
    return MkSectionGrid(
      minWidth: 440,
      children: [
        MkPanel(
          child: MkStack(
            gap: MkSpace.sm,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _code(widget.id),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    tooltip: context.tr('Print purchase'),
                    onPressed: printing ? null : () => printRow(row),
                    icon: const MkIcon(MkIcons.printer),
                  ),
                ],
              ),
              InkWell(
                onTap: supplierLink
                    ? () => _supplierInfo(context, c, row['supplier_id'])
                    : null,
                child: _identity(
                  context,
                  _supplier(row),
                  lines: [
                    'Supplier',
                    if ((row['reference_no'] ?? '') != '') row['reference_no'],
                  ],
                  trailing: supplierLink
                      ? const MkIcon(MkIcons.chevronRight)
                      : null,
                ),
              ),
              const Divider(),
              LayoutBuilder(
                builder: (context, box) =>
                    box.maxWidth < 290 ||
                        MediaQuery.textScalerOf(context).scale(14) > 18
                    ? MkStack(children: data)
                    : IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (var i = 0; i < 3; i++) ...[
                              if (i != 0) const VerticalDivider(),
                              Expanded(flex: i == 2 ? 4 : 5, child: data[i]),
                            ],
                          ],
                        ),
                      ),
              ),
              if (row['expected_delivery'] != null)
                MkKeyValue(
                  'Expected delivery',
                  _displayDate(row['expected_delivery']),
                ),
            ],
          ),
        ),
        MkPanel(
          title: 'Items (${items.length})',
          child: MkStack(
            children: [
              for (final item in items) ...[
                _itemSummary(
                  context,
                  leading: _mark(context, MkIcons.product),
                  name: item['product_name'].toString(),
                  info:
                      '${quantityLabel(saleNumber(item['base_quantity']))} paid + ${quantityLabel(saleNumber(item['base_foc_quantity']))} FOC (base units)',
                  unit:
                      '${c.money(item['unit_cost'])} × ${quantityLabel(saleNumber(item['quantity']))} ${item['unit_name']}${item['effective_unit_cost'] == null ? '' : '\nEffective cost ${c.money(item['effective_unit_cost'])}'}',
                  total: c.money(item['line_total']),
                ),
                const Divider(height: 1),
              ],
              _tint(
                context,
                MkStack(
                  gap: MkSpace.xs,
                  children: [
                    MkKeyValue('Subtotal', c.money(row['total_cost'])),
                    MkKeyValue('Discount', c.money(row['discount'])),
                    _total(context, 'Total amount', c.money(row['total_cost'])),
                    const Divider(),
                    MkKeyValue('Paid amount', c.money(paid)),
                    _total(context, 'Balance', c.money(due), due: due > 0),
                    if (due > 0)
                      _caption(context, 'Shop owes supplier', end: true),
                  ],
                ),
              ),
            ],
          ),
        ),
        MkPanel(
          title: 'Payment history (${paid > 0 ? 1 : 0})',
          child: paid > 0
              ? _identity(
                  context,
                  '$date${time == null ? '' : ', ${TimeOfDay.fromDateTime(time).format(context)}'}',
                  lines: [method],
                  leading: _mark(context, MkIcons.payment),
                  trailing: Text(
                    c.money(paid),
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                )
              : _caption(context, 'No payment recorded'),
        ),
        if ((row['note'] ?? '') != '')
          MkPanel(title: 'Note', child: Text(row['note'])),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([c, c.workspace]),
    builder: (context, _) {
      final row = c.records[widget.id];
      final edit = row != null && c.can('update') && row['status'] != 'voided',
          remove = row != null && c.can('delete');
      final editButton = MkButton(
        label: 'Edit',
        icon: MkIcons.edit,
        variant: MkButtonVariant.secondary,
        onPressed: c.busy
            ? null
            : () => context.push('/purchases/${widget.id}/edit'),
      );
      final deleteButton = MkButton(
        label: 'Delete',
        icon: MkIcons.delete,
        variant: MkButtonVariant.danger,
        onPressed: c.busy
            ? null
            : () async {
                if (await _delete(context, c, widget.id) && context.mounted) {
                  context.pop();
                }
              },
      );
      return Column(
        children: [
          Expanded(
            child: MkRefreshIndicator(
              onRefresh: () => load(refresh: true),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: MkSpace.pagePadding,
                children: [
                  if (error != null) ...[
                    MkNotice(message: error!, tone: MkTone.danger),
                    MkButton(
                      label: 'Retry',
                      onPressed: () => load(refresh: true),
                    ),
                  ],
                  if (row == null && error == null) const MkLoadingState(),
                  if (row != null) contents(row),
                ],
              ),
            ),
          ),
          if (edit && remove)
            MkFormActions(secondary: editButton, primary: deleteButton)
          else if (edit || remove)
            MkFormActions(primary: edit ? editButton : deleteButton),
        ],
      );
    },
  );
}
