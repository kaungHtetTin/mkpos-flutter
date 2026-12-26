part of '../transactions/transactions.dart';

Map<String, String>? _previousPeriod(Map<String, String> filters) {
  final from = DateTime.tryParse(filters['start'] ?? ''),
      end = DateTime.tryParse(filters['end'] ?? '');
  if (from == null || end == null) return null;
  final days = end.toUtc().difference(from.toUtc()).inHours / 24;
  return {
    'start': _date(
      DateTime(from.year, from.month, from.day - days.round() - 1),
    ),
    'end': _date(DateTime(from.year, from.month, from.day - 1)),
  };
}

/// The report period applies to performance only. Stock, balances and orders
/// are current snapshots, and an unavailable source must not look like zero.
class BusinessOverview extends StatefulWidget {
  const BusinessOverview(this.c, {super.key});
  final FinanceController c;
  @override
  State<BusinessOverview> createState() => _BusinessOverviewState();
}

class _BusinessOverviewState extends State<BusinessOverview> {
  FinanceController get c => widget.c;
  late final Map<String, String> filters;
  late final String scope;
  Map? summary, previous;
  int? low, pending;
  bool loading = true, partial = false;
  int request = 0;
  bool get canView =>
      scope == c.workspace.identity &&
      c.workspace.allowed('/reports/overview') &&
      c.allowed(FinanceView.reports, 'view');
  bool get products =>
      c.workspace.allowed('/products') && c.inventory.can('products.view');
  bool get orders => c.workspace.allowed('/shop/orders');
  @override
  void initState() {
    super.initState();
    scope = c.workspace.identity;
    final feed = c.feed(FinanceView.reports);
    filters = Map.of(feed.filters);
    if (feed.summary.isNotEmpty && feed.list.error == null) {
      summary = feed.summary;
    }
    _load(initial: true);
  }

  Future<void> _load({bool initial = false}) async {
    if (!canView) return;
    final ticket = ++request;
    if (!initial) {
      setState(() => loading = true);
      await c.workspace.refresh();
      if (!mounted || ticket != request || !canView) return;
    }
    final prior = _previousPeriod(filters);
    Future<Map?> read(String path) async {
      try {
        final result = await c.read(FinanceView.reports, path);
        return result is Map ? result : null;
      } catch (_) {
        return null;
      }
    }

    final query = filters['preset'] == 'all'
        ? {'all_time': 'true'}
        : {
            for (final e in filters.entries)
              if (e.key == 'start' || e.key == 'end') e.key: e.value,
          };
    final data = await Future.wait<Map?>([
      if (initial && summary != null)
        Future.value(summary)
      else
        read('/reports/summary?${Uri(queryParameters: query).query}'),
      if (prior != null)
        read('/reports/summary?${Uri(queryParameters: prior).query}')
      else
        Future.value(null),
      if (products) read('/products/summary') else Future.value(null),
      if (orders)
        read('/shop-admin/orders?status=pending&limit=1&offset=0')
      else
        Future.value(null),
    ]);
    if (!mounted || ticket != request || !canView) return;
    setState(() {
      summary = data[0];
      previous = data[1];
      low = int.tryParse("${data[2]?['low_stock']}");
      pending = int.tryParse("${data[3]?['total']}");
      partial =
          (prior != null && previous == null) ||
          (products && low == null) ||
          (orders && pending == null);
      loading = false;
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: c,
    builder: (context, _) {
      if (!canView) return const SizedBox.shrink();
      final accounts = summary?['current_accounts'];
      final prior = _previousPeriod(filters);
      String money(Object? value) => value == null ? '—' : c.money(value);
      final hints = <Widget>[
        if (products)
          MkMetricCard(
            label: 'Low stock items',
            value: low?.toString() ?? '—',
            icon: const MkIcon(MkIcons.product),
            tone: (low ?? 0) > 0 ? MkTone.warning : MkTone.neutral,
          ),
        if (orders)
          MkMetricCard(
            label: 'Pending orders',
            value: pending?.toString() ?? '—',
            icon: const MkIcon(MkIcons.shoppingBag),
            tone: (pending ?? 0) > 0 ? MkTone.warning : MkTone.neutral,
          ),
      ];
      return MkPageBody(
        onRefresh: _load,

        child: MkStack(
          children: [
            if (loading) const MkLoadingState(),
            if (!loading && (partial || summary == null)) ...[
              const MkNotice(
                message: 'Some figures are unavailable.',
                tone: MkTone.warning,
              ),
              MkButton(
                label: 'Try again',
                variant: MkButtonVariant.secondary,
                onPressed: _load,
              ),
            ],
            if (summary != null)
              MkSectionGrid(
                minWidth: 340,
                children: [
                  MkMetricCard(
                    label: 'Sales',
                    value: money(summary!['sales_total']),
                    hint: _financePeriod(filters),
                    amount: true,
                    tone: MkTone.primary,
                    icon: const MkIcon(MkIcons.sales),
                  ),
                  MkMetricPair(
                    MkMetricCard(
                      label: 'Expenses',
                      value: money(summary!['expense_total']),
                      amount: true,
                      icon: const MkIcon(MkIcons.wallet),
                    ),
                    MkMetricCard(
                      label: 'Net profit estimate',
                      value: money(summary!['profit_estimate']),
                      tone: saleNumber(summary!['profit_estimate']) < 0
                          ? MkTone.danger
                          : MkTone.neutral,
                      amount: true,
                      icon: const MkIcon(MkIcons.chartLineUp),
                    ),
                  ),
                ],
              ),
            if (hints.isNotEmpty || accounts is Map) ...[
              MkLabel(
                'Current status',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              if (hints.length == 2)
                MkMetricPair(hints.first, hints.last)
              else
                ...hints,
              if (accounts is Map)
                MkPanel(
                  child: MkStack(
                    children: [
                      MkKeyValue(
                        'Customers owe shop',
                        money(accounts['receivable_total']),
                      ),
                      MkKeyValue(
                        'Shop owes suppliers',
                        money(accounts['supplier_payable_total']),
                      ),
                      MkKeyValue(
                        'Shop owes customers',
                        money(accounts['payable_total']),
                      ),
                      MkKeyValue(
                        'Supplier credit',
                        money(accounts['supplier_credit_total']),
                      ),
                    ],
                  ),
                ),
            ],
            if (previous != null && summary != null && prior != null)
              MkPanel(
                title: 'Previous period',
                subtitle: _financePeriod(prior),
                child: MkStack(
                  children: [
                    for (final e in const {
                      'sales_total': 'Sales',
                      'expense_total': 'Expenses',
                      'profit_estimate': 'Net profit estimate',
                    }.entries)
                      if (summary![e.key] != null &&
                          previous![e.key] != null) ...[
                        MkKeyValue(e.value, money(previous![e.key])),
                        MkMetricDelta(
                          current: saleNumber(summary![e.key]),
                          previous: saleNumber(previous![e.key]),
                          change: c.money(
                            saleNumber(summary![e.key]) -
                                saleNumber(previous![e.key]),
                          ),
                          expense: e.key == 'expense_total',
                        ),
                        if (e.key != 'profit_estimate')
                          const Divider(height: 1),
                      ],
                  ],
                ),
              ),
          ],
        ),
      );
    },
  );
}
