part of 'orders.dart';

Widget buyerHeader(ShopCustomersController buyers, List<String> parts) =>
    ListenableBuilder(
      listenable: Listenable.merge([buyers, buyers.orders.w.auth]),
      builder: (context, _) {
        final row = parts.length > 2 ? buyers.lookup(parts[2])?.customer : null;
        final title = switch (parts.last) {
          'customers' => 'Shop customers',
          'block' =>
            row?['blocked'] == true ? 'Unblock customer' : 'Block customer',
          'credit' => 'Link credit contact',
          _ => row == null ? 'Customer details' : orderBuyer(row),
        };
        return Text(
          row != null && (parts.length == 3 || parts.contains('chat'))
              ? title
              : _t(buyers.orders, title),
        );
      },
    );

Future<void> _openBuyerChat(BuildContext context, BuyerProfile p) async {
  final route = ModalRoute.of(context);
  try {
    final id = await p.chat();
    if (context.mounted &&
        route?.isCurrent == true &&
        id != null &&
        p.canChat) {
      context.push('${buyerPath(p.key)}/chat/$id');
    }
  } catch (e) {
    if (context.mounted && p.active) {
      showMkSnackBar(context, e.toString(), tone: MkTone.danger);
    }
  }
}

class BuyerToolbar extends StatefulWidget {
  final ShopCustomersController buyers;
  final String? customerKey;
  const BuyerToolbar(this.buyers, this.customerKey, {super.key});
  @override
  State<BuyerToolbar> createState() => _BuyerToolbarState();
}

class _BuyerToolbarState extends State<BuyerToolbar> {
  bool exporting = false;
  Future<void> export(BuyerResults data) async {
    if (exporting) return;
    final epoch = data.orders.epoch;
    setState(() => exporting = true);
    try {
      final message = await saveOrders(data.orders, buyers: data);
      if (mounted && epoch == data.orders.epoch && message != null) {
        showMkSnackBar(context, message);
      }
    } catch (e) {
      if (mounted && epoch == data.orders.epoch) {
        showMkSnackBar(
          context,
          e is ApiException ? e.message : 'Unable to export CSV.',
          tone: MkTone.danger,
        );
      }
    } finally {
      if (mounted) setState(() => exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.buyers, widget.buyers.orders.w]),
    builder: (context, _) {
      final p = widget.buyers.lookup(widget.customerKey),
          c = widget.buyers.orders;
      final directory = widget.customerKey == null;
      final data = directory ? widget.buyers.directory : p?.history;
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!directory &&
              p != null &&
              p.canChat &&
              MediaQuery.sizeOf(context).width >= 400)
            IconButton(
              tooltip: _t(c, 'Chat'),
              onPressed: !p.openingChat
                  ? () => _openBuyerChat(context, p)
                  : null,
              icon: const MkNavigationIcon(MkNavGlyph.send),
            ),
          IconButton(
            tooltip: _t(
              c,
              directory ? 'Export customers' : 'Export order history',
            ),
            onPressed:
                exporting || data == null || !directory && p?.customer == null
                ? null
                : () => export(data),
            icon: exporting
                ? const MkSpinner()
                : const MkNavigationIcon(MkNavGlyph.export),
          ),
        ],
      );
    },
  );
}

class ShopCustomersPage extends StatelessWidget {
  final ShopCustomersController buyers;
  const ShopCustomersPage(this.buyers, {super.key});
  @override
  Widget build(BuildContext context) => _BuyerList(buyers.directory);
}

class _BuyerList extends StatefulWidget {
  final BuyerResults data;
  final BuyerProfile? profile;
  const _BuyerList(this.data, {this.profile, super.key});
  @override
  State<_BuyerList> createState() => _BuyerListState();
}

class _BuyerListState extends State<_BuyerList> {
  BuyerResults get data => widget.data;
  ShopOrdersController get c => data.orders;
  bool get directory => widget.profile == null;
  late final search = TextEditingController(text: data.search);
  final scroll = ScrollController();

  Timer? timer;
  String t(String s) => _t(c, s);
  @override
  void initState() {
    super.initState();
    if (directory) data.refresh();
  }

  @override
  void dispose() {
    timer?.cancel();
    search.dispose();
    scroll.dispose();
    super.dispose();
  }

  void changed(String value) {
    timer?.cancel();
    if (value.trim() == data.search) return;
    if (value.trim().isEmpty) {
      apply();
      return;
    }
    timer = Timer(const Duration(milliseconds: 300), apply);
  }

  void apply([Map<String, String>? draft]) {
    if (!mounted || !c.enabled) return;
    timer?.cancel();
    if (draft != null) data.filters = draft;
    data.search = search.text.trim();
    if (directory && scroll.hasClients) scroll.jumpTo(0);
    data.reload();
  }

  Future<void> filter() async {
    FocusScope.of(context).unfocus();
    final epoch = c.epoch;
    final result = await _orderFilters(context, c, data);
    if (mounted && epoch == c.epoch && result != null) apply(result);
  }

  Widget get searchBar => Row(
    children: [
      Expanded(
        child: MkSearchField(
          label: t(directory ? 'Search customers' : 'Search orders'),
          controller: search,
          onChanged: changed,
          onClear: () => changed(''),
          onSubmitted: (_) => apply(),
          clearLabel: t(
            directory ? 'Clear customer search' : 'Clear order search',
          ),
        ),
      ),
      const SizedBox(width: MkSpace.sm),
      MkFilterButton(count: data.count, label: t('Filters'), onPressed: filter),
    ],
  );
  Future<void> openOrder(OrderData order) async {
    FocusScope.of(context).unfocus();
    final previous = c.detail, epoch = c.epoch;
    await context.push('/shop/orders/${order['id']}');
    if (mounted && epoch == c.epoch && previous != null) {
      c.restoreDetail(previous);
    }
  }

  Widget footer(PagedController list) {
    final filtered = data.search.isNotEmpty || data.count > 0;
    return _shopListFooter(
      context,
      list,
      t,
      _shopEmpty(
        t,
        directory ? MkIcons.customers : MkIcons.shoppingBag,
        directory
            ? (filtered ? 'No customers found' : 'No customers yet')
            : (filtered ? 'No matching orders.' : 'No orders yet'),
        directory
            ? 'Online customers will appear here.'
            : 'Orders from this customer will appear here.',
        clear: filtered
            ? () {
                search.clear();
                apply(Map.of(data.defaults));
              }
            : null,
      ),
      directory ? 'Retry customers' : 'Retry history',
    );
  }

  static const _table = MkRecordTable(
    [('Customer', 4), ('Phone', 3), ('Email', 4), ('Orders', 2), ('Total', 3)],
    actions: false,
    numeric: {3, 4},
    minWidth: AppLayout.tablet + 2 * MkSpace.pageEdge,
  );
  static const _history = MkRecordTable(
    [
      ('Order', 4),
      ('Date', 3),
      ('Order status', 3),
      ('Payment status', 3),
      ('Total', 3),
    ],
    numeric: {4},
    actions: false,
    minWidth: AppLayout.tablet + 2 * MkSpace.pageEdge,
  );
  @override
  Widget build(BuildContext context) => _table.layout(_buyers);
  Widget _buyers(bool table) => ListenableBuilder(
    listenable: Listenable.merge([data.list, c.w.auth]),
    builder: (context, _) {
      final list = data.list, profile = widget.profile;
      final count = list.total ?? list.items.length;
      return MkRefreshIndicator(
        onRefresh: () async {
          await Future.wait([
            c.w.refresh(),
            profile?.refresh() ?? data.refresh(),
          ]);
        },
        child: MkSearchList.separated(
          afterSearch: data.count > 0
              ? MkActiveFilters(data.filters, apply, defaults: data.defaults)
              : null,
          search: searchBar,
          beforeSearch: profile == null ? null : _BuyerSummary(profile),
          controller: scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(
            MkSpace.pageEdge,
            0,
            MkSpace.pageEdge,
            12,
          ),
          itemCount: list.items.length + 2,
          separatorBuilder: (_, _) => table
              ? const SizedBox.shrink()
              : const SizedBox(height: MkSpace.listGap),
          itemBuilder: (context, i) {
            if (i == 0) {
              final showCount = list.total != null || list.items.isNotEmpty;
              if (profile == null) {
                if (table && list.items.isNotEmpty) {
                  return MkStack(
                    children: [
                      _small(
                        context,
                        "$count ${t(count == 1 ? 'customer' : 'customers')}",
                      ),
                      _table.header(),
                    ],
                  );
                }
                return showCount
                    ? _small(
                        context,
                        '$count ${t(count == 1 ? 'customer' : 'customers')}',
                      )
                    : const SizedBox.shrink();
              }
              return MkStack(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: MkSpace.sm),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            t('Order history'),
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                        ),
                        if (showCount)
                          _small(
                            context,
                            "$count ${t(count == 1 ? 'order' : 'orders')}",
                          ),
                      ],
                    ),
                  ),
                  if (table && list.items.isNotEmpty) _history.header(),
                ],
              );
            }
            if (i > list.items.length) return footer(list);
            final r = list.items[i - 1];
            if (directory) {
              if (table) {
                return _table.row(
                  context,
                  onTap: () => context.push(buyerPath(r['customer_key'])),
                  cells: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(orderBuyer(r), style: MkTypography.listItemTitle),
                        const SizedBox(height: MkSpace.xs),
                        _buyerBadge(c, r),
                      ],
                    ),
                    Text((r['phone'] ?? '').toString()),
                    Text((r['email'] ?? '').toString()),
                    Text('${r['purchase_count'] ?? 0}'),
                    Column(
                      children: [
                        for (final amount in orderRows(r['spending']))
                          Text(
                            orderMoney(amount, amount['completed_spend'] ?? 0),
                          ),
                      ],
                    ),
                  ],
                );
              }
              return _BuyerCard(c, r, key: ValueKey(r['customer_key']));
            }
            if (table) {
              return _history.row(
                context,
                onTap: () => openOrder(r),
                cells: [
                  Text(orderRef(r), style: MkTypography.listItemTitle),
                  Text(c.date(r['created_at'])),
                  _Status(c, r['status']),
                  _Status(c, r['payment_status']),
                  Text(orderMoney(r), textAlign: TextAlign.end),
                ],
              );
            }
            return _OrderCard(
              c,
              {
                ...r,
                'customer_name':
                    r['customer_name'] ?? profile?.customer?['customer_name'],
              },
              open: () => openOrder(r),
              key: ValueKey(r['id']),
            );
          },
        ),
      );
    },
  );
}

Widget _buyerBadge(ShopOrdersController c, OrderData row) {
  final blocked = row['blocked'] == true;
  return MkBadge(
    _t(
      c,
      blocked
          ? 'Blocked'
          : row['account_type'] == 'account'
          ? 'Registered'
          : 'Guest',
    ),
    tone: blocked ? MkTone.danger : MkTone.primary,
  );
}

Widget _buyerContact(
  BuildContext context,
  IconData icon,
  String value, {
  bool small = false,
  bool compact = false,
}) => Row(
  mainAxisSize: compact ? MainAxisSize.min : MainAxisSize.max,
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    Padding(
      padding: const EdgeInsets.only(top: 2),
      child: MkIcon(
        icon,
        size: small ? 13 : 15,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
    const SizedBox(width: 6),
    Flexible(
      child: small
          ? _small(context, value)
          : Text(value, style: const TextStyle(fontSize: 12, height: 1.6)),
    ),
  ],
);

class _BuyerCard extends StatelessWidget {
  final ShopOrdersController c;
  final OrderData row;
  const _BuyerCard(this.c, this.row, {super.key});
  @override
  Widget build(BuildContext context) {
    final name = orderBuyer(row), count = row['purchase_count'] ?? 0;
    return Semantics(
      button: true,
      label: '${_t(c, 'View customer')} $name',
      child: MkPanel(
        padding: EdgeInsets.zero,
        child: InkWell(
          onTap: () {
            FocusScope.of(context).unfocus();
            context.push(buyerPath(row['customer_key']));
          },
          child: Padding(
            padding: MkSpace.cardPadding,
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: MkSpace.sm,
                    children: [
                      Text(name, style: MkTypography.listItemTitle),
                      _buyerBadge(c, row),
                      _buyerContact(
                        context,
                        MkIcons.phone,
                        (row['phone'] ?? '').isEmpty
                            ? _t(c, 'No phone number')
                            : row['phone'],
                        small: true,
                      ),
                      if ((row['email'] ?? '') != '')
                        _buyerContact(
                          context,
                          MkIcons.envelope,
                          row['email'],
                          small: true,
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  constraints: const BoxConstraints(
                    minHeight: 66,
                    minWidth: 68,
                    maxWidth: 120,
                  ),
                  padding: const EdgeInsets.only(left: 10),
                  decoration: BoxDecoration(
                    border: Border(
                      left: BorderSide(
                        color: Theme.of(context).colorScheme.outlineVariant,
                      ),
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    spacing: MkSpace.sm,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const MkIcon(MkIcons.shoppingBag, size: 14),
                          const SizedBox(width: 4),
                          Flexible(
                            child: _small(
                              context,
                              '$count ${_t(c, count == 1 ? 'order' : 'orders')}',
                            ),
                          ),
                        ],
                      ),
                      for (final amount in orderRows(row['spending']))
                        Text(
                          orderMoney(amount, amount['completed_spend'] ?? 0),
                          textAlign: TextAlign.end,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                const MkIcon(MkIcons.chevronRight, size: 17),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
