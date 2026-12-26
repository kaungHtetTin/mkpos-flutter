part of '../transactions/transactions.dart';

class _DateField extends StatelessWidget {
  final String label, value;
  final ValueChanged<String> onChanged;
  final bool compact;
  const _DateField(
    this.label,
    this.value,
    this.onChanged, {
    this.compact = false,
  });
  @override
  Widget build(BuildContext context) {
    final field = InkWell(
      onTap: () async {
        final result = await showDatePicker(
          context: context,
          initialDate: DateTime.tryParse(value) ?? DateTime.now(),
          firstDate: DateTime(1900),
          lastDate: DateTime(2200),
        );
        if (result != null && context.mounted) onChanged(_date(result));
      },
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: compact ? null : context.tr(label),
          prefixIcon: compact
              ? null
              : const MkIcon(MkIcons.calendarBlank, size: 18),
          suffixIcon: compact
              ? const MkIcon(MkIcons.calendarBlank, size: 17)
              : value.isEmpty
              ? null
              : IconButton(
                  tooltip: context.tr('Clear $label'),
                  icon: const MkIcon(MkIcons.close, size: 18),
                  onPressed: () => onChanged(''),
                ),
        ),
        child: MkLabel(
          value.isEmpty ? 'Select date' : _displayDate(value),
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      ),
    );
    return compact
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _fieldLabel(context, label),
              const SizedBox(height: MkSpace.xs),
              field,
            ],
          )
        : field;
  }
}

Future<Map<String, String>?> _showFilters(
  BuildContext context,
  Map<String, String> current, {
  List<String>? categories,
  List<String>? saleMethods,
  String? contactTitle,
  List<String>? contactMethods,
  Map<String, (String, Map<String, String>)>? choices,
  bool contactDates = false,
  bool customerDates = false,
}) async {
  final sales = saleMethods != null || customerDates;
  final chosen = Map.of(current);
  var method = current['payment_method'] ?? '',
      channel = current['sale_channel'] ?? 'all';
  var category = current['category'] ?? '';
  var from = current[sales ? 'start' : 'date_from'] ?? '',
      to = current[sales ? 'end' : 'date_to'] ?? '',
      payment = current[sales ? 'payment_type' : 'payment_status'] ?? 'all';
  var preset = _matchingPeriod(from, to);
  final supplier = TextEditingController(text: current['supplier']);
  final route = RawDialogRoute<Map<String, String>>(
    barrierDismissible: true,
    barrierLabel: 'Close filters',
    barrierColor: Colors.black54,
    pageBuilder: (context, _, _) => Align(
      alignment: Alignment.centerRight,
      child: SizedBox(
        width: MkNavigationStyle.drawerWidth(MediaQuery.sizeOf(context).width),
        child: Material(
          child: SafeArea(
            child: Theme(
              data: MkFilterStyle.theme(Theme.of(context)),
              child: StatefulBuilder(
                builder: (context, change) {
                  final invalid =
                      from.isNotEmpty &&
                      to.isNotEmpty &&
                      from.compareTo(to) > 0;
                  return Column(
                    children: [
                      Padding(
                        padding: MkFilterStyle.headerPadding,
                        child: Row(
                          children: [
                            Expanded(
                              child: MkLabel(
                                contactTitle ??
                                    (categories == null
                                        ? (sales
                                              ? 'Sales filters'
                                              : 'Purchase filters')
                                        : 'Product filters'),
                                style: MkFilterStyle.title,
                              ),
                            ),
                            MkDismissButton(
                              label: 'Close filters',
                              onPressed: () => Navigator.pop(context),
                            ),
                          ],
                        ),
                      ),
                      const Divider(height: 1),
                      Expanded(
                        child: ListView(
                          padding: MkFilterStyle.bodyPadding,
                          children: [
                            MkStack(
                              children: [
                                if (contactDates ||
                                    (contactTitle == null &&
                                        categories == null))
                                  MkFilterDates(
                                    preset,
                                    from,
                                    to,
                                    (next, start, end) => change(() {
                                      preset = next;
                                      from = start;
                                      to = end;
                                    }),
                                  ),
                                if (contactTitle != null) ...[
                                  for (final entry
                                      in (choices ??
                                              const <
                                                String,
                                                (String, Map<String, String>)
                                              >{})
                                          .entries)
                                    MkFilterChoices(
                                      label: entry.value.$1,
                                      value: chosen[entry.key] ?? '',
                                      options: entry.value.$2,
                                      onChanged: (v) => change(() {
                                        if (v.isEmpty) {
                                          chosen.remove(entry.key);
                                        } else {
                                          chosen[entry.key] = v;
                                        }
                                      }),
                                    ),
                                  if (contactMethods != null)
                                    _filterMethods(
                                      contactMethods,
                                      method,
                                      (v) => change(() => method = v),
                                    ),
                                ] else if (categories != null)
                                  MkFilterChoices(
                                    label: 'Category',
                                    value: category,
                                    options: {
                                      '': 'All categories',
                                      for (final name in categories) name: name,
                                    },
                                    onChanged: (v) =>
                                        change(() => category = v),
                                  )
                                else ...[
                                  if (!sales)
                                    MkTextField(
                                      label: 'Supplier',
                                      controller: supplier,
                                    ),
                                  MkFilterChoices(
                                    label: 'Payment status',
                                    value: payment,
                                    options: sales
                                        ? const {
                                            'all': 'All statuses',
                                            'cash': 'Paid',
                                            'credit': 'Credit',
                                          }
                                        : const {
                                            'all': 'All',
                                            'paid': 'Paid',
                                            'partial': 'Part paid',
                                            'unpaid': 'Unpaid',
                                          },
                                    onChanged: (v) => change(() => payment = v),
                                  ),
                                  if (sales) ...[
                                    _filterMethods(
                                      saleMethods ?? const [],
                                      method,
                                      (v) => change(() => method = v),
                                    ),
                                    MkFilterChoices(
                                      label: 'Sale channel',
                                      value: channel,
                                      options: const {
                                        'all': 'All sales',
                                        'online': 'Online sales',
                                        'pos': 'POS sales',
                                      },
                                      onChanged: (v) =>
                                          change(() => channel = v),
                                    ),
                                  ],
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                      MkFormActions(
                        keepInline: true,
                        secondary: MkButton(
                          label: 'Reset',
                          variant: MkButtonVariant.cancel,
                          onPressed: () =>
                              Navigator.pop(context, <String, String>{}),
                        ),
                        primary: MkButton(
                          label: 'Apply',
                          onPressed: invalid
                              ? null
                              : () => Navigator.pop(context, <String, String>{
                                  if (contactTitle != null)
                                    for (final key
                                        in choices?.keys ?? const <String>[])
                                      if (chosen.containsKey(key))
                                        key: chosen[key]!,
                                  if (category != '') 'category': category,
                                  if (from != '')
                                    (sales ? 'start' : 'date_from'): from,
                                  if (to != '') (sales ? 'end' : 'date_to'): to,
                                  if (method != '') 'payment_method': method,
                                  if (channel != 'all') 'sale_channel': channel,
                                  if (payment != 'all')
                                    (sales ? 'payment_type' : 'payment_status'):
                                        payment,
                                  if (supplier.text.trim() != '')
                                    'supplier': supplier.text.trim(),
                                }),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    ),
  );
  try {
    return await showMkFilterDrawer(context, route);
  } finally {
    supplier.dispose();
  }
}

class _Choices extends StatefulWidget {
  final TransactionController controller;
  final bool suppliers;
  final Widget? summary;
  final Set<Object?> selected;
  final ValueChanged<PurchaseRow> choose;
  const _Choices(
    this.controller,
    this.choose, {
    this.suppliers = false,
    this.summary,
    this.selected = const {},
  });
  @override
  State<_Choices> createState() => _ChoicesState();
}

class _ChoicesState extends State<_Choices> {
  final search = TextEditingController(), scroll = ScrollController();
  late final PagedController list;
  Timer? timer;
  String category = '';
  List<String> categories = [];
  @override
  void initState() {
    super.initState();
    list = widget.controller.pages(
      widget.suppliers ? '/suppliers' : '/products',
    );
    scroll.addListener(() {
      if (scroll.position.extentAfter < 250 && list.error == null) {
        list.loadMore();
      }
    });
    reload();
    if (!widget.suppliers) loadCategories();
  }

  Future<void> loadCategories() async {
    try {
      final data = await widget.controller.read('/categories');
      if (mounted && data is List) {
        setState(() => categories = data.map((v) => v.toString()).toList());
      }
    } on ApiException {
      /* Search remains available without category metadata. */
    }
  }

  void reload() {
    timer?.cancel();
    if (scroll.hasClients) scroll.jumpTo(0);
    list.reload(
      parameters: {
        if (search.text.trim() != '') 'q': search.text.trim(),
        if (category != '') 'category': category,
      },
    );
  }

  void changed(String value) {
    timer?.cancel();
    timer = Timer(const Duration(milliseconds: 300), reload);
  }

  @override
  void dispose() {
    timer?.cancel();
    search.dispose();
    scroll.dispose();
    list.dispose();
    super.dispose();
  }

  static const _table = MkRecordTable(
    [('Product', 40), ('Stock unit', 15), ('Stock', 22), ('Price', 23)],
    numeric: {2, 3},
    fitWidth: true,
    minWidth: 540,
  );

  @override
  Widget build(BuildContext context) =>
      _table.layout((wide) => _list(wide && !widget.suppliers));

  Widget _list(bool table) => ListenableBuilder(
    listenable: list,
    builder: (context, _) => MkRefreshIndicator(
      onRefresh: () async {
        await widget.controller.workspace.refresh();
        if (mounted) await list.refreshLoaded();
      },
      child: MkSearchList.builder(
        search: widget.suppliers
            ? MkSearchField(
                controller: search,
                label: 'Search suppliers',
                onChanged: changed,
              )
            : Row(
                children: [
                  Expanded(
                    child: MkProductSearchField(
                      controller: search,
                      onChanged: changed,
                      onScan: () async {
                        final code = await showSellBarcodeScanner(context);
                        if (code != null && mounted) {
                          search.text = code;
                          reload();
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: MkSpace.sm),
                  MkFilterButton(
                    count: category.isEmpty ? 0 : 1,
                    label: 'Filter by category',
                    onPressed: () async {
                      final result = await _showFilters(context, {
                        'category': category,
                      }, categories: categories);
                      if (result != null && mounted) {
                        category = result['category'] ?? '';
                        reload();
                      }
                    },
                  ),
                ],
              ),
        beforeSearch: widget.suppliers ? null : widget.summary,
        localShortcut: true,
        controller: scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          MkSpace.pageEdge,
          4,
          MkSpace.pageEdge,
          12,
        ),
        itemCount: list.items.length + 2,
        itemBuilder: (context, i) {
          if (i == 0) {
            return widget.suppliers
                ? const SizedBox.shrink()
                : MkStack(
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(bottom: MkSpace.sm),
                        child: Row(
                          children: [
                            Expanded(
                              child: _caption(
                                context,
                                '${list.total ?? list.items.length} ${(list.total ?? list.items.length) == 1 ? 'product' : 'products'}${category.isEmpty ? '' : ' · $category'}',
                              ),
                            ),
                            MkBadge(
                              '${widget.selected.length} selected',
                              tone: MkTone.success,
                            ),
                          ],
                        ),
                      ),
                      if (table && list.items.isNotEmpty) _table.header(),
                    ],
                  );
          }
          if (i > list.items.length) {
            final noun = widget.suppliers ? 'suppliers' : 'products';
            final icon = widget.suppliers ? MkIcons.truck : MkIcons.product;
            return _footer(
              list,
              empty: list.query['q'] != null || category.isNotEmpty
                  ? MkEmptyState.filtered(
                      title: 'No matching $noun',
                      icon: icon,
                      onClear: () {
                        search.clear();
                        category = '';
                        reload();
                      },
                    )
                  : MkEmptyState(
                      icon: icon,
                      title: 'No $noun yet',
                      message: 'Available $noun will appear here.',
                    ),
            );
          }
          final row = list.items[i - 1],
              selected = widget.selected.contains(row['id']);
          if (table) {
            final stock = saleNumber(row['stock']);
            return Semantics(
              selected: selected,
              child: _table.row(
                context,
                selected: selected,
                onTap: () => widget.choose(row),
                action: Checkbox(
                  value: selected,
                  onChanged: (_) => widget.choose(row),
                ),
                cells: [
                  Row(
                    children: [
                      _photo(widget.controller, row, size: 48),
                      const SizedBox(width: MkSpace.sm),
                      Expanded(
                        child: Text(
                          row['name'].toString(),
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                      ),
                    ],
                  ),
                  Text(row['base_unit'] ?? context.tr('Unit')),
                  MkBadge(
                    stock > 0
                        ? '${quantityLabel(stock)} in stock'
                        : 'Out of stock',
                    tone: stock > 0 ? MkTone.success : MkTone.danger,
                  ),
                  Text(
                    widget.controller.money(row['price']),
                    textAlign: TextAlign.end,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ],
              ),
            );
          }
          return Padding(
            padding: const EdgeInsets.only(bottom: MkSpace.sm),
            child: Card(
              child: InkWell(
                borderRadius: BorderRadius.circular(MkRadius.card),
                onTap: () => widget.choose(row),
                child: Padding(
                  padding: const EdgeInsets.all(MkSpace.md),
                  child: widget.suppliers
                      ? _identity(
                          context,
                          row['name'],
                          lines: [
                            for (final k in [
                              'phone',
                              'contact_person',
                              'address',
                            ])
                              if (row[k] != null) row[k],
                          ],
                          trailing: const MkIcon(MkIcons.chevronRight),
                        )
                      : Semantics(
                          selected: selected,
                          child: Row(
                            children: [
                              _photo(
                                widget.controller,
                                row,
                                size: MediaQuery.sizeOf(context).width < 360
                                    ? 52
                                    : 72,
                              ),
                              const SizedBox(width: MkSpace.md),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      row['name'].toString(),
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall,
                                    ),
                                    _caption(
                                      context,
                                      '${row['base_unit'] ?? 'Unit'} · ${row['sku'] ?? 'No SKU'}',
                                    ),
                                    Text(
                                      widget.controller.money(row['price']),
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall,
                                    ),
                                    const SizedBox(height: MkSpace.xs),
                                    MkBadge(
                                      saleNumber(row['stock']) > 0
                                          ? '${quantityLabel(saleNumber(row['stock']))} in stock'
                                          : 'Out of stock',
                                      tone: saleNumber(row['stock']) > 0
                                          ? MkTone.success
                                          : MkTone.danger,
                                    ),
                                  ],
                                ),
                              ),
                              MkIcon(
                                selected ? MkIcons.checkSquare : MkIcons.square,
                                color: selected
                                    ? Theme.of(context).colorScheme.primary
                                    : Theme.of(context).colorScheme.outline,
                              ),
                            ],
                          ),
                        ),
                ),
              ),
            ),
          );
        },
      ),
    ),
  );
}
