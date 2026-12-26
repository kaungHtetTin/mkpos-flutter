part of '../transactions/transactions.dart';

class ContactAccount extends StatefulWidget {
  final ContactController c;
  final int id;
  const ContactAccount(this.c, this.id, {super.key});
  @override
  State<ContactAccount> createState() => _ContactAccountState();
}

class _ContactAccountState extends State<ContactAccount> {
  ContactController get c => widget.c;
  late final ledger = ContactLedger(c, widget.id);
  final scroll = ScrollController(),
      search = TextEditingController(),
      movementSearch = TextEditingController();
  Timer? timer;
  bool payments = false;
  final positions = <bool, double>{};
  final showPayment = ValueNotifier<bool>(false);
  final headerKey = GlobalKey();

  String get base => '/${c.resource}/${widget.id}';
  PagedController get list => payments ? ledger.movements : ledger.trades;
  @override
  void initState() {
    super.initState();
    scroll.addListener(() {
      final height = headerKey.currentContext?.size?.height;
      if (height != null) showPayment.value = scroll.offset >= height;
      if (scroll.position.extentAfter < 250 && list.error == null) {
        list.loadMore();
      }
    });
    ledger.reload();
    if (c.supplier && c.settings.isEmpty) {
      unawaited(c.configure().catchError((Object _) {}));
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    search.dispose();
    movementSearch.dispose();
    scroll.dispose();
    showPayment.dispose();
    ledger.dispose();
    super.dispose();
  }

  Future<void> refresh() async {
    await c.workspace.refresh();
    if (mounted && c.enabled) await ledger.reload();
  }

  void switchTab(bool next) {
    if (next == payments) return;
    if (timer?.isActive == true) apply();
    if (scroll.hasClients) positions[payments] = scroll.offset;
    final headerHeight = headerKey.currentContext?.size?.height ?? 0;
    final boundary = headerHeight + 18;
    final wasPinned = scroll.hasClients && scroll.offset >= boundary;
    setState(() => payments = next);
    void restore() {
      if (!mounted || payments != next || !scroll.hasClients) return;
      final offset = positions[next] ?? (wasPinned ? boundary : 0.0);
      scroll.jumpTo(offset.clamp(0.0, scroll.position.maxScrollExtent));
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      restore();
    });
    if (next && !ledger.paymentsStarted) {
      ledger.paymentsStarted = true;
      ledger.movements.reload(parameters: ledger.params(true)).then((_) {
        if (mounted) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            restore();
          });
        }
      });
    }
  }

  void apply() {
    timer?.cancel();
    ledger.search = search.text.trim();
    ledger.paymentSearch = movementSearch.text.trim();
    list.reload(parameters: ledger.params(payments));
  }

  Future<void> filter() async {
    final method = payments && c.supplier;
    final next = await _showFilters(
      context,
      method ? ledger.paymentFilters : ledger.filters,
      contactTitle: payments
          ? 'Payment filters'
          : c.supplier
          ? 'Purchase filters'
          : 'Sales filters',
      contactDates: true,
      contactMethods: method ? c.methods : null,
      customerDates: !c.supplier,
      choices: method
          ? {
              'direction': (
                'Direction',
                {'': 'All directions', ...c.directions},
              ),
            }
          : null,
    );
    if (!mounted || next == null) return;
    if (method) {
      ledger.paymentFilters = next;
    } else {
      ledger.filters = next;
    }
    apply();
    if (!c.supplier && ledger.paymentsStarted) {
      (payments ? ledger.trades : ledger.movements).reload(
        parameters: ledger.params(!payments),
      );
    }
  }

  Future<void> paymentActions(TransactionRow row) async {
    final action = await showMkSheet<String>(
      context,
      title: c.money(row['amount']),
      layout: MkSheetLayout.menu,
      child: Column(
        children: [
          if (c.payments('update'))
            const MkSheetAction(
              value: 'edit',
              icon: MkIcons.edit,
              label: 'Edit payment',
            ),
          if (c.payments('delete')) ...[
            const Divider(height: 1),
            const MkSheetAction(
              value: 'delete',
              icon: MkIcons.delete,
              label: 'Delete payment',
              destructive: true,
            ),
          ],
        ],
      ),
    );
    if (!mounted) return;
    if (action == 'edit') context.push('$base/payments/${row['id']}/edit');
    if (action == 'delete') {
      await _removeContact(context, c, row, owner: widget.id);
    }
  }

  bool expanded = false;
  Widget metrics(List<(String, String)> values) {
    final theme = Theme.of(context);
    Widget field(int i) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _caption(context, values[i].$1),
        const SizedBox(height: 3),
        MkLabel(
          values[i].$2,
          style: theme.textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
    if (MediaQuery.textScalerOf(context).scale(14) > 18) {
      return MkStack(
        gap: MkSpace.xs,
        children: [for (final v in values) MkKeyValue(v.$1, v.$2)],
      );
    }
    return IntrinsicHeight(
      child: Row(
        children: [
          for (var i = 0; i < values.length; i++) ...[
            if (i > 0) const VerticalDivider(width: 16, thickness: 1),
            Expanded(child: field(i)),
          ],
        ],
      ),
    );
  }

  String tabLabel(bool payment) {
    if (!c.supplier) return payment ? 'Payment records' : 'Credit sales';
    final count = (payment ? ledger.movements : ledger.trades).total;
    final title = payment ? 'Payment records' : 'Purchases';
    return count == null ? title : '$title ($count)';
  }

  String historySummary() {
    final count = _contactCount(list, payments ? 'payments' : c.trade);
    if (c.supplier) return count;
    num sum(String key) =>
        list.items.fold<num>(0, (t, r) => t + saleNumber(r[key]));
    if (payments) {
      final received = list.items
          .where((r) => r['direction'] != 'shop_to_customer')
          .fold<num>(0, (t, r) => t + saleNumber(r['amount']));
      return "$count · ${list.hasMore ? 'Loaded' : 'Total'} received ${c.money(received)}";
    }
    return "$count · ${list.hasMore ? 'Loaded total' : 'Total'} ${c.money(sum('total'))} · Due ${c.money(sum('credit_amount'))}";
  }

  Widget header(TransactionRow row) {
    final balance = saleNumber(row['balance']);
    final paid =
        saleNumber(row['paid_total']) +
        (c.supplier
            ? 0
            : saleNumber(row['total_sales']) - saleNumber(row['credit_total']));
    final refund = saleNumber(
      row[c.supplier ? 'refund_total' : 'payout_total'],
    );
    final actions = [
      if (c.payments('create'))
        MkButton(
          singleLine: true,
          label: c.supplier ? 'Pay' : 'Payment',
          icon: c.supplier ? MkIcons.creditCard : MkIcons.add,
          onPressed: () => context.push('$base/payments/new'),
        ),
      if (c.can('update'))
        MkButton(
          singleLine: true,
          label: 'Edit',
          icon: MkIcons.edit,
          variant: MkButtonVariant.secondary,
          onPressed: () => context.push('$base/edit'),
        ),
      if (c.can('delete'))
        MkButton(
          singleLine: true,
          label: 'Delete',
          icon: MkIcons.delete,
          variant: MkButtonVariant.dangerGhost,
          onPressed: () async {
            if (await _removeContact(context, c, row) && mounted) context.pop();
          },
        ),
    ];
    final name = row['name'].toString();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final text = theme.textTheme;
    final contactFields = {
      if (c.supplier) 'contact_person': MkIcons.customers,
      'phone': MkIcons.phone,
      if (!c.supplier) 'email': MkIcons.envelope,
      'address': MkIcons.mapPin,
    };
    final details = Wrap(
      spacing: MkSpace.md,
      runSpacing: MkSpace.xs,
      children: [
        for (final e in contactFields.entries)
          if (e.key == 'phone' || (row[e.key] ?? '') != '')
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                MkIcon(e.value, size: 15, color: colors.onSurfaceVariant),
                const SizedBox(width: MkSpace.xs),
                Flexible(
                  child: Text(
                    (row[e.key] ?? '') == ''
                        ? context.tr('No phone number')
                        : row[e.key],
                    style: text.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
      ],
    );
    final identity = Row(
      children: [
        _avatar(context, name, size: 48),
        const SizedBox(width: MkSpace.md),
        Expanded(
          child: MkStack(
            gap: MkSpace.xs,
            children: [
              Text(
                name,
                style: text.titleLarge?.copyWith(fontWeight: FontWeight.w700),
              ),
              details,
            ],
          ),
        ),
      ],
    );
    final commands = Wrap(
      spacing: MkSpace.sm,
      runSpacing: MkSpace.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: actions,
    );
    final summary = [
      (
        'Total purchases',
        ledger.purchaseTotal == null ? '\u2014' : c.money(ledger.purchaseTotal),
      ),
      (
        'Last purchase',
        ledger.lastPurchase == null
            ? context.tr('No purchases')
            : _displayDate(ledger.lastPurchase),
      ),
      ('Credit purchases', c.money(row['credit_purchase_total'])),
      ('Paid to supplier', c.money(paid)),
      ('Supplier refunds', c.money(refund)),
    ];
    final totals = [
      ('Total sales', c.money(row['total_sales'])),
      ('Total paid', c.money(paid)),
      if (refund > 0) ('Shop payouts', c.money(refund)),
    ];
    final balanceBlock = Row(
      children: [
        MkIcon(MkIcons.wallet, size: 24, color: colors.primary),
        const SizedBox(width: MkSpace.md),
        Expanded(
          child: MkStack(
            gap: 0,
            children: [
              _caption(
                context,
                balance == 0 ? 'Current balance' : c.balanceLabel(balance),
              ),
              Text(
                c.money(balance.abs()),
                style: text.titleLarge?.copyWith(
                  color: colors.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        if (balance == 0) const MkBadge('Settled', tone: MkTone.success),
      ],
    );
    final disclosure = Semantics(
      expanded: expanded,
      button: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(MkRadius.control),
        onTap: () => setState(() => expanded = !expanded),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppLayout.touchTarget),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: MkLabel(
                  'Account summary',
                  style: text.labelLarge?.copyWith(color: colors.primary),
                ),
              ),
              const SizedBox(width: MkSpace.sm),
              MkDisclosureIcon(expanded),
            ],
          ),
        ),
      ),
    );
    return LayoutBuilder(
      builder: (context, box) {
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        final wide = box.maxWidth >= 680 * scale.clamp(1.0, 1.6);
        final inline = box.maxWidth >= 560 * scale.clamp(1.0, 1.6);
        return Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.all(MkSpace.lg),
                child: MkStack(
                  gap: MkSpace.sm,
                  children: [
                    if (wide && actions.isNotEmpty)
                      Row(
                        children: [
                          Expanded(child: identity),
                          const SizedBox(width: MkSpace.lg),
                          ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth: box.maxWidth * .48,
                            ),
                            child: commands,
                          ),
                        ],
                      )
                    else
                      identity,
                    if ((row['note'] ?? '') != '')
                      Text(
                        "${context.tr('Note')}  ·  ${row['note']}",
                        style: text.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    if (!wide && actions.isNotEmpty)
                      if (box.maxWidth >= 340 &&
                          scale <= 1.15 &&
                          actions.length == 3)
                        Row(
                          children: [
                            for (final (i, action) in actions.indexed) ...[
                              if (i > 0) const SizedBox(width: MkSpace.sm),
                              Expanded(flex: i == 0 ? 13 : 10, child: action),
                            ],
                          ],
                        )
                      else
                        commands,
                  ],
                ),
              ),
              ColoredBox(
                color: MkSurfaceStyle.selectedFill(colors),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: MkSpace.lg,
                    vertical: MkSpace.sm,
                  ),
                  child: inline
                      ? Row(
                          children: [
                            Expanded(flex: 4, child: balanceBlock),
                            const SizedBox(width: MkSpace.lg),
                            Expanded(
                              flex: 6,
                              child: c.supplier
                                  ? Align(
                                      alignment: Alignment.centerRight,
                                      child: disclosure,
                                    )
                                  : metrics(totals),
                            ),
                          ],
                        )
                      : MkStack(
                          children: [
                            balanceBlock,
                            if (c.supplier) disclosure else metrics(totals),
                          ],
                        ),
                ),
              ),
              // Keep the disclosure in normal flow so its full height precedes the pinned tabs.
              if (c.supplier && expanded)
                Padding(
                  padding: const EdgeInsets.all(MkSpace.lg),
                  child: wide
                      ? metrics(summary)
                      : MkStack(
                          children: [
                            for (final value in summary)
                              MkKeyValue(value.$1, value.$2),
                          ],
                        ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget historySearch() {
    final controls = MkFilterButton(
      count: (payments && c.supplier ? ledger.paymentFilters : ledger.filters)
          .length,
      label: payments ? 'Filter payments' : 'Filter ${c.trade}',
      onPressed: filter,
    );
    return Row(
      children: [
        Expanded(
          child: payments && !c.supplier
              ? MkLabel(
                  'Payment history',
                  style: Theme.of(context).textTheme.titleSmall,
                )
              : MkSearchField(
                  key: ValueKey(payments),
                  controller: payments ? movementSearch : search,
                  label: payments
                      ? 'Search payments'
                      : c.supplier
                      ? 'Search purchases'
                      : 'Search sales (invoice no. or method)',
                  onClear: apply,
                  onSubmitted: (_) => apply(),
                  onChanged: (_) {
                    timer?.cancel();
                    timer = Timer(const Duration(milliseconds: 300), apply);
                  },
                ),
        ),
        const SizedBox(width: MkSpace.sm),
        controls,
      ],
    );
  }

  Widget resultsHeader() => MkStack(
    gap: MkSpace.sectionGap,
    children: [
      if (payments && !c.supplier) historySearch(),

      if (!payments && c.supplier && ledger.totalCost != null)
        _pair(
          _amount(
            context,
            'Matching purchases',
            '${list.total ?? list.items.length}',
          ),
          _amount(context, 'Purchase value', c.money(ledger.totalCost)),
        )
      else
        _caption(context, historySummary()),
      if (ledger.error != null)
        MkNotice(message: ledger.error!, tone: MkTone.danger),
      if (list.refreshing) const MkLoadingState(),
      const SizedBox.shrink(),
    ],
  );

  MkRecordTable get historyTable => payments
      ? const MkRecordTable(
          [
            ('Payment', 3),
            ('Date', 3),
            ('Payment method', 3),
            ('Direction', 4),
            ('Amount', 3),
          ],
          numeric: {4},
          minWidth: 728,
        )
      : MkRecordTable(
          [
            (c.supplier ? 'Purchase' : 'Sale', 4),
            ('Date', 3),
            ('Status', 3),
            ('Total', 3),
            ('Paid', 3),
            (c.supplier ? 'Balance' : 'Due', 3),
          ],
          numeric: const {3, 4, 5},
          minWidth: 728,
        );

  Widget record(TransactionRow row, bool table) {
    final enabled = payments
        ? c.payments('update') || c.payments('delete')
        : c.workspace.allowed('/${c.trade}');
    final date = _displayDate(row['purchase_date'] ?? row['created_at']);
    final time =
        RegExp(r'[T ](\d\d:\d\d)')
            .firstMatch(row['created_at'].toString())
            ?.group(1) ??
        '';
    final total = saleNumber(row[c.supplier ? 'total_cost' : 'total']),
        due = saleNumber(row['credit_amount']);
    final title = payments
        ? 'Payment #${row['id']}'
        : c.supplier
        ? row['reference_no'] ?? row['reference'] ?? 'Purchase #${row['id']}'
        : row['receipt_no'] ?? 'Sale #${row['id']}';
    final status = payments
        ? 'Recorded'
        : due <= 0
        ? 'Paid'
        : due >= total
        ? 'Unpaid'
        : c.supplier
        ? 'Partially paid'
        : 'Partial payment';
    final style = Theme.of(context).textTheme.titleSmall;
    void open() {
      if (payments) {
        paymentActions(row);
      } else {
        context.push('/${c.trade}/${row['id']}');
      }
    }

    final content = table
        ? historyTable.row(
            context,
            onTap: enabled ? open : null,
            action: enabled
                ? const MkIcon(MkIcons.chevronRight, size: 18)
                : null,
            cells: [
              MkStack(
                gap: MkSpace.xs,
                children: [
                  Text(title, style: style),
                  if ((row['note'] ?? '') != '') _caption(context, row['note']),
                ],
              ),
              MkStack(
                gap: MkSpace.xs,
                children: [
                  Text(date),
                  if (time.isNotEmpty) _caption(context, time),
                ],
              ),
              if (payments) ...[
                MkBadge(row['payment_method'] ?? 'Cash', tone: MkTone.primary),
                MkLabel(_movementLabel(row)),
                Text(c.money(row['amount']), style: style),
              ] else ...[
                MkBadge(status, tone: mkStatusTone(status)),
                Text(c.money(total)),
                Text(c.money(row['paid_amount'] ?? total - due)),
                Text(c.money(due), style: style),
              ],
            ],
          )
        : Card(
            child: InkWell(
              borderRadius: BorderRadius.circular(MkSurfaceStyle.cardRadius),
              onTap: enabled ? open : null,
              child: Padding(
                padding: const EdgeInsets.all(MkSpace.md),
                child: MkStack(
                  gap: MkSpace.sm,
                  children: [
                    if (payments && !c.supplier)
                      Row(
                        children: [
                          Expanded(
                            flex: 10,
                            child: MkStack(
                              gap: MkSpace.labelGap,
                              children: [
                                MkLabel(date, style: style),
                                if (time.isNotEmpty) _caption(context, time),
                              ],
                            ),
                          ),
                          Expanded(
                            flex: 7,
                            child: Column(
                              children: [
                                MkBadge(
                                  row['payment_method'] ?? 'Cash',
                                  tone: MkTone.primary,
                                ),
                                _caption(context, "#${row['id']}"),
                              ],
                            ),
                          ),
                          Expanded(
                            flex: 12,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  c.money(row['amount']),
                                  style: style?.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .primary,
                                  ),
                                ),
                                _caption(
                                  context,
                                  row['direction'] == 'shop_to_customer'
                                      ? 'Shop pays customer'
                                      : 'Customer pays shop',
                                  end: true,
                                ),
                              ],
                            ),
                          ),
                          if (enabled)
                            const MkIcon(MkIcons.chevronRight, size: 18),
                        ],
                      )
                    else ...[
                      Row(
                        children: [
                          Expanded(
                            child: MkStack(
                              gap: MkSpace.labelGap,
                              children: [
                                MkLabel(title, style: style),
                                _caption(
                                  context,
                                  c.supplier ? date : '$date $time',
                                ),
                                if (payments)
                                  _caption(
                                    context,
                                    row['payment_method'] ?? 'Cash',
                                  ),
                              ],
                            ),
                          ),
                          ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth: MediaQuery.sizeOf(context).width * .38,
                            ),
                            child: MkBadge(status, tone: mkStatusTone(status)),
                          ),
                          if (enabled)
                            const MkIcon(MkIcons.chevronRight, size: 18),
                        ],
                      ),
                      const Divider(height: 1),
                      if (payments)
                        metrics([
                          ('Payment amount', c.money(row['amount'])),
                          (
                            'Payment direction',
                            row['direction'] == 'supplier_to_shop'
                                ? 'Supplier refunds shop'
                                : 'Paid to supplier',
                          ),
                        ])
                      else
                        metrics([
                          ('Total amount', c.money(total)),
                          (
                            c.supplier ? 'Paid amount' : 'Paid',
                            c.money(row['paid_amount'] ?? total - due),
                          ),
                          (c.supplier ? 'Balance' : 'Due', c.money(due)),
                        ]),
                    ],
                    if ((row['note'] ?? '') != '')
                      Text(
                        row['note'],
                        style: Theme.of(context).textTheme.labelMedium,
                      ),
                  ],
                ),
              ),
            ),
          );
    return Padding(
      padding: EdgeInsets.only(bottom: table ? 0 : MkSpace.sm),
      child: payments && enabled
          ? Tooltip(message: "Actions for payment ${row['id']}", child: content)
          : content,
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      ledger,
      ledger.trades,
      ledger.movements,
      c,
      c.workspace,
    ]),
    builder: (_, _) {
      final row = ledger.profile;
      final error = ledger.error ?? ledger.trades.error;
      return MkRefreshIndicator(
        onRefresh: refresh,
        child: historyTable.layout(
          (table) => MkSearchList.builder(
            search: row == null || (payments && !c.supplier)
                ? null
                : historySearch(),
            beforeSearch: row == null
                ? null
                : KeyedSubtree(key: headerKey, child: header(row)),
            pinned: row == null || !c.payments('view')
                ? null
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      MkSectionTabs(
                        labelPadding: const EdgeInsets.symmetric(horizontal: 4),
                        labels: [tabLabel(false), tabLabel(true)],
                        initialIndex: payments ? 1 : 0,
                        onTap: (i) => switchTab(i == 1),
                      ),
                      if (c.payments('create') &&
                          saleNumber(row['balance']) != 0)
                        ValueListenableBuilder<bool>(
                          valueListenable: showPayment,
                          builder: (ctx, show, _) => !show
                              ? const SizedBox.shrink()
                              : Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: MkSpace.pageEdge,
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          c.money(
                                            saleNumber(row['balance']).abs(),
                                          ),
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleSmall,
                                        ),
                                      ),
                                      TextButton.icon(
                                        onPressed: () =>
                                            context.push('$base/payments/new'),
                                        icon: const MkIcon(MkIcons.creditCard),
                                        label: MkLabel(
                                          c.supplier
                                              ? 'Pay supplier'
                                              : 'Record payment',
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                        ),
                    ],
                  ),
            afterSearch:
                row == null ||
                    (payments && c.supplier
                            ? ledger.paymentFilters
                            : ledger.filters)
                        .isEmpty
                ? null
                : MkActiveFilters(
                    payments && c.supplier
                        ? ledger.paymentFilters
                        : ledger.filters,
                    (next) {
                      if (payments && c.supplier) {
                        ledger.paymentFilters = next;
                      } else {
                        ledger.filters = next;
                      }
                      apply();
                      if (!c.supplier && ledger.paymentsStarted) {
                        (payments ? ledger.trades : ledger.movements).reload(
                          parameters: ledger.params(!payments),
                        );
                      }
                    },
                  ),
            controller: scroll,
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(
              MkSpace.pageEdge,
              4,
              MkSpace.pageEdge,
              12,
            ),
            itemCount: row == null ? 1 : list.items.length + 2,
            itemBuilder: (context, i) {
              if (row == null) {
                return error == null
                    ? const MkLoadingState()
                    : MkStack(
                        children: [
                          MkNotice(message: error, tone: MkTone.danger),
                          MkButton(label: 'Try again', onPressed: refresh),
                        ],
                      );
              }
              if (i == 0) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    resultsHeader(),
                    if (table && list.items.isNotEmpty) historyTable.header(),
                  ],
                );
              }
              if (i <= list.items.length) {
                return record(list.items[i - 1], table);
              }
              if (list.items.isEmpty &&
                  !list.loading &&
                  !list.refreshing &&
                  list.error == null) {
                final noun = payments ? 'payments' : c.trade;
                final icon = payments ? MkIcons.payment : MkIcons.sales;
                final supplierPayments = payments && c.supplier;
                final filtered = supplierPayments
                    ? ledger.paymentSearch.isNotEmpty ||
                          ledger.paymentFilters.isNotEmpty
                    : ledger.filters.isNotEmpty ||
                          !payments && ledger.search.isNotEmpty;
                return filtered
                    ? MkEmptyState.filtered(
                        title: 'No $noun found',
                        icon: icon,
                        onClear: () {
                          if (supplierPayments) {
                            movementSearch.clear();
                            ledger.paymentFilters = {};
                          } else {
                            if (!payments) search.clear();
                            ledger.filters = {};
                          }
                          apply();
                          if (!c.supplier && ledger.paymentsStarted) {
                            (payments ? ledger.trades : ledger.movements)
                                .reload(parameters: ledger.params(!payments));
                          }
                        },
                      )
                    : MkEmptyState(
                        title: 'No $noun yet',
                        message: 'This ${c.kind}’s $noun will appear here.',
                        icon: icon,
                      );
              }
              return _footer(list);
            },
          ),
        ),
      );
    },
  );
}

String _movementLabel(Map row) => switch (row['direction']) {
  'customer_to_shop' => 'Customer payment',
  'shop_to_customer' => 'Shop payout',
  'supplier_to_shop' => 'Supplier refund',
  'shop_to_supplier' => 'Supplier payment',
  _ => 'Payment',
};
