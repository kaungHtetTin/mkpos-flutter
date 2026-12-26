part of '../transactions/transactions.dart';

class FinanceScreen extends StatelessWidget {
  final FinanceController c;
  final String module;
  const FinanceScreen(this.c, this.module, {super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: c,
    builder: (_, _) {
      final v = switch (module) {
        'reports' => FinanceView.reports,
        'products' => FinanceView.products,
        'expenses' => FinanceView.expenses,
        _ => c.tab,
      };
      if (!c.allowed(v, 'view')) {
        return const Padding(
          padding: MkSpace.pagePadding,
          child: MkNotice(message: 'Permission denied.', tone: MkTone.danger),
        );
      }
      if (v.payment) {
        final tabs = {
          if (c.allowed(FinanceView.customers, 'view'))
            FinanceView.customers: 'Customers',
          if (c.allowed(FinanceView.suppliers, 'view'))
            FinanceView.suppliers: 'Suppliers',
        };
        final views = tabs.keys.toList();
        final index = views.indexOf(v);
        return Column(
          children: [
            MkSectionTabs(
              labels: tabs.values.toList(),
              initialIndex: index,
              onTap: (index) {
                c.tab = views[index];
                c.changed();
              },
            ),
            Expanded(
              child: IndexedStack(
                index: index,
                children: [
                  for (final type in views)
                    if (v == type || c.feeds[type]?.started == true)
                      TickerMode(
                        enabled: v == type,
                        key: ValueKey(type),
                        child: _FinanceList(c.feed(type)),
                      )
                    else
                      const SizedBox.shrink(),
                ],
              ),
            ),
          ],
        );
      }
      final feed = c.feed(v);
      return v == FinanceView.reports ? _Reports(feed) : _FinanceList(feed);
    },
  );
}

Widget _financeTabs<T>(
  BuildContext context,
  Map<String, T> choices,
  T current,
  ValueChanged<T> select,
) => Card(
  child: Padding(
    padding: const EdgeInsets.all(4),
    child: Row(
      children: [
        for (final e in choices.entries)
          Expanded(
            child: Semantics(
              selected: current == e.value,
              child: MkButton(
                label: e.key,
                variant: e.value == current
                    ? MkButtonVariant.primary
                    : MkButtonVariant.ghost,
                onPressed: () => select(e.value),
              ),
            ),
          ),
      ],
    ),
  ),
);

class _FinanceList extends StatefulWidget {
  final FinanceFeed feed;
  const _FinanceList(this.feed);
  @override
  State<_FinanceList> createState() => _FinanceListState();
}

class _FinanceListState extends State<_FinanceList> {
  FinanceFeed get f => widget.feed;
  FinanceController get c => f.c;
  FinanceView get v => f.v;
  PagedController get list => f.list;
  late final search = TextEditingController(text: f.search);
  final scroll = ScrollController();
  Timer? timer;
  bool expanded = false;
  @override
  void initState() {
    super.initState();
    scroll.addListener(() {
      if (scroll.position.extentAfter < 300 && list.error == null) {
        list.loadMore();
      }
    });
    if (!f.started) f.reload();
    unawaited(c.configure(v));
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
    f.search = search.text.trim();
    if (scroll.hasClients) scroll.jumpTo(0);
    f.reload();
  }

  Future<void> filter() async {
    final next = await _financeFilters(context, f);
    if (mounted && next != null) {
      f.filters = next;
      apply();
    }
  }

  Widget searchBar() {
    final count =
        f.filters.keys
            .where((k) => !['start', 'end', 'preset'].contains(k))
            .length +
        (f.filters['preset'] == f.defaults['preset'] ? 0 : 1);
    return Row(
      children: [
        Expanded(
          child: MkSearchField(
            controller: search,
            label: v.payment
                ? 'Search ${v.party}s'
                : v.report
                ? 'Search products'
                : 'Search expenses',
            onChanged: (_) {
              timer?.cancel();
              timer = Timer(const Duration(milliseconds: 300), apply);
            },
            onSubmitted: (_) => apply(),
            onClear: apply,
          ),
        ),
        const SizedBox(width: 8),
        MkFilterButton(
          count: count,
          label: 'Filter ${v.report ? 'product sales' : v.module}',
          onPressed: filter,
        ),
      ],
    );
  }

  Widget metric(
    String label,
    Object? value,
    IconData icon, {
    bool outgoing = false,
    bool highlighted = false,
    int? count,
  }) {
    return MkMetricCard(
      label: label,
      value: value == null ? '—' : c.money(value),
      icon: MkIcon(icon),
      amount: true,
      tone: outgoing
          ? MkTone.danger
          : highlighted
          ? MkTone.primary
          : MkTone.neutral,
      hint: count == null
          ? null
          : "$count ${count == 1 ? 'payment' : 'payments'}",
    );
  }

  Widget metrics() {
    final s = f.summary;
    final period = _financePeriod(f.filters);
    final payments = v.payment;
    final supplier = v == FinanceView.suppliers;
    Widget paymentMetric(String key) => metric(
      key == 'incoming'
          ? supplier
                ? 'Supplier returns'
                : 'Customer payments received'
          : supplier
          ? 'Shop pays suppliers'
          : 'Shop pays customers',
      s[key],
      key == 'incoming' ? MkIcons.arrowDownLeft : MkIcons.arrowUpRight,
      outgoing: key == 'outgoing',
      highlighted: key == 'incoming',
      count: (s['${key}_count'] as num?)?.toInt(),
    );
    return MkStack(
      gap: MkSpace.sm,
      children: [
        InkWell(
          onTap: filter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Row(
              children: [
                const MkIcon(MkIcons.calendarBlank, size: 16),
                const SizedBox(width: 8),
                Expanded(
                  child: MkLabel(
                    period,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                if (!payments && !v.report)
                  _caption(context, 'Filtered period'),
                const MkIcon(MkIcons.chevronRight, size: 18),
              ],
            ),
          ),
        ),
        if (payments)
          MkMetricPair(
            paymentMetric(supplier ? 'outgoing' : 'incoming'),
            paymentMetric(supplier ? 'incoming' : 'outgoing'),
          )
        else if (v.report)
          MkPanel(
            child: MkStack(
              children: [
                _pair(
                  _amount(context, 'Products', '${s['product_count'] ?? 0}'),
                  _amount(context, 'Sales amount', c.money(s['total'])),
                  divide: true,
                ),
                _pair(
                  _amount(
                    context,
                    'Units sold',
                    quantityLabel(saleNumber(s['quantity'])),
                  ),
                  _amount(
                    context,
                    'FOC units',
                    quantityLabel(saleNumber(s['foc_quantity'])),
                  ),
                  divide: true,
                ),
              ],
            ),
          )
        else ...[
          MkMetricPair(
            metric(
              'Today',
              s['today_total'],
              MkIcons.calendarBlank,
              highlighted: true,
            ),
            metric('This month', s['month_total'], MkIcons.calendarDots),
          ),
          InkWell(
            onTap: () => setState(() => expanded = !expanded),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(
                children: [
                  MkDisclosureIcon(expanded, sideways: true),
                  const MkLabel('Spending details'),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: mkDuration(context, 200),
            alignment: Alignment.topCenter,
            child: expanded
                ? MkPanel(
                    child: MkStack(
                      children: [
                        MkKeyValue(
                          'Filtered spending',
                          c.money(s['filter_total']),
                        ),
                        MkKeyValue(
                          'Matching expenses',
                          '${s['matching_count'] ?? 0}',
                        ),
                        MkKeyValue(
                          'Top category',
                          s['top_category']?['category'] ?? '—',
                        ),
                        if (s['top_category'] != null)
                          MkKeyValue(
                            'Category total',
                            c.money(s['top_category']['total']),
                          ),
                      ],
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ],
    );
  }

  MkRecordTable get _table {
    if (v.report) {
      return const MkRecordTable(
        [
          ('Product', 29),
          ('Category', 15),
          ('Sales', 10),
          ('Units sold', 13),
          ('FOC units', 13),
          ('Sales amount', 20),
        ],
        numeric: {2, 3, 4, 5},
        actions: false,
      );
    }
    if (v.payment) {
      return MkRecordTable(
        [
          (v == FinanceView.suppliers ? 'Supplier' : 'Customer', 24),
          ('Date', 17),
          ('Direction', 22),
          ('Payment method', 19),
          ('Amount', 18),
        ],
        numeric: const {4},
      );
    }
    return const MkRecordTable(
      [
        ('Expense', 28),
        ('Category', 18),
        ('Date', 17),
        ('Payment method', 18),
        ('Amount', 19),
      ],
      numeric: {4},
    );
  }

  Widget header(bool table) {
    final total = list.total ?? list.items.length;
    final payments = v.payment;
    return MkStack(
      gap: MkSpace.sm,
      children: [
        if (v != FinanceView.expenses) metrics(),
        Row(
          children: [
            if (v == FinanceView.expenses)
              Expanded(
                child: MkLabel(
                  'Expense history',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
            _caption(
              context,
              _financeCount(
                total,
                payments
                    ? 'transaction'
                    : v.report
                    ? 'product'
                    : 'record',
              ),
            ),
          ],
        ),
        if (list.refreshing) const MkLoadingState(),
        if (table && list.items.isNotEmpty)
          _table.header()
        else
          const SizedBox.shrink(),
      ],
    );
  }

  void edit(int id) => context.push(
    v.payment
        ? '/transactions/${v == FinanceView.suppliers ? 'supplier-payments' : 'payments'}/$id/edit'
        : '/expenses/$id/edit',
  );
  Future<void> actions(TransactionRow row, {bool detail = false}) async {
    final name = v.payment ? row['${v.party}_name'] ?? 'Payment' : row['title'];
    final result = await showMkSheet<String>(
      context,
      title: detail
          ? 'Payment details'
          : v.payment
          ? 'Payment actions'
          : 'Expense actions',
      layout: MkSheetLayout.menu,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: MkStack(
              gap: MkSpace.sm,
              children: [
                MkKeyValue(name, c.money(row['amount'])),
                if (detail) ...[
                  MkKeyValue(
                    'Reference',
                    row['reference_no'] ?? '#${row['id']}',
                  ),
                  MkKeyValue('Date', row['created_at'] ?? '—'),
                  MkKeyValue(
                    'Direction',
                    _directions(v)[row['direction']] ?? '—',
                  ),
                  MkKeyValue('Method', row['payment_method'] ?? 'Cash'),
                  if ((row['note'] ?? '') != '')
                    MkKeyValue('Note', row['note']),
                ],
              ],
            ),
          ),
          if (c.allowed(v, 'update'))
            MkSheetAction(
              value: 'edit',
              label: 'Edit ${v.noun}',
              icon: MkIcons.edit,
            ),
          if (c.allowed(v, 'delete')) ...[
            const Divider(height: 1),
            MkSheetAction(
              value: 'delete',
              label: 'Delete ${v.noun}',
              icon: MkIcons.delete,
              destructive: true,
            ),
          ],
        ],
      ),
    );
    if (!mounted) return;
    if (result == 'edit') edit(row['id']);
    if (result == 'delete') await _financeDelete(context, c, v, row);
  }

  Widget record(TransactionRow row, bool table) {
    final name =
        (v.payment
                ? row['${v.party}_name'] ?? 'Unknown ${v.party}'
                : v.report
                ? row['product_name']
                : row['title'])
            .toString();
    final outgoing = (row['direction'] ?? '').toString().startsWith('shop_to');
    final theme = Theme.of(context);
    final editable = c.allowed(v, 'update') || c.allowed(v, 'delete');
    final category = (row['category'] ?? '').toString();
    final icon = switch (category.toLowerCase()) {
      'transport' => MkIcons.truck,
      'rent' => MkIcons.house,
      'utilities' => MkIcons.lightning,
      _ => MkIcons.wallet,
    };
    if (table) {
      final title = Text(name, style: theme.textTheme.titleSmall);
      if (v.report) {
        return _table.row(
          context,
          cells: [
            MkStack(
              gap: MkSpace.xs,
              children: [
                title,
                if ((row['sku'] ?? '') != '') _caption(context, row['sku']),
              ],
            ),
            Text(category.isEmpty ? '?' : category),
            Text('${row['sale_count']}'),
            Text(quantityLabel(saleNumber(row['quantity']))),
            Text(quantityLabel(saleNumber(row['foc_quantity']))),
            Text(
              c.money(row['total']),
              style: theme.textTheme.titleSmall,
              textAlign: TextAlign.end,
            ),
          ],
        );
      }
      final open = v.payment || editable
          ? () => actions(row, detail: v.payment)
          : null;
      return _table.row(
        context,
        onTap: open,
        action: open == null
            ? null
            : IconButton(
                tooltip: context.tr(
                  v.payment
                      ? "Actions for payment ${row['id']}"
                      : 'Actions for $name',
                ),
                onPressed: open,
                icon: MkIcon(
                  v.payment ? MkIcons.chevronRight : MkIcons.more,
                  size: 18,
                ),
              ),
        cells: [
          MkStack(
            gap: MkSpace.xs,
            children: [
              title,
              if (v.payment)
                _caption(context, row['reference_no'] ?? "#${row['id']}")
              else if ((row['note'] ?? '') != '')
                _caption(context, row['note']),
            ],
          ),
          if (v.payment) ...[
            Text(_displayDate(row['created_at'])),
            MkLabel(_directions(v)[row['direction']] ?? 'Payment'),
          ] else ...[
            Text(category.isEmpty ? context.tr('Uncategorized') : category),
            Text(_displayDate(row['expense_date'])),
          ],
          Text(context.paymentLabel(row['payment_method'] ?? 'Cash')),
          Text(
            c.money(row['amount']),
            textAlign: TextAlign.end,
            style: theme.textTheme.titleSmall?.copyWith(
              color: v.payment
                  ? outgoing
                        ? theme.colorScheme.error
                        : theme.colorScheme.primary
                  : null,
            ),
          ),
        ],
      );
    }
    if (v.report) {
      return MkPanel(
        child: MkStack(
          gap: MkSpace.sm,
          children: [
            _identity(
              context,
              name,
              leading: _mark(context, MkIcons.product),
              lines: [
                [
                  row['sku'],
                  category,
                ].where((e) => e != null && e != '').join(' · '),
              ],
            ),
            _pair(
              _amount(context, 'Sales amount', c.money(row['total'])),
              _amount(context, 'Sales', '${row['sale_count']}'),
              divide: true,
            ),
            _pair(
              _amount(
                context,
                'Units sold',
                quantityLabel(saleNumber(row['quantity'])),
              ),
              _amount(
                context,
                'FOC units',
                quantityLabel(saleNumber(row['foc_quantity'])),
              ),
            ),
          ],
        ),
      );
    }
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(MkSurfaceStyle.cardRadius),
        onTap: v.payment || editable
            ? () => actions(row, detail: v.payment)
            : null,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            MkSpace.cardInset,
            MkSpace.cardInset,
            MkSpace.xs,
            MkSpace.cardInset,
          ),
          child: MkStack(
            gap: MkSpace.labelGap,
            children: [
              Row(
                children: [
                  if (v.payment)
                    _avatar(context, name, size: 36)
                  else
                    _mark(context, icon, round: true),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 6,
                    child: MkStack(
                      gap: MkSpace.labelGap,
                      children: [
                        Text(name, style: theme.textTheme.titleSmall),
                        if (v.payment)
                          _caption(
                            context,
                            _directions(v)[row['direction']] ?? 'Payment',
                          )
                        else ...[
                          Text(
                            category.isEmpty
                                ? context.tr('Uncategorized')
                                : category,
                            style: theme.textTheme.labelMedium,
                          ),
                          _caption(context, _displayDate(row['expense_date'])),
                          if ((row['note'] ?? '') != '')
                            Text(
                              row['note'],
                              style: theme.textTheme.labelMedium,
                            ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    flex: 5,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        if (v.payment)
                          _caption(
                            context,
                            _displayDate(row['created_at']),
                            end: true,
                          ),
                        Text(
                          c.money(row['amount']),
                          textAlign: TextAlign.end,
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: v.payment
                                ? outgoing
                                      ? theme.colorScheme.error
                                      : theme.colorScheme.primary
                                : null,
                          ),
                        ),
                        if (!v.payment)
                          _caption(
                            context,
                            row['payment_method'] ?? 'Cash',
                            end: true,
                          ),
                      ],
                    ),
                  ),
                  if (!v.payment && editable)
                    IconButton(
                      tooltip: context.tr('Actions for $name'),
                      onPressed: () => actions(row),
                      icon: const MkIcon(MkIcons.more, size: 18),
                    ),
                ],
              ),
              if (v.payment)
                Row(
                  children: [
                    const MkIcon(MkIcons.wallet, size: 15),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _caption(
                        context,
                        "${row['payment_method'] ?? 'Cash'}   ·   ${row['reference_no'] ?? '#${row['id']}'}",
                      ),
                    ),
                    IconButton(
                      tooltip: context.tr('Actions for payment ${row['id']}'),
                      onPressed: () => actions(row, detail: true),
                      icon: const MkIcon(MkIcons.chevronRight),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => _table.layout(_list);

  Widget _list(bool table) => ListenableBuilder(
    listenable: list,
    builder: (_, _) => Stack(
      children: [
        MkRefreshIndicator(
          onRefresh: () async {
            await c.workspace.refresh();
            if (mounted) await f.refresh();
          },
          child: MkResults(
            filters: f.filters.toString(),
            count: list.items.length,
            child: MkSearchList.builder(
              afterSearch: mapEquals(f.filters, f.defaults)
                  ? null
                  : MkActiveFilters(f.filters, (next) {
                      f.filters = next;
                      apply();
                    }, defaults: f.defaults),
              localShortcut: v.payment,
              search: searchBar(),
              beforeSearch: v == FinanceView.expenses ? metrics() : null,
              key: PageStorageKey(v.path),
              controller: scroll,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(
                MkSpace.pageEdge,
                4,
                MkSpace.pageEdge,
                88,
              ),
              itemCount: list.items.length + 2,
              itemBuilder: (_, i) {
                if (i == 0) return header(table);
                if (i <= list.items.length) {
                  return Padding(
                    padding: EdgeInsets.only(bottom: table ? 0 : MkSpace.sm),
                    child: MkMotion(
                      effect: MkEffect.row,
                      value: list.items[i - 1]['id'],
                      child: record(list.items[i - 1], table),
                    ),
                  );
                }
                final noun = v.payment
                    ? 'payments'
                    : v.report
                    ? 'product sales'
                    : 'expenses';
                final icon = v.payment
                    ? MkIcons.payment
                    : v.report
                    ? MkIcons.reports
                    : MkIcons.sales;
                final filtered =
                    f.search.isNotEmpty ||
                    f.filters.length != f.defaults.length ||
                    f.filters.entries.any((e) => e.value != f.defaults[e.key]);
                return InventoryListFooter(
                  list: list,
                  empty: filtered
                      ? MkEmptyState.filtered(
                          title: 'No $noun found',
                          icon: icon,
                          onClear: () {
                            search.clear();
                            f.filters = Map.of(f.defaults);
                            apply();
                          },
                        )
                      : MkEmptyState(
                          title: v.payment
                              ? 'No payments yet'
                              : 'No $noun for this period',
                          message: v.payment
                              ? 'Recorded ${v.party} payments will appear here.'
                              : 'Choose a different date range to see more $noun.',
                          icon: icon,
                          action:
                              v == FinanceView.expenses &&
                                  c.allowed(v, 'create')
                              ? MkButton(
                                  label: 'New expense',
                                  onPressed: () =>
                                      context.push('/expenses/new'),
                                )
                              : !v.payment
                              ? MkButton(
                                  label: 'Change dates',
                                  variant: MkButtonVariant.secondary,
                                  onPressed: filter,
                                )
                              : null,
                        ),
                );
              },
            ),
          ),
        ),
        if (v == FinanceView.expenses && c.allowed(v, 'create'))
          Positioned(
            right: 16,
            bottom: 16,
            child: MkToolbarItem(
              action: true,
              child: MkAddButton(
                tooltip: context.tr('New expense'),
                onPressed: () => context.push('/expenses/new'),
              ),
            ),
          ),
      ],
    ),
  );
}
