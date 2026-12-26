part of '../transactions/transactions.dart';

String _contactCount(PagedController list, String noun) {
  final count = list.total ?? list.items.length;
  return '$count ${count == 1 ? noun.substring(0, noun.length - 1) : noun}';
}

class ContactPageTitle extends StatelessWidget {
  final ContactController c;
  final List<String> parts;
  const ContactPageTitle(this.c, this.parts, {super.key});
  @override
  Widget build(BuildContext context) {
    final id = int.tryParse(parts[1]);
    if (parts.last == 'new' || parts.last == 'edit') {
      return MkLabel(
        "${parts.last == 'new' ? 'New' : 'Edit'} ${parts.contains('payments') ? 'payment' : c.kind}",
      );
    }
    return ListenableBuilder(
      listenable: c,
      builder: (_, _) =>
          Text(c.accounts[id]?.profile?['name'] ?? context.tr(c.title)),
    );
  }
}

Widget _balanceRow(
  BuildContext context,
  ContactController c,
  num balance, {
  String label = 'Current balance',
}) => Row(
  children: [
    Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _caption(context, label),
          Text(
            c.money(balance.abs()),
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontSize: 16, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    ),
    const SizedBox(width: MkSpace.sm),
    Flexible(
      child: Align(
        alignment: Alignment.centerRight,
        child: MkBadge(
          c.balanceLabel(balance),
          tone: balance > 0
              ? MkTone.danger
              : balance < 0
              ? MkTone.info
              : MkTone.success,
        ),
      ),
    ),
  ],
);
Widget _avatar(
  BuildContext context,
  String name, {
  double size = 42,
  bool muted = false,
}) {
  final colors = Theme.of(context).colorScheme;
  return CircleAvatar(
    radius: size / 2,
    backgroundColor: muted
        ? colors.surfaceContainerLow
        : colors.primaryContainer,
    foregroundColor: muted ? colors.onSurface : colors.onPrimaryContainer,
    child: Text(
      name
          .trim()
          .split(RegExp(r'\s+'))
          .where((s) => s.isNotEmpty)
          .take(2)
          .map((s) => s.characters.first)
          .join()
          .toUpperCase(),
      style: TextStyle(fontSize: size * .34, fontWeight: FontWeight.w600),
    ),
  );
}

Future<bool> _removeContact(
  BuildContext context,
  ContactController c,
  TransactionRow row, {
  int? owner,
}) async {
  final payment = owner != null;
  final noun = payment ? 'payment' : c.kind;
  if (!await showMkConfirmation(
        context,
        title: 'Delete $noun?',
        message: payment
            ? 'Remove this payment of ${c.money(row['amount'])}? The account balance will change.'
            : 'Remove ${row['name']} from the directory? Existing transaction history will be retained.',
        confirmLabel: 'Delete',
        danger: true,
      ) ||
      !context.mounted) {
    return false;
  }
  try {
    final result = await c.write(
      context,
      method: 'DELETE',
      id: owner ?? row['id'],
      payment: payment,
      paymentId: payment ? row['id'] : null,
    );
    if (result == null) return false;
    if (context.mounted) {
      showMkSnackBar(
        context,
        payment ? 'Payment deleted.' : '${c.title} deleted.',
        tone: MkTone.success,
      );
    }
    return true;
  } catch (e) {
    if (context.mounted) {
      showMkSnackBar(context, e.toString(), tone: MkTone.danger);
    }
    return false;
  }
}

class ContactDirectory extends StatefulWidget {
  final ContactController c;
  const ContactDirectory(this.c, {super.key});
  @override
  State<ContactDirectory> createState() => _ContactDirectoryState();
}

class _ContactDirectoryState extends State<ContactDirectory> {
  ContactController get c => widget.c;
  late final search = TextEditingController(text: c.search);
  final scroll = ScrollController();
  Timer? timer;
  @override
  void initState() {
    super.initState();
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
    final next = await _showFilters(
      context,
      c.filters,
      contactTitle: '${c.title} filters',
      choices: {
        'account_status': (
          'Account state',
          {
            '': 'All',
            if (c.supplier) ...{
              'payable': 'Shop owes supplier',
              'credit': 'Supplier owes shop',
            } else ...{
              'receivable': 'Customer owes shop',
              'payable': 'Shop owes customer',
            },
            'settled': 'Settled',
          },
        ),
        if (c.supplier)
          'sort': ('Sort by', {'': 'Name', 'name_desc': 'Name (Z to A)'})
        else
          'sale_activity': (
            'Sale activity',
            {
              '': 'All',
              'with_sales': 'With sales',
              'without_sales': 'Without sales',
            },
          ),
      },
    );
    if (next != null && mounted) {
      c.filters = next;
      apply();
    }
  }

  void open(TransactionRow row) => context.push('/${c.resource}/${row['id']}');
  Future<void> actions(TransactionRow row) async {
    final action = await showMkSheet<String>(
      context,
      localizeTitle: false,
      title: row['name'],
      layout: MkSheetLayout.menu,
      child: Column(
        children: [
          MkSheetAction(
            value: 'view',
            label: '${c.title} details',
            icon: MkIcons.info,
          ),
          if (c.can('update'))
            MkSheetAction(
              value: 'edit',
              label: 'Edit ${c.kind}',
              icon: MkIcons.edit,
            ),
          if (c.can('delete')) ...[
            const Divider(height: 1),
            MkSheetAction(
              value: 'delete',
              label: 'Delete ${c.kind}',
              icon: MkIcons.delete,
              destructive: true,
            ),
          ],
        ],
      ),
    );
    if (!mounted) return;
    if (action == 'view') open(row);
    if (action == 'edit') context.push('/${c.resource}/${row['id']}/edit');
    if (action == 'delete') await _removeContact(context, c, row);
  }

  Widget record(TransactionRow row, bool table) {
    final balance = saleNumber(row['balance']);
    final contact = [
      if (c.supplier) row['contact_person'],
      row['phone'],
    ].where((v) => v != null && v != '').join(' · ');
    final label = balance == 0
        ? 'Settled'
        : balance > 0
        ? 'Owes you'
        : 'You owe';
    final tone = balance == 0
        ? MkTone.success
        : balance > 0
        ? MkTone.danger
        : MkTone.info;
    if (table) {
      return _table.row(
        context,
        onTap: () => open(row),
        onActions: () => actions(row),
        action: IconButton(
          tooltip: context.tr("Actions for ${row['name']}"),
          onPressed: () => actions(row),
          icon: const MkIcon(MkIcons.more, size: 18),
        ),
        cells: [
          Row(
            children: [
              _avatar(context, row['name'], size: 36, muted: !c.supplier),
              const SizedBox(width: MkSpace.sm),
              Expanded(
                child: Text(
                  row['name'],
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
            ],
          ),
          Text(
            contact.isEmpty
                ? context.tr(
                    c.supplier ? 'No contact details' : 'No phone number',
                  )
                : contact,
          ),
          MkBadge(c.supplier ? c.balanceLabel(balance) : label, tone: tone),
          Text(
            !c.supplier && balance == 0 ? '?' : c.money(balance.abs()),
            textAlign: TextAlign.end,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: MkTokens.of(context).tone(context, tone).foreground,
            ),
          ),
        ],
      );
    }
    final compact = MediaQuery.sizeOf(context).width <= 370;
    final large = MediaQuery.textScalerOf(context).scale(14) > 18;
    return Padding(
      padding: const EdgeInsets.only(bottom: MkSpace.sm),
      child: Card(
        child: RecordActions(
          open: () => actions(row),
          child: InkWell(
            borderRadius: BorderRadius.circular(MkSurfaceStyle.cardRadius),
            onTap: () => open(row),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
              child: MkStack(
                gap: MkSpace.sm,
                children: [
                  Row(
                    children: [
                      _avatar(
                        context,
                        row['name'],
                        size: c.supplier
                            ? 42
                            : compact
                            ? 40
                            : 50,
                        muted: !c.supplier,
                      ),
                      const SizedBox(width: MkSpace.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              row['name'],
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                            const SizedBox(height: MkSpace.xs),
                            Row(
                              children: [
                                if (c.supplier) ...[
                                  const MkIcon(MkIcons.phone, size: 13),
                                  const SizedBox(width: 4),
                                ],
                                Expanded(
                                  child: _caption(
                                    context,
                                    contact.isEmpty
                                        ? (c.supplier
                                              ? 'No contact details'
                                              : 'No phone number')
                                        : contact,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      if (!c.supplier && !large) ...[
                        const SizedBox(width: 4),
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: MediaQuery.sizeOf(context).width * .28,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              MkBadge(label, tone: tone),
                              const SizedBox(height: 4),
                              Text(
                                balance == 0 ? '—' : c.money(balance.abs()),
                                style: Theme.of(context).textTheme.titleSmall
                                    ?.copyWith(
                                      color: MkTokens.of(context)
                                          .tone(context, tone)
                                          .foreground,
                                    ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      IconButton(
                        tooltip: context.tr("Actions for ${row['name']}"),
                        onPressed: () => actions(row),
                        icon: const MkIcon(MkIcons.more, size: 18),
                      ),
                    ],
                  ),
                  if (c.supplier || large) ...[
                    const Divider(height: 1),
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: _balanceRow(context, c, balance),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  MkRecordTable get _table => MkRecordTable(
    [
      (c.supplier ? 'Supplier' : 'Customer', 32),
      ('Contact information', 25),
      ('Status', 23),
      ('Current balance', 20),
    ],
    numeric: const {3},
  );

  @override
  Widget build(BuildContext context) => _table.layout(_list);

  Widget _list(bool table) => ListenableBuilder(
    listenable: Listenable.merge([c, c.history, c.workspace]),
    builder: (_, _) {
      final list = c.history;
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
                        label: 'Search ${c.resource}',
                        onChanged: (_) {
                          timer?.cancel();
                          timer = Timer(
                            const Duration(milliseconds: 300),
                            apply,
                          );
                        },
                        onSubmitted: (_) => apply(),
                        onClear: apply,
                      ),
                    ),
                    const SizedBox(width: MkSpace.sm),
                    MkFilterButton(
                      count: c.filters.length,
                      label: 'Filter ${c.resource}',
                      onPressed: filters,
                    ),
                  ],
                ),
                key: PageStorageKey(c.resource),
                controller: scroll,
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(
                  MkSpace.pageEdge,
                  4,
                  MkSpace.pageEdge,
                  88,
                ),
                itemCount: list.items.length + 2,
                itemBuilder: (context, i) {
                  if (i == 0) {
                    return MkStack(
                      gap: MkSpace.sm,
                      children: [
                        Row(
                          children: [
                            if (!c.supplier)
                              Expanded(
                                child: MkLabel(
                                  'Customer directory',
                                  style: Theme.of(context).textTheme.titleSmall,
                                ),
                              ),
                            _caption(context, _contactCount(list, c.resource)),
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
                  if (i <= list.items.length) {
                    return MkMotion(
                      effect: MkEffect.row,
                      value: list.items[i - 1]['id'],
                      child: record(list.items[i - 1], table),
                    );
                  }
                  if (list.items.isEmpty && list.error == null) {
                    if (list.refreshing) return const SizedBox.shrink();
                    if (list.loading || !c.started) {
                      return const MkLoadingState();
                    }
                    final icon = c.supplier ? MkIcons.truck : MkIcons.customers;
                    return c.query.isNotEmpty
                        ? MkEmptyState.filtered(
                            title: 'No ${c.resource} found',
                            icon: icon,
                            onClear: () {
                              search.clear();
                              c.filters = {};
                              apply();
                            },
                          )
                        : MkEmptyState(
                            title: 'No ${c.resource} yet',
                            message:
                                'Names and contact details will appear here.',
                            icon: icon,
                            action: c.can('create')
                                ? MkButton(
                                    label: 'New ${c.kind}',
                                    onPressed: () =>
                                        context.push('/${c.resource}/new'),
                                  )
                                : null,
                          );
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
                  tooltip: context.tr('New ${c.kind}'),
                  onPressed: () => context.push('/${c.resource}/new'),
                ),
              ),
            ),
        ],
      );
    },
  );
}
