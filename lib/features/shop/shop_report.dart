part of 'orders.dart';

const _mainMetrics = [
  (
    'sales',
    'Completed sales',
    'Completed, non-voided orders placed in this period, including delivery fees.',
  ),
  (
    'completed_orders',
    'Completed orders',
    'Completed, non-voided orders placed in this period.',
  ),
  (
    'refunded',
    'Refunded order value',
    'Current refunded status of orders placed in this period; not refund transaction dates.',
  ),
  (
    'completion_rate',
    'Completion rate',
    'Completed, non-voided orders divided by all orders placed in this period.',
  ),
];
const _sections = {
  'buyers': ('Buyers', MkIcons.customers),
  'outcomes': ('Order outcomes', MkIcons.document),
  'origins': ('Order origins', MkIcons.translate),
  'segments': ('Customer segments', MkIcons.customers),
  'payments': ('Payment status', MkIcons.creditCard),
  'fulfillment': ('Fulfillment', MkIcons.product),
};
String _reportDate(dynamic raw, {bool short = false}) {
  final d = DateTime.tryParse(raw?.toString() ?? '');
  if (d == null) return raw?.toString() ?? '';
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return [d.day, months[d.month - 1], if (!short) d.year].join(' ');
}

class ShopReportPage extends StatefulWidget {
  final ShopInsights model;
  const ShopReportPage(this.model, {super.key});
  @override
  State<ShopReportPage> createState() => _ReportState();
}

class _ReportState extends State<ShopReportPage> {
  ShopInsights get m => widget.model;
  ShopOrdersController get c => m.orders;
  String t(String v) => _t(c, v);
  OrderData get data => m.report!;
  OrderData get summary => data['summary'];
  OrderData get previous => data['previous'] ?? {};
  String get currency => data['currency'];
  String money(dynamic v) => '${reportNumber(v)} $currency';
  String period({bool prior = false}) =>
      "${_reportDate(data[prior ? 'previous_from' : 'date_from'])} – ${_reportDate(data[prior ? 'previous_to' : 'date_to'])}";
  bool table = false, all = false;
  final anchors = {
    for (final key in [..._sections.keys, 'follow_up']) key: GlobalKey(),
  };
  ColorScheme get colors => Theme.of(context).colorScheme;
  @override
  void initState() {
    super.initState();
    if (!m.loading) {
      if (m.report == null && m.error == null) {
        m.load();
      } else {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && !m.loading) m.load();
        });
      }
    }
  }

  void jump(String section) {
    final target = anchors[section]?.currentContext;
    if (target != null) {
      Scrollable.ensureVisible(
        target,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    }
  }

  Future<void> filters() async {
    final epoch = c.epoch;
    final draft = await _orderFilters(context, c, null, m);
    if (mounted && epoch == c.epoch && draft != null) await m.load(draft);
  }

  Widget toolbar() {
    final ready = m.report != null;
    final periodField = Semantics(
      label: t('Date range'),
      button: true,
      child: InkWell(
        key: const ValueKey('report-period'),
        onTap: ready ? filters : null,
        child: InputDecorator(
          decoration: const InputDecoration(
            constraints: BoxConstraints(minHeight: AppLayout.touchTarget),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 28),
            child: Row(
              children: [
                MkIcon(MkIcons.calendarBlank, size: 15, color: colors.primary),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    ready ? period() : t('Date range'),
                    style: const TextStyle(
                      fontSize: 11,
                      height: 1.4,
                      letterSpacing: 0,
                    ),
                  ),
                ),
                const MkIcon(MkIcons.expand, size: 15),
              ],
            ),
          ),
        ),
      ),
    );
    final select = Semantics(
      label: t('Report currency'),
      child: DropdownButtonFormField<String>(
        key: m.error != null
            ? const ValueKey('report-currency-stale')
            : ValueKey('report-currency-${m.period['currency']}'),
        icon: const MkIcon(MkIcons.expand, size: 16),
        isExpanded: true,
        initialValue: ready ? currency : null,
        hint: Text(t('Currency')),
        decoration: const InputDecoration(
          constraints: BoxConstraints(minHeight: AppLayout.touchTarget),
        ),
        items: [
          for (final code in m.currencies)
            DropdownMenuItem(
              value: code,
              child: Text(
                code,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13),
              ),
            ),
        ],
        onChanged: !ready
            ? null
            : (v) {
                if (v != null && v != currency) {
                  m.load({...m.period, 'currency': v});
                }
              },
      ),
    );
    final filter = MkFilterButton(
      label: t('Report filters'),
      count: m.original != null && !mapEquals(m.original, m.period) ? 1 : 0,
      onPressed: filters,
    );
    return LayoutBuilder(
      builder: (context, box) {
        final narrow =
            box.maxWidth < 360 ||
            MediaQuery.textScalerOf(context).scale(12) > 16;
        final selectRow = Row(
          children: [
            Expanded(child: select),
            const SizedBox(width: 7),
            if (ready) filter,
          ],
        );
        if (narrow) return MkStack(children: [periodField, selectRow]);
        return Row(
          children: [
            Expanded(flex: 14, child: periodField),
            const SizedBox(width: 7),
            Expanded(flex: 10, child: selectRow),
          ],
        );
      },
    );
  }

  String value(String key, OrderData values) => key.endsWith('_rate')
      ? '${reportNumber(values[key])}%'
      : key == 'completed_orders'
      ? reportNumber(values[key])
      : money(values[key]);
  String comparison(
    dynamic value,
    dynamic baseline, {
    bool rate = false,
    bool short = false,
  }) {
    final delta = reportChange(value, baseline, rate: rate);
    if (delta == null) {
      return t(saleNumber(value) == 0 ? 'No change' : 'No previous baseline');
    }
    final number = "${delta > 0 ? '+' : ''}${reportNumber(delta)}";
    if (short) return "$number${rate ? ' pp' : '%'}";
    return "$number${rate ? ' ${t('percentage points')}' : '%'} ${t('vs previous period')}";
  }

  Widget metric(String key, String label, [String? info]) {
    final rate = key.endsWith('_rate');
    final delta = reportChange(summary[key], previous[key], rate: rate);
    final neutral = delta == null || delta == 0;
    final positive = !neutral && (key == 'refunded' ? delta < 0 : delta > 0);
    final tone = neutral
        ? colors.onSurfaceVariant
        : positive
        ? colors.primary
        : colors.error;
    final text = comparison(summary[key], previous[key], rate: rate);

    final hero = key == 'sales';
    final compact = MediaQuery.sizeOf(context).width < 420;
    final icon = switch (key) {
      'sales' => MkIcons.chartLineUp,
      'completed_orders' => MkIcons.checkCircle,
      'refunded' => MkIcons.wallet,
      _ => MkIcons.percent,
    };
    final accent = hero ? Colors.white : tone;
    final card = MkStack(
      gap: 6,
      children: [
        Row(
          children: [
            if (info != null && !compact) ...[
              MkIcon(
                icon,
                size: 18,
                color: hero ? Colors.white : colors.primary,
              ),
              const SizedBox(width: 7),
            ],
            Expanded(
              child: Text(
                t(label),
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                  color: hero ? Colors.white : colors.onSurfaceVariant,
                ),
              ),
            ),
            if (info != null)
              IconButton(
                tooltip: '${t('About')} ${t(label)}',
                onPressed: () {
                  final content = [
                    t(info),
                    text,
                    "${t('Previous value:')} ${value(key, previous)}",
                    "${t('Compared with')} ${period(prior: true)}",
                  ];
                  showMkSheet<void>(
                    context,
                    title: t(label),
                    child: Builder(
                      builder: (sheet) => MkStack(
                        children: [
                          for (final s in content) Text(s),
                          MkButton(
                            label: t('Done'),
                            onPressed: () => Navigator.pop(sheet),
                          ),
                        ],
                      ),
                    ),
                  );
                },

                icon: MkIcon(
                  MkIcons.info,
                  size: 18,
                  color: hero ? Colors.white : colors.onSurfaceVariant,
                ),
              ),
          ],
        ),
        Text(
          value(key, summary),
          style: TextStyle(
            fontSize: compact
                ? 16
                : info == null
                ? 18
                : 21,
            fontWeight: FontWeight.bold,
            color: hero ? Colors.white : colors.onSurface,
            fontFeatures: const [ui.FontFeature.tabularFigures()],
          ),
        ),
        if (info == null)
          _small(context, text)
        else
          Align(
            alignment: Alignment.centerLeft,
            child: Container(
              decoration: BoxDecoration(
                color: hero
                    ? Colors.white.withValues(alpha: .14)
                    : tone.withValues(alpha: .09),
                borderRadius: BorderRadius.circular(8),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!neutral) ...[
                    MkIcon(
                      delta > 0 ? MkIcons.arrowUpRight : MkIcons.arrowDownRight,
                      color: accent,
                      size: 14,
                    ),
                    const SizedBox(width: 3),
                  ],
                  Flexible(
                    child: Text(
                      comparison(
                        summary[key],
                        previous[key],
                        rate: rate,
                        short: true,
                      ),
                      style: TextStyle(
                        color: accent,
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
    const padding = EdgeInsets.fromLTRB(14, 4, 10, 14);
    return hero
        ? MkHighlightPanel(
            child: Padding(padding: padding, child: card),
          )
        : MkPanel(
            padding: info == null ? const EdgeInsets.all(14) : padding,
            child: card,
          );
  }

  Widget tiles(
    List<Widget> items, {
    required double minimum,
    required int maxColumns,
  }) => LayoutBuilder(
    builder: (context, box) {
      const gap = MkSpace.md;
      final scale = (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(
        1.0,
        1.6,
      );
      final available = ((box.maxWidth + gap) / (minimum * scale + gap))
          .floor()
          .clamp(1, maxColumns);
      final columns = available == 3 && items.length == 4 ? 2 : available;
      if (columns == 1) return MkStack(gap: gap, children: items);
      return MkStack(
        gap: gap,
        children: [
          for (int i = 0; i < items.length; i += columns)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (
                    int j = i;
                    j < math.min(i + columns, items.length);
                    j++
                  ) ...[
                    if (j != i) const SizedBox(width: gap),
                    Expanded(child: items[j]),
                  ],
                ],
              ),
            ),
        ],
      );
    },
  );

  Widget heading(String label, String action, VoidCallback callback) => Row(
    children: [
      Expanded(child: Text(t(label), style: _strong)),
      Flexible(
        child: Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            style: TextButton.styleFrom(
              tapTargetSize: MaterialTapTargetSize.padded,
            ),
            onPressed: callback,
            child: Text(
              t(action),
              textAlign: TextAlign.end,
              style: const TextStyle(fontSize: 12),
            ),
          ),
        ),
      ),
    ],
  );
  Widget empty() => _small(context, t('No data for this period.'));
  Widget products() {
    final items = orderRows(data['top_products']);
    final total = items.fold<double>(0, (v, r) => v + saleNumber(r['sales']));
    return MkPanel(
      child: MkStack(
        children: [
          if (items.length > 3)
            heading(
              'Top products',
              all ? 'Show fewer' : 'View all',
              () => setState(() => all = !all),
            )
          else
            Text(t('Top products'), style: _strong),
          if (items.isEmpty)
            _shopEmpty(
              t,
              MkIcons.product,
              'No products sold',
              'Sales by product will appear here.',
            ),
          for (final (i, r) in items.take(all ? items.length : 3).indexed) ...[
            if (i > 0) const Divider(height: 1),
            Row(
              children: [
                CircleAvatar(
                  radius: 15,
                  backgroundColor: colors.primaryContainer,
                  foregroundColor: colors.onPrimaryContainer,
                  child: Text(
                    '${i + 1}',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        r['name'] ?? '',
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                        ),
                      ),
                      _small(
                        context,
                        "${reportNumber(r['quantity'])} ${r['unit_name'] ?? ''}",
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        money(r['sales']),
                        textAlign: TextAlign.end,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                      _small(
                        context,
                        "${reportNumber(total == 0 ? 0 : saleNumber(r['sales']) / total * 100)}%",
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (total > 0)
              Padding(
                padding: const EdgeInsets.only(left: 38, top: 6, bottom: 12),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: (saleNumber(r['sales']) / total)
                        .clamp(0.0, 1.0)
                        .toDouble(),
                    minHeight: 5,
                    color: colors.primary,
                    backgroundColor: colors.primaryContainer,
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  List<(String, String, String?)> breakdownRows(String key, bool compact) {
    if (key == 'payments') {
      return [
        (t('Paid order value'), money(summary['paid_order_value']), null),
        (t('Refunds pending'), money(summary['refund_pending']), null),
        (t('Refunded order value'), money(summary['refunded']), null),
        if (!compact)
          (t('Prepaid awaiting fulfillment'), money(data['prepaid']), null),
      ];
    }
    if (key == 'buyers' && compact) {
      return [
        (t('New buyers'), reportNumber(summary['new_buyers']), null),
        (
          t('Returning buyers'),
          reportNumber(summary['returning_buyers']),
          null,
        ),
      ];
    }
    final field = ['buyers', 'segments'].contains(key) ? 'buyers' : 'orders';
    return [
      for (final r in orderRows(data[key]))
        (
          t((r['name'] ?? r['status'] ?? '').toString().replaceAll('_', ' ')),
          reportNumber(r[field]),
          compact
              ? null
              : key == 'segments'
              ? "${t('Historical spend:')} ${money(r['spend'])}"
              : key == 'buyers'
              ? comparison(
                  r['buyers'],
                  previous[r['name'] == 'New buyers'
                      ? 'new_buyers'
                      : 'returning_buyers'],
                )
              : null,
        ),
    ];
  }

  Widget breakdown(String key, {bool compact = false}) {
    final (label, icon) = _sections[key]!;
    final title = t(
      key == 'buyers' && !compact ? 'New and returning buyers' : label,
    );
    final rows = breakdownRows(key, compact);
    final count = "${reportNumber(summary['orders'])} ${t('orders')}";
    final subtitle = compact
        ? (key == 'buyers'
              ? "${reportNumber(saleNumber(summary['new_buyers']) + saleNumber(summary['returning_buyers']))} ${t('buyers')}"
              : null)
        : switch (key) {
            'buyers' || 'segments' => null,
            'payments' => '${t('For')} $count',
            _ => count,
          };
    final dots = [
      colors.primary,
      colors.primary.withValues(alpha: .5),
      colors.outline,
      MkTokens.of(context).warning.foreground,
      colors.secondary,
    ];
    return MkPanel(
      key: compact ? null : anchors[key],
      padding: EdgeInsets.all(compact ? 10 : 12),
      child: MkStack(
        gap: compact ? 5 : 9,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (compact)
                MkIcon(icon, size: 18, color: colors.primary)
              else
                _tileIcon(context, key == 'origins' ? MkIcons.shop : icon),
              const SizedBox(width: 6),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: compact
                          ? const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            )
                          : _strong,
                    ),
                    if (subtitle != null) _small(context, subtitle),
                  ],
                ),
              ),
              if (compact)
                IconButton(
                  key: ValueKey('report-details-$key'),
                  tooltip: "${t('View details')} - $title",
                  onPressed: () => jump(key),
                  icon: MkIcon(
                    MkIcons.chevronRight,
                    size: 17,
                    color: colors.primary,
                  ),
                ),
            ],
          ),
          if (rows.isEmpty) empty(),
          for (final (i, row) in rows.indexed) ...[
            if (i > 0) const Divider(height: 1),
            Row(
              children: [
                MkIcon(
                  MkIcons.dot,
                  size: compact ? 5 : 7,
                  color: dots[i % dots.length],
                ),
                const SizedBox(width: 5),
                Expanded(
                  flex: compact ? 1 : 2,
                  child: Text(
                    row.$1,
                    style: TextStyle(fontSize: compact ? 11 : 12),
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    row.$2,
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      fontSize: compact ? 11 : 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            if (row.$3 != null) _small(context, row.$3!),
          ],
          if (!compact && key == 'payments')
            _small(
              context,
              t(
                'Payment values describe current payment status of orders placed in this period, separately from completed sales.',
              ),
            ),
          if (!compact && key == 'segments')
            _small(
              context,
              "${t('History through')} ${data['date_to']}. ${t('Loyal: 3+ purchases. Repeat: 2. Inactive repeat: 2+ purchases, none in the last 60 days.')}",
            ),
        ],
      ),
    );
  }

  Widget followUp(List<OrderData> list) => MkPanel(
    key: anchors['follow_up'],
    child: MkStack(
      children: [
        Row(
          children: [
            _tileIcon(context, MkIcons.chat),
            const SizedBox(width: 8),
            Expanded(
              child: Text(t('Customers to reconnect with'), style: _strong),
            ),
          ],
        ),
        _small(
          context,
          t('Up to 10 inactive repeat buyers, ranked by historical spending.'),
        ),
        if (list.isEmpty)
          _shopEmpty(
            t,
            MkIcons.customers,
            'No inactive repeat buyers for this period.',
            'Try another date range or currency.',
          ),
        for (final r in list) ...[
          const Divider(height: 1),
          InkWell(
            onTap: r['customer_key'] == null
                ? null
                : () => context.push(buyerPath(r['customer_key'])),
            child: Row(
              children: [
                _avatar(context, {'customer_name': r['name']}, 16),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(r['name'] ?? t('Guest customer'), style: _strong),
                      _small(
                        context,
                        "${r['purchases']} ${t('purchases')} / ${money(r['spend'])}",
                      ),
                      _small(
                        context,
                        "${t('Last purchase')} · ${c.date(r['last_purchase'])}",
                      ),
                    ],
                  ),
                ),
                const MkIcon(MkIcons.chevronRight, size: 18),
              ],
            ),
          ),
        ],
      ],
    ),
  );
  Widget content() {
    final buyers = orderRows(data['follow_up']);
    return MkStack(
      gap: MkSpace.sectionGap,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 4,
          children: [
            Text(t('Overview'), style: Theme.of(context).textTheme.titleMedium),
            _small(context, "${t('Compared with')} ${period(prior: true)}"),
          ],
        ),
        tiles(
          [
            for (final (key, title, info) in _mainMetrics)
              metric(key, title, info),
          ],
          minimum: 160,
          maxColumns: 4,
        ),
        if (saleNumber(summary['orders']) == 0)
          _shopEmpty(
            t,
            MkIcons.reports,
            'No orders in this period',
            'Try another date range or currency.',
            action: MkButton(
              label: t('Report filters'),
              variant: MkButtonVariant.secondary,
              onPressed: filters,
            ),
          ),
        MkSectionGrid(
          minWidth: table || all ? AppLayout.maxContent : 360,
          children: [
            _ShopTrend(c, data, table, () => setState(() => table = !table)),
            if (saleNumber(summary['orders']) != 0) products(),
          ],
        ),
        tiles(
          [for (final key in _sections.keys) breakdown(key, compact: true)],
          minimum: 245,
          maxColumns: 3,
        ),
        MkPanel(
          padding: EdgeInsets.zero,
          child: InkWell(
            onTap: () => jump('follow_up'),
            child: Padding(
              padding: const EdgeInsets.all(MkSpace.md),
              child: Row(
                children: [
                  MkIcon(MkIcons.customers, color: colors.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(t('Customer follow-up'), style: _strong),
                        _small(
                          context,
                          "${buyers.length} ${t('inactive repeat buyers')}",
                        ),
                      ],
                    ),
                  ),
                  const MkIcon(MkIcons.chevronRight),
                ],
              ),
            ),
          ),
        ),
        tiles(
          [
            metric('average_order_value', 'Average order value'),
            metric('cancellation_rate', 'Cancellation rate'),
            metric('repeat_purchase_rate', 'Repeat purchase rate'),
          ],
          minimum: 220,
          maxColumns: 3,
        ),
        _small(
          context,
          t(
            'Sales use completed, non-voided orders placed in the selected period and include delivery fees. Product sales exclude delivery fees.',
          ),
        ),
        Row(
          children: [
            const MkIcon(MkIcons.calendarDots, size: 16),
            const SizedBox(width: 6),
            Expanded(
              child: _small(
                context,
                "${period()} / $currency / ${reportNumber(summary['orders'])} ${t('orders')}",
              ),
            ),
          ],
        ),
        Text(t('Breakdowns'), style: Theme.of(context).textTheme.titleMedium),
        MkSectionGrid(
          minWidth: 395,
          children: [
            for (final key in [
              'outcomes',
              'origins',
              'buyers',
              'fulfillment',
              'payments',
              'segments',
            ])
              breakdown(key),
          ],
        ),
        followUp(buyers),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([m, c.w.auth, c.w.assistantShortcut]),
    builder: (context, _) => MkPageBody(
      refreshApp: c.w.refresh,
      onRefresh: m.load,
      child: MkStack(
        gap: MkSpace.sectionGap,
        children: [
          MkToolbarItem(child: toolbar()),
          if (m.error != null && m.report == null && !m.loading)
            MkEmptyState.failure(
              title: t('Unable to load results'),
              message: m.error!,
              retryLabel: t('Retry report'),
              onRetry: () => m.load(),
            )
          else if (m.error != null && m.report != null) ...[
            MkNotice(message: m.error!, tone: MkTone.danger),
            Text(t('Showing the last loaded report.')),
            MkButton(
              label: t('Retry report'),
              onPressed: m.loading ? null : () => m.load(),
            ),
          ],
          if (m.loading) const MkLoadingState(),
          if (m.report != null)
            LayoutBuilder(
              builder: (context, box) {
                final shortcut = c.w.assistantShortcut;
                final reserve =
                    box.maxWidth >= 780 &&
                    shortcut.placement == AssistantPlacement.floating &&
                    c.w.allowed('/assistant');
                final gap = reserve ? 40.0 : 0.0;
                return Padding(
                  padding: EdgeInsets.only(
                    left: shortcut.right ? 0 : gap,
                    right: shortcut.right ? gap : 0,
                  ),
                  child: content(),
                );
              },
            ),
        ],
      ),
    ),
  );
}
