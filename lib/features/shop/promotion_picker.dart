part of 'orders.dart';

class _PromotionPicker extends StatefulWidget {
  final CatalogResource model;
  final OrderData form;
  final int? id;
  final List<OrderData> products;
  const _PromotionPicker(this.model, this.form, this.id, this.products);
  @override
  State<_PromotionPicker> createState() => _PickerState();
}

class _PickerState extends State<_PromotionPicker> {
  CatalogResource get m => widget.model;
  String t(String v) => _t(m.c, v);
  bool get single => widget.id != null;
  late final selection = <int, OrderData>{
    if (single && widget.form['product_id'] != null)
      widget.form['product_id']: {
        'id': widget.form['product_id'],
        'name': widget.form['product_name'],
      },
    for (final row in widget.products) row['product_id']: row,
  };
  final blocked = <int, String>{};
  final search = TextEditingController();
  final scroll = ScrollController();
  Timer? delay;
  String category = '';
  String? error;
  bool busy = false;
  int revision = 0;
  Map<String, String> get schedule => {
    'publication_status': 'published',
    'flash_sale_picker': '1',
    'flash_sale_enabled': widget.form['enabled'] ? '1' : '0',
    if (single) 'flash_sale_exclude_id': widget.id.toString(),
    for (final k in ['starts_at', 'ends_at'])
      if (widget.form[k] != '') 'flash_sale_$k': widget.form[k],
  };
  Map<String, String> get filters => {
    ...schedule,
    'q': search.text.trim(),
    'category': category,
  };
  Future<OrderData> fetch(Map<String, dynamic> q) async {
    final ticket = revision;
    final result = await m.request(
      '$publications?${Uri(queryParameters: q).query}',
    );
    if (mounted && ticket == revision) {
      for (final r in orderRows(result['items'])) {
        if (r['flash_sale_conflict'] != null) {
          blocked[r['id']] = r['flash_sale_conflict']['name'] ?? '';
          if (selection.remove(r['id']) != null) {
            error = t('Unavailable products were removed from this selection.');
          }
        }
      }
    }
    return result;
  }

  late final list = PagedController(
    fetch: fetch,
    pageSize: 20,
    maxRefreshPageSize: 100,
  );
  @override
  void initState() {
    super.initState();
    reload();
  }

  void reload() {
    revision++;
    delay?.cancel();
    if (scroll.hasClients) scroll.jumpTo(0);
    list.reload(parameters: filters);
  }

  @override
  void dispose() {
    delay?.cancel();
    search.dispose();
    scroll.dispose();
    list.dispose();
    super.dispose();
  }

  Future<void> selectRows({bool all = false}) async {
    if (busy) return;
    if (delay?.isActive == true) reload();
    setState(() {
      busy = true;
      error = null;
    });
    final ids = selection.keys.toList();
    try {
      final data = await fetch({
        'limit': '100',
        'offset': '0',
        if (all)
          ...filters
        else ...{
          ...schedule,
          'flash_sale_product_ids[]': ids.map((id) => '$id').toList(),
        },
      });
      if (!mounted) return;
      final rows = {
        for (final row in orderRows(data['items']))
          if (row['flash_sale_conflict'] == null) row['id'] as int: row,
      };
      if (all) {
        if ((data['total'] ?? rows.length) > 100 ||
            {...selection.keys, ...rows.keys}.length > 100) {
          error = t('Narrow the filters to 100 products or fewer.');
          return;
        }
        selection.addAll(rows);
      } else {
        selection.removeWhere((id, _) => !rows.containsKey(id));
        if (selection.length != ids.length) {
          error = t('Unavailable products were removed from this selection.');
          return;
        }
        Navigator.pop(context, [for (final id in ids) rows[id]!]);
      }
    } catch (e) {
      error = e.toString();
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: list,
    builder: (context, _) => Column(
      children: [
        Expanded(
          child: MkSearchList.separated(
            search: AbsorbPointer(
              absorbing: busy,
              child: MkSearchField(
                controller: search,
                label: t('Search products by name or SKU'),
                maxLength: 255,
                onChanged: (_) {
                  delay?.cancel();
                  delay = Timer(const Duration(milliseconds: 300), reload);
                },
                onClear: reload,
                onSubmitted: (_) => reload(),
              ),
            ),
            localShortcut: true,
            controller: scroll,
            padding: const EdgeInsets.fromLTRB(
              MkSpace.pageEdge,
              4,
              MkSpace.pageEdge,
              12,
            ),
            itemCount: list.items.length + 2,
            separatorBuilder: (_, _) => const Divider(height: 12),
            itemBuilder: (context, i) {
              if (i == 0) {
                return AbsorbPointer(
                  absorbing: busy,
                  child: MkStack(
                    children: [
                      _CategoryFilter(m, category, (v) {
                        category = v;
                        reload();
                      }, picker: true),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              "${selection.length} / ${single ? 1 : 100} ${t('selected')}",
                            ),
                          ),
                          MkButton(
                            label: t('Clear all'),
                            variant: MkButtonVariant.ghost,
                            onPressed: () => setState(selection.clear),
                          ),
                        ],
                      ),
                      if (!single)
                        MkButton(
                          label: t('Select all filtered products'),
                          variant: MkButtonVariant.secondary,
                          onPressed: list.loading || list.items.isEmpty
                              ? null
                              : () => selectRows(all: true),
                        ),
                    ],
                  ),
                );
              }
              if (i > list.items.length) {
                return _shopListFooter(
                  context,
                  list,
                  t,
                  _shopEmpty(
                    t,
                    MkIcons.product,
                    (list.query['q'] ?? '').isNotEmpty || category.isNotEmpty
                        ? 'No matching products.'
                        : 'No published products',
                    'Publish products before adding them to a flash sale.',
                    clear:
                        (list.query['q'] ?? '').isNotEmpty ||
                            category.isNotEmpty
                        ? () {
                            category = '';
                            search.clear();
                            reload();
                          }
                        : null,
                  ),
                  'Retry products',
                );
              }
              final row = list.items[i - 1],
                  id = row['id'] as int,
                  checked = selection.containsKey(id),
                  conflict = blocked[id];
              final disabled =
                  busy ||
                  conflict != null ||
                  !checked && !single && selection.length >= 100;
              void toggle() => setState(() {
                error = null;
                if (checked) {
                  selection.remove(id);
                } else {
                  if (single) selection.clear();
                  selection[id] = row;
                }
              });
              return InkWell(
                onTap: disabled ? null : toggle,
                child: Row(
                  children: [
                    Checkbox(
                      semanticLabel: "${t('Select')} ${row['name']}",
                      value: checked,
                      onChanged: disabled ? null : (_) => toggle(),
                    ),
                    _productImage(m, row, size: 38),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(row['name'], style: _strong),
                          _small(
                            context,
                            [
                              row['sku'],
                              _unit(row),
                            ].whereType<String>().join(' · '),
                          ),
                          if (conflict != null)
                            Text(
                              "${t('Already in flash sale')} · $conflict",
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.error,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(_price(m, row), textAlign: TextAlign.end),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
        if (error != null)
          MkNotice(
            message: error!,
            tone: MkTone.danger,
            onDismiss: () => setState(() => error = null),
          ),
        MkFormActions(
          secondary: MkButton(
            label: t('Cancel'),
            variant: MkButtonVariant.cancel,
            onPressed: busy ? null : () => Navigator.pop(context),
          ),
          primary: MkButton(
            label: single
                ? t('Use product')
                : selection.length == 1 && !m.c.w.auth.myanmar
                ? 'Add 1 product'
                : "${t('Add')} ${selection.length} ${t('products')}",
            busy: busy,
            onPressed: busy || selection.isEmpty ? null : () => selectRows(),
          ),
        ),
      ],
    ),
  );
}
