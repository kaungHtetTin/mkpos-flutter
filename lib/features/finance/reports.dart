part of '../transactions/transactions.dart';

class _Reports extends StatefulWidget {
  final FinanceFeed feed;
  const _Reports(this.feed);
  @override
  State<_Reports> createState() => _ReportsState();
}

class _ReportsState extends State<_Reports> {
  FinanceFeed get f => widget.feed;
  FinanceController get c => f.c;
  final sections = {
    for (final title in [
      'Cash movement',
      'Inventory & accounts',
      'Sales trend',
      'Breakdowns',
    ])
      title: GlobalKey(),
  };
  String trend = 'month';
  bool values = false;
  int? selectedBar;
  @override
  void initState() {
    super.initState();
    if (!f.started) f.reload();
  }

  Future<void> filter() async {
    final next = await _financeFilters(context, f);
    if (!mounted || next == null) return;
    selectedBar = null;
    f.filters = next;
    await f.reload();
  }

  void products() {
    final next = c.feed(FinanceView.products);
    next.defaults = Map.of(f.filters);
    next.filters = Map.of(f.filters);
    next.search = '';
    next.started = false;
    context.push('/reports/product-sales');
  }

  Widget section(
    String name,
    IconData icon,
    List<Widget> children, {
    Key? key,
    Widget? action,
    String? subtitle,
  }) => MkPanel(
    key: key,
    child: MkStack(
      children: [
        Row(
          children: [
            MkIcon(
              icon,
              size: 19,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: MkLabel(
                name,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            ?action,
          ],
        ),
        if (subtitle != null) _caption(context, subtitle),
        ...children,
      ],
    ),
  );
  List<Widget> amounts(Map data, Map<String, String> labels) => [
    for (final e in labels.entries) ...[
      MkKeyValue(e.value, c.money(data[e.key])),
      if (e.key != labels.keys.last) const Divider(height: 1),
    ],
  ];
  Widget metricGrid(Map<String, Object?> data) => LayoutBuilder(
    builder: (_, box) {
      final cols = MediaQuery.textScalerOf(context).scale(14) > 19
          ? 1
          : box.maxWidth < 310
          ? 2
          : 3;
      return Wrap(
        runSpacing: 12,
        children: [
          for (final e in data.entries)
            SizedBox(
              width: box.maxWidth / cols,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child:
                    const [
                          'Sales',
                          'Credit sales',
                          'Expenses',
                        ].contains(e.key) &&
                        c.workspace.allowed(
                          e.key == 'Expenses' ? '/expenses' : '/sales',
                        )
                    ? InkWell(
                        onTap: () => drill(e.key),
                        child: _amount(
                          context,
                          e.key,
                          c.money(e.value),
                          hint: context.tr('View records'),
                        ),
                      )
                    : _amount(context, e.key, c.money(e.value)),
              ),
            ),
        ],
      );
    },
  );
  List<Widget> ranks(List rows, String field) => [
    if (rows.isEmpty)
      MkEmptyState(
        title: 'No records for this period.',
        icon: switch (field) {
          'product_name' => MkIcons.product,
          'payment_method' => MkIcons.payment,
          _ => MkIcons.sales,
        },
        message: switch (field) {
          'product_name' => 'Sales by product will appear here.',
          'payment_method' => 'Payments by method will appear here.',
          _ => 'Expenses by category will appear here.',
        },
      ),
    for (final (i, row) in rows.indexed) ...[
      if (i > 0) const Divider(height: 1),
      Row(
        children: [
          if (field == 'product_name') ...[
            MkBadge('${i + 1}'),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: MkStack(
              gap: MkSpace.labelGap,
              children: [
                Text(
                  (row[field] ?? 'Uncategorized').toString(),
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                _caption(
                  context,
                  field == 'product_name'
                      ? "Sold ${quantityLabel(saleNumber(row['quantity']))} · FOC ${quantityLabel(saleNumber(row['foc_quantity']))}"
                      : _financeCount(row['count'], 'record'),
                ),
                if (field == 'payment_method')
                  _caption(context, "Sales total ${c.money(row['total'])}"),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              c.money(
                field == 'payment_method' ? row['paid_total'] : row['total'],
              ),
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ),
        ],
      ),
    ],
  ];
  Widget chart(Map series) {
    final items = series['items'] as List? ?? [];
    final max = items.fold<double>(
      0,
      (m, r) =>
          saleNumber(r['total']) > m ? saleNumber(r['total']).toDouble() : m,
    );
    return section('Sales trend', MkIcons.reports, [
      _financeTabs(
        context,
        const {'Monthly': 'month', 'Yearly': 'year'},
        trend,
        (v) => setState(() {
          trend = v;
          selectedBar = null;
        }),
      ),
      Row(
        children: [
          Expanded(
            child: MkLabel(
              series['label'] ?? '',
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ),
          if (items.length >= 2)
            MkSparkline([for (final item in items) saleNumber(item['total'])]),
        ],
      ),
      if (items.isEmpty)
        _caption(context, 'No sales for this period.')
      else ...[
        if (selectedBar case final i? when i < items.length)
          Container(
            padding: MkSpace.cardPadding,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primaryContainer,
              borderRadius: BorderRadius.circular(MkRadius.control),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    items[i]['label'].toString(),
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                Flexible(child: MkAmount(c.money(items[i]['total']))),
              ],
            ),
          ),
        SingleChildScrollView(
          key: ValueKey(trend),
          scrollDirection: Axis.horizontal,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final (i, r) in items.indexed)
                Semantics(
                  button: true,
                  selected: selectedBar == i,
                  label: "${r['label']} · ${c.money(r['total'])}",
                  excludeSemantics: true,
                  child: InkWell(
                    key: ValueKey('trend-$trend-$i'),
                    borderRadius: BorderRadius.circular(MkRadius.control),
                    onTap: () {
                      MkHaptics.selection();
                      setState(() => selectedBar = selectedBar == i ? null : i);
                    },
                    child: Container(
                      constraints: const BoxConstraints(
                        minWidth: AppLayout.touchTarget,
                        minHeight: AppLayout.touchTarget,
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 6,
                      ),
                      child: Column(
                        children: [
                          _caption(
                            context,
                            quantityLabel(saleNumber(r['total'])),
                          ),
                          const SizedBox(height: MkSpace.xs),
                          TweenAnimationBuilder<double>(
                            duration: mkDuration(context, 440),
                            tween: Tween(
                              begin: MediaQuery.disableAnimationsOf(context)
                                  ? 1
                                  : 0,
                              end: 1,
                            ),
                            curve: Curves.easeOutCubic,
                            builder: (_, v, child) => Transform.scale(
                              scaleY: v,
                              alignment: Alignment.bottomCenter,
                              child: child,
                            ),
                            child: AnimatedContainer(
                              duration: mkDuration(context, 420),
                              curve: Curves.easeOutCubic,
                              width: 24,
                              height: max == 0
                                  ? 1
                                  : (saleNumber(r['total']) / max * 120)
                                        .clamp(1, 120)
                                        .toDouble(),
                              decoration: BoxDecoration(
                                color: Theme.of(context).colorScheme.primary
                                    .withValues(
                                      alpha:
                                          selectedBar == null ||
                                              selectedBar == i
                                          ? 1
                                          : .33,
                                    ),
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                          ),
                          _caption(context, r['label'].toString()),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        _caption(context, 'Tap a bar to see its sales.'),
        MkButton(
          label: values ? 'Hide chart values' : 'View chart values',
          variant: MkButtonVariant.secondary,
          onPressed: () => setState(() => values = !values),
        ),
        if (values)
          for (final r in items)
            MkKeyValue(r['label'].toString(), c.money(r['total'])),
      ],
    ], key: sections['Sales trend']);
  }

  List<Widget> content({required bool wide}) {
    final s = f.summary;
    final movement = s['cash_movement'] as Map? ?? {},
        inventory = s['inventory_valuation'] as Map? ?? {},
        accounts = s['current_accounts'] as Map? ?? {};
    final sales = saleNumber(s['sales_total']),
        paid = saleNumber(s['cash_total']),
        credit = saleNumber(s['credit_total']),
        profit = saleNumber(s['profit_estimate']);
    final period = _financePeriod(f.filters), theme = Theme.of(context);
    final ratio = paid + credit == 0
        ? 0.0
        : (paid / (paid + credit)).clamp(0, 1).toDouble();
    final profitText = profit < 0
        ? theme.colorScheme.onErrorContainer
        : Colors.white;
    final profitBody = Padding(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Expanded(
            child: MkStack(
              gap: MkSpace.labelGap,
              children: [
                MkLabel(
                  'Net profit estimate',
                  style: TextStyle(color: profitText),
                ),
                MkAmount(
                  c.money(profit),
                  countUp: true,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: profitText,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                MkLabel(
                  "${_financeCount(s['sales_count'], 'receipt')} · ${sales == 0 ? 0 : (profit / sales * 100).round()}% net margin",
                  style: theme.textTheme.bodySmall?.copyWith(color: profitText),
                ),
              ],
            ),
          ),
          MkIcon(MkIcons.reports, size: 40, color: profitText),
        ],
      ),
    );

    final highlight = profit < 0
        ? Card(color: theme.colorScheme.errorContainer, child: profitBody)
        : MkHighlightPanel(child: profitBody);
    final metrics = MkPanel(
      child: metricGrid({
        'Sales': sales,
        'Paid during sales': paid,
        'Credit sales': credit,
        'Cost of goods': sales - profit - saleNumber(s['expense_total']),
        'Expenses': s['expense_total'],
        'Net profit estimate': profit,
      }),
    );
    final actions = [
      if (f.filters['start'] != null && f.filters['end'] != null)
        MkButton(
          label: 'Compare periods',
          icon: MkIcons.arrowsLeftRight,
          variant: MkButtonVariant.secondary,
          onPressed: compare,
        ),
      if (c.workspace.auth.session?.user['role'] == 'owner' &&
          c.workspace.allowed('/assistant'))
        MkButton(
          label: 'Ask Wyne Wyne',
          icon: MkIcons.sparkle,
          variant: MkButtonVariant.secondary,
          onPressed: ask,
        ),
    ];
    final controls = Wrap(
      spacing: MkSpace.sm,
      runSpacing: MkSpace.sm,
      children: actions,
    );
    final cash = section(
      'Cash movement',
      MkIcons.payment,
      [
        ...amounts(movement, const {
          'sales_received': 'Sales received',
          'debt_collected': 'Customer debt collected',
          'supplier_refunds': 'Supplier refunds',
          'shop_payouts': 'Shop payouts',
          'purchase_payments': 'Paid during purchases',
          'supplier_payments': 'Supplier payments',
          'expenses': 'Expenses',
          'net_movement': 'Net movement',
        }),
        _caption(
          context,
          'Inflows minus outflows for this period. Opening cash is not included.',
        ),
        MkKeyValue(
          'Expected drawer',
          c.money(movement['expected_cash_drawer']),
        ),
      ],
      key: sections['Cash movement'],
      subtitle: period,
    );
    final foc = section('FOC summary', MkIcons.gift, [
      MkKeyValue(
        'FOC issued',
        "${quantityLabel(saleNumber(s['foc_quantity']))} · ${c.money(s['foc_cost'])}",
      ),
      MkKeyValue(
        'FOC received',
        "${quantityLabel(saleNumber(s['purchase_foc_quantity']))} · ${c.money(s['purchase_foc_value'])}",
      ),
    ], subtitle: period);
    final purchases = section('Purchases', MkIcons.shop, [
      ...amounts(s, const {
        'purchase_total': 'Purchases',
        'purchase_paid_total': 'Paid during purchases',
        'purchase_credit_total': 'Credit purchases',
      }),
      _caption(context, _financeCount(s['purchase_count'], 'record')),
    ], subtitle: period);
    final payment = section(
      'Payment breakdown',
      MkIcons.creditCard,
      [
        Row(
          children: [
            SizedBox.square(
              dimension: 82,
              child: CircularProgressIndicator(
                value: ratio,
                strokeWidth: 38,
                strokeAlign: -1,
                backgroundColor: paid + credit == 0
                    ? theme.colorScheme.outlineVariant
                    : theme.colorScheme.primaryContainer,
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(width: 18),
            Expanded(
              child: MkStack(
                children: [
                  _amount(context, 'Paid', c.money(paid)),
                  _amount(context, 'Credit', c.money(credit)),
                ],
              ),
            ),
          ],
        ),
        const MkLabel('Payments received'),
        ...ranks(s['payment_methods'] ?? [], 'payment_method'),
        _tint(context, MkKeyValue('Paid during sales', c.money(paid))),
      ],
      key: sections['Breakdowns'],
      subtitle: period,
    );
    final productsPanel = section(
      'Top products',
      MkIcons.basket,
      ranks(s['top_products'] ?? [], 'product_name'),
      action: MkButton(
        label: 'See more',
        variant: MkButtonVariant.ghost,
        onPressed: products,
      ),
      subtitle: period,
    );
    final expenses = section('Expense categories', MkIcons.wallet, [
      ...ranks(s['expense_categories'] ?? [], 'category'),
      _tint(context, MkKeyValue('Total expenses', c.money(s['expense_total']))),
    ], subtitle: period);
    return [
      if (wide) ...[
        MkResponsiveColumns.form(
          primary: MkStack(
            children: [highlight, if (actions.isNotEmpty) controls],
          ),
          secondary: metrics,
        ),
        MkResponsiveColumns.form(
          primary: cash,
          secondary: MkStack(children: [purchases, foc]),
        ),
      ] else ...[
        highlight,
        metrics,
        if (actions.isNotEmpty) controls,
        cash,
        foc,
      ],
      MkLabel(
        [
          context.tr('Current balances'),
          inventory['as_of'] ?? accounts['as_of'],
        ].whereType<String>().where((v) => v.isNotEmpty).join(' · '),
        key: sections['Inventory & accounts'],
        style: theme.textTheme.titleSmall,
      ),
      MkResponsiveColumns.form(
        primary: section('Current inventory value', MkIcons.product, [
          Text(
            c.money(inventory['investment_value']),
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.bold,
              color: theme.colorScheme.primary,
            ),
          ),
          _caption(context, 'Current stock investment'),
          _caption(
            context,
            "${_financeCount(inventory['product_count'], 'product')} · ${quantityLabel(saleNumber(inventory['stock_units']))} units in stock",
          ),
          MkKeyValue(
            'Potential sales value',
            c.money(inventory['potential_sales_value']),
          ),
          _caption(
            context,
            'Uses positive stock, current unit costs and primary selling prices.',
          ),
        ]),
        secondary: section('Current accounts', MkIcons.customers, [
          ...amounts(accounts, const {
            'receivable_total': 'Customers owe shop',
            'supplier_payable_total': 'Shop owes suppliers',
            'customer_payable_total': 'Shop owes customers',
            'supplier_credit_total': 'Supplier credit',
          }),
          _pair(
            _amount(
              context,
              'Customers owing',
              '${accounts['customers_owing'] ?? 0}',
            ),
            _amount(
              context,
              'Open accounts',
              '${accounts['open_accounts'] ?? 0}',
            ),
          ),
        ]),
      ),
      chart(s['sales_trends']?[trend] ?? {}),
      if (wide)
        MkResponsiveColumns.form(
          primary: MkStack(children: [payment, expenses]),
          secondary: productsPanel,
        )
      else ...[
        payment,
        productsPanel,
        expenses,
        purchases,
      ],
    ];
  }

  Future<void> compare() async {
    final filters = Map.of(f.filters);
    final range = _previousPeriod(filters);
    if (range == null) return;
    final current = f.summary;
    final previous = c.read(
      f.v,
      '/${f.v.path}?${Uri(queryParameters: range).query}',
    );
    await showMkSheet<void>(
      context,
      title: 'Compare periods',
      child: FutureBuilder(
        future: previous,
        builder: (ctx, snapshot) {
          if (snapshot.hasError) {
            return const MkNotice(
              message: 'Unable to compare. Try again.',
              tone: MkTone.warning,
            );
          }
          if (!snapshot.hasData) return const MkLoadingState();
          final old = snapshot.data as Map;
          return MkStack(
            children: [
              MkLabel(
                '${_financePeriod(filters)} · ${context.tr("Previous period")} ${_financePeriod(range)}',
              ),
              for (final e in const {
                'sales_total': 'Sales',
                'expense_total': 'Expenses',
                'profit_estimate': 'Net profit estimate',
              }.entries)
                MkPanel(
                  child: Column(
                    children: [
                      MkKeyValue(e.value, c.money(current[e.key])),
                      MkKeyValue('Previous period', c.money(old[e.key])),
                      const Divider(height: MkSpace.lg),
                      MkMetricDelta(
                        current: saleNumber(current[e.key]),
                        previous: saleNumber(old[e.key]),
                        expense: e.key == 'expense_total',
                        change: c.money(
                          saleNumber(current[e.key]) - saleNumber(old[e.key]),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Future<void> drill(String label) async {
    final expenses = label == 'Expenses';
    final path = expenses ? '/expenses' : '/sales';
    if (!c.workspace.allowed(path)) return;
    final query = <String, String>{
      'status': 'completed',
      if (label == 'Credit sales') 'payment_type': 'credit',
      if (f.filters['start'] != null)
        (expenses ? 'date_from' : 'start'): f.filters['start']!,
      if (f.filters['end'] != null)
        (expenses ? 'date_to' : 'end'): f.filters['end']!,
    };
    final epoch = c.epoch;
    final rows = PagedController(
      fetch: (q) async {
        if (epoch != c.epoch || !c.workspace.allowed(path)) {
          throw const ApiException('Permission denied.');
        }
        final page = await c.inventory.api.request(
          '$path?${Uri(queryParameters: q).query}',
        );
        if (epoch != c.epoch) throw const ApiException('Account changed.');
        return page;
      },
    )..reload(parameters: query);
    try {
      final id = await showMkSheet<int>(
        context,
        title: label,
        child: ListenableBuilder(
          listenable: rows,
          builder: (ctx, _) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_financePeriod(f.filters)),
              for (final r in rows.items)
                ListTile(
                  title: Text(
                    (r['title'] ?? r['receipt_no'] ?? '#${r['id']}').toString(),
                  ),
                  subtitle: Text(
                    _displayDate(r['expense_date'] ?? r['created_at']),
                  ),
                  trailing: Text(
                    c.money(
                      expenses
                          ? r['amount']
                          : label == 'Credit sales'
                          ? r['credit_amount']
                          : r['total'],
                    ),
                  ),
                  onTap: expenses ? null : () => Navigator.pop(ctx, r['id']),
                ),
              if (rows.loading)
                rows.items.isEmpty
                    ? const MkLoadingState()
                    : const MkLoadingMore()
              else if (rows.error != null || rows.hasMore)
                TextButton(
                  onPressed: rows.loadMore,
                  child: MkLabel(rows.error != null ? 'Try again' : 'See more'),
                )
              else if (rows.items.isEmpty)
                const MkEmptyState(
                  title: 'No records for this period.',
                  message: 'Select another period.',
                ),
            ],
          ),
        ),
      );
      if (id != null && mounted && epoch == c.epoch) context.push('/sales/$id');
    } finally {
      rows.dispose();
    }
  }

  void ask() {
    final s = f.summary;
    final prompt =
        '${context.tr("Explain this report")} (${_financePeriod(f.filters)}): ${context.tr("Sales")} ${c.money(s['sales_total'])}, ${context.tr("Expenses")} ${c.money(s['expense_total'])}, ${context.tr("Net profit estimate")} ${c.money(s['profit_estimate'])}.';
    if (c.prepareReport?.call(prompt) == true) {
      context.push('/assistant');
    } else {
      showMkSnackBar(
        context,
        'Finish the current assistant draft first.',
        tone: MkTone.warning,
      );
    }
  }

  Widget reportFrame({required Widget child}) {
    final shortcut = c.workspace.assistantShortcut;
    return ListenableBuilder(
      listenable: shortcut,
      child: child,
      builder: (context, body) => LayoutBuilder(
        builder: (context, box) {
          // The workspace orb occupies 48 px plus its edge inset. Keep amounts
          // readable on either side without narrowing an already compact page.
          final reserve =
              box.maxWidth >= 780 &&
              shortcut.placement == AssistantPlacement.floating &&
              c.workspace.allowed('/assistant');
          final gap = reserve ? 40.0 : 0.0;
          return Padding(
            padding: EdgeInsets.only(
              left: shortcut.right ? 0 : gap,
              right: shortcut.right ? gap : 0,
            ),
            child: MkContentFrame(
              child: SizedBox(width: double.infinity, child: body),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: f.list,
    builder: (_, _) => MkRefreshIndicator(
      onRefresh: () async {
        await c.workspace.refresh();
        if (mounted) await f.refresh();
      },

      child: CustomScrollView(
        key: const PageStorageKey('reports-summary'),
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: MkSpace.pagePadding,
              child: reportFrame(
                child: MkStack(
                  children: [
                    MkToolbarItem(
                      child: Row(
                        children: [
                          Expanded(
                            child: MkButton(
                              label: _financePeriod(f.filters),
                              icon: MkIcons.calendarBlank,
                              trailing: const MkIcon(MkIcons.expand),
                              variant: MkButtonVariant.secondary,
                              onPressed: filter,
                            ),
                          ),
                          const SizedBox(width: 8),
                          MkFilterButton(
                            label: 'Filter reports',
                            count: f.filters['preset'] == 'today' ? 0 : 1,
                            onPressed: filter,
                          ),
                        ],
                      ),
                    ),

                    LayoutBuilder(
                      builder: (context, box) {
                        final overview =
                            c.workspace.allowed('/reports/overview')
                            ? TextButton.icon(
                                key: const ValueKey('business-overview'),
                                onPressed: f.list.loading || f.list.refreshing
                                    ? null
                                    : () => context.push('/reports/overview'),
                                icon: const MkIcon(
                                  MkIcons.squaresFour,
                                  size: 18,
                                ),
                                label: const MkLabel('Business overview'),
                              )
                            : null;
                        final presets = SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              for (final e in const {
                                'today': 'Today',
                                'yesterday': 'Yesterday',
                                'week': 'This week',
                                'month': 'This month',
                              }.entries)
                                Padding(
                                  padding: const EdgeInsets.only(right: 6),
                                  child: ChoiceChip(
                                    label: MkLabel(e.value),
                                    selected: f.filters['preset'] == e.key,
                                    onSelected: (_) {
                                      if (f.filters["preset"] == e.key) return;
                                      selectedBar = null;
                                      f.filters = _range(e.key);
                                      f.reload();
                                    },
                                  ),
                                ),
                            ],
                          ),
                        );
                        if (box.maxWidth >= 700 &&
                            MediaQuery.textScalerOf(context).scale(14) <= 18) {
                          return Row(
                            children: [
                              _fieldLabel(context, 'Report period'),
                              const SizedBox(width: MkSpace.md),
                              Expanded(child: presets),
                              ?overview,
                            ],
                          );
                        }
                        return MkStack(
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: _fieldLabel(context, 'Report period'),
                                ),
                                if (overview != null)
                                  Flexible(flex: 2, child: overview),
                              ],
                            ),
                            presets,
                          ],
                        );
                      },
                    ),
                    if (f.list.loading || f.list.refreshing)
                      const MkLoadingState(),
                    if (f.list.error != null)
                      MkEmptyState.failure(
                        message: f.list.error!,
                        retryLabel: 'Try again',
                        onRetry: f.reload,
                      ),
                  ],
                ),
              ),
            ),
          ),
          if (!f.list.loading && f.list.error == null) ...[
            PinnedHeaderSliver(
              child: Material(
                color: Theme.of(context).scaffoldBackgroundColor,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: MkSpace.pageEdge,
                    vertical: 3,
                  ),
                  child: reportFrame(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final e in sections.entries)
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: MkButton(
                                label: e.key,
                                variant: MkButtonVariant.secondary,
                                onPressed: () {
                                  final target = e.value.currentContext;
                                  if (target != null) {
                                    Scrollable.ensureVisible(
                                      target,
                                      duration: const Duration(
                                        milliseconds: 250,
                                      ),
                                    );
                                  }
                                },
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: MkSpace.pagePadding,
                child: MkMotion(
                  value: f.filters.toString(),
                  child: reportFrame(
                    child: LayoutBuilder(
                      builder: (context, box) {
                        final scale =
                            (MediaQuery.textScalerOf(context).scale(14) / 14)
                                .clamp(1.0, 1.6);
                        return MkStack(
                          gap: MkSpace.md,
                          children: content(wide: box.maxWidth >= 740 * scale),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    ),
  );
}
