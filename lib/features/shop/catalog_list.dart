part of 'orders.dart';

extension _ShopWrites on CatalogResource {
  Future<bool> write(
    BuildContext context,
    String url, {
    required String method,
    required String action,
    OrderData? body,
  }) async {
    final ticket = epoch;
    final response = await inventoryAction(context, (pin) {
      check(ticket);
      return request(
        url,
        method: method,
        action: action,
        body: pin == null ? body : {...?body, 'admin_pin': pin},
      );
    });
    return response != null;
  }
}

Widget catalogTitle(CatalogResource m, List<String> parts) => ListenableBuilder(
  listenable: Listenable.merge([m.c.w.auth, m.editTitle]),
  builder: (context, _) {
    final label = m.catalog
        ? (parts.length == 2 ? 'Catalog' : 'Edit publication')
        : m.contacts
        ? (parts.length == 2
              ? 'Shop contacts'
              : parts.last == 'new'
              ? 'Add contact'
              : 'Edit contact')
        : parts.length == 2
        ? 'Promotions'
        : parts.last == 'coupon'
        ? 'New coupon'
        : parts.last == 'flash_sale'
        ? 'New flash sale'
        : m.editTitle.value.isEmpty
        ? 'Edit promotion'
        : m.editTitle.value;
    return Text(_t(m.c, label));
  },
);
Widget defaultDiscountAction(CatalogResource m) => ListenableBuilder(
  listenable: m.c.w,
  builder: (_, _) => m.can('create')
      ? IconButton(
          tooltip: _t(m.c, 'Default product discount'),
          icon: const MkNavigationIcon(MkNavGlyph.settings),
          onPressed: () => m.discountSettings?.call(),
        )
      : const SizedBox.shrink(),
);

class _CategoryFilter extends StatefulWidget {
  final CatalogResource m;
  final String value;
  final ValueChanged<String> change;
  final bool picker;
  const _CategoryFilter(this.m, this.value, this.change, {this.picker = false});
  @override
  State<_CategoryFilter> createState() => _CategoryState();
}

class _CategoryState extends State<_CategoryFilter> {
  late Future<List<String>> load = widget.m.categories();
  @override
  Widget build(BuildContext context) => FutureBuilder<List<String>>(
    future: load,
    builder: (_, s) {
      String t(String v) => _t(widget.m.c, v);
      final options = {
        '': t('All categories'),
        if (widget.value.isNotEmpty) widget.value: widget.value,
        for (final v in s.data ?? <String>[]) v: v,
      };
      return MkStack(
        children: [
          if (widget.picker)
            MkSelect<String>(
              label: t('Category'),
              value: widget.value,
              options: options,
              onChanged: (v) => widget.change(v!),
            )
          else
            MkFilterChoices(
              label: t('Category'),
              value: widget.value,
              options: options,
              onChanged: widget.change,
            ),
          if (s.hasError)
            MkButton(
              label: t('Retry categories'),
              variant: MkButtonVariant.secondary,
              onPressed: () => setState(() => load = widget.m.categories()),
            ),
        ],
      );
    },
  );
}

Widget _productImage(CatalogResource m, OrderData r, {double size = 46}) {
  final path = r['photo_url'];
  final fallback = _tileIconPlaceholder(size);
  if (path is! String ||
      !RegExp(r'^/shop-admin/publications/[1-9]\d*/photo(?:\?v=[a-fA-F0-9]+)?$')
          .hasMatch(path)) {
    return fallback;
  }
  return FutureBuilder<Uint8List>(
    future: m.photo(path),
    builder: (_, s) => s.hasData
        ? ClipRRect(
            borderRadius: BorderRadius.circular(MkRadius.control),
            child: Image.memory(
              s.data!,
              width: size,
              height: size,
              cacheWidth: 180,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => fallback,
            ),
          )
        : fallback,
  );
}

Widget _tileIconPlaceholder(double size) => Builder(
  builder: (context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.primaryContainer,
      borderRadius: BorderRadius.circular(MkRadius.control),
    ),
    child: MkReferenceIcon(
      'package',
      size: 24,
      color: Theme.of(context).colorScheme.primary,
    ),
  ),
);
String _unit(OrderData r) =>
    r['unit'] == 'purchase' ? r['purchase_unit'] ?? '' : r['base_unit'] ?? '';
String _price(CatalogResource m, OrderData r) {
  final price = r[r['unit'] == 'purchase' ? 'purchase_price' : 'base_price'];
  return price == null
      ? _t(m.c, 'Not set')
      : saleMoney(saleNumber(price), r['currency'] ?? m.currency);
}

Widget _publicationBadge(CatalogResource m, bool live) => MkBadge(
  _t(m.c, live ? 'Published' : 'Unpublished'),
  tone: live ? MkTone.success : MkTone.neutral,
);
Widget _stockBadge(CatalogResource m, OrderData r, {bool editor = false}) {
  final stock = saleNumber(r['stock']), empty = stock <= 0;
  final qty = '${reportNumber(stock)} ${r['base_unit'] ?? ''}';
  return MkBadge(
    editor
        ? '${_t(m.c, 'Stock')} · $qty'
        : '$qty ${_t(m.c, empty ? 'Out of stock' : 'in stock')}',
    tone: empty ? MkTone.danger : MkTone.success,
  );
}

Widget _promotionIcon(BuildContext context, bool flash) {
  final tone = MkTokens.of(context)
      .tone(context, flash ? MkTone.warning : MkTone.success);
  return Container(
    padding: const EdgeInsets.all(MkSpace.sm),
    decoration: BoxDecoration(
      color: tone.background,
      borderRadius: BorderRadius.circular(MkRadius.control),
    ),
    child: MkIcon(
      flash ? MkIcons.lightning : MkIcons.ticket,
      color: tone.foreground,
    ),
  );
}

Widget _promotionStatus(CatalogResource m, OrderData r) {
  final status = r['status'] ?? (shopFlag(r['enabled']) ? 'active' : 'paused');
  return MkBadge(
    _t(m.c, prettyOrder(status)),
    tone: switch (status) {
      'active' => MkTone.success,
      'scheduled' => MkTone.info,
      'exhausted' || 'paused' => MkTone.warning,
      _ => MkTone.neutral,
    },
  );
}

class ShopCatalogPage extends StatefulWidget {
  final CatalogResource model;
  const ShopCatalogPage(this.model, {super.key});
  @override
  State<ShopCatalogPage> createState() => _CatalogPageState();
}

class _CatalogPageState extends State<ShopCatalogPage> {
  CatalogResource get m => widget.model;
  BuyerResults get data => m.results;
  PagedController get list => data.list;
  final selected = <int>{};
  late final search = TextEditingController(text: data.search);
  final scroll = ScrollController();
  Timer? timer;
  bool saving = false;
  String t(String k) => _t(m.c, k);
  @override
  void initState() {
    super.initState();
    m.addListener(resetScope);
    data.refresh();
  }

  void resetScope() {
    timer?.cancel();
    selected.clear();
    search.clear();
    if (m.active && !data.started) data.reload();
  }

  @override
  void dispose() {
    m.removeListener(resetScope);
    timer?.cancel();
    scroll.dispose();
    search.dispose();
    super.dispose();
  }

  void changed(String s) {
    timer?.cancel();
    setState(() {});
    if (s.trim().isEmpty) {
      apply();
    } else {
      timer = Timer(const Duration(milliseconds: 300), apply);
    }
  }

  void apply([Map<String, String>? filters]) {
    timer?.cancel();
    if (filters == null && data.search == search.text.trim()) return;
    if (filters != null) data.filters = filters;
    data.search = search.text.trim();
    if (scroll.hasClients) scroll.jumpTo(0);
    data.reload();
  }

  Future<void> filter() async {
    final epoch = m.epoch;
    final draft = await _orderFilters(context, m.c, data, null, m);
    if (mounted && draft != null && epoch == m.epoch) apply(draft);
  }

  void selectLoaded(bool checked) => setState(() {
    for (final row in list.items) {
      if (!checked) {
        selected.remove(row['id']);
      } else if (selected.length < 1000) {
        selected.add(row['id']);
      }
    }
  });
  Widget select(OrderData r) => Checkbox(
    semanticLabel: "${t('Select')} ${r['name']}",
    value: selected.contains(r['id']),
    onChanged: saving || selected.length >= 1000 && !selected.contains(r['id'])
        ? null
        : (v) => setState(() {
            if (v!) {
              selected.add(r['id']);
            } else {
              selected.remove(r['id']);
            }
          }),
  );
  Widget clear() => TextButton(
    style: TextButton.styleFrom(tapTargetSize: MaterialTapTargetSize.padded),
    onPressed: saving ? null : () => setState(selected.clear),
    child: Text(t('Clear selection')),
  );
  void edit(int id) => context.push('${m.section.path}/$id/edit');
  Future<void> add() async {
    if (m.contacts) {
      context.push('/shop/contacts/new');
      return;
    }
    final type = await showMkSheet<String>(
      context,
      title: t('Add promotion'),
      layout: MkSheetLayout.menu,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          MkSheetAction(
            value: 'coupon',
            icon: MkIcons.ticket,
            label: t('New coupon'),
          ),
          MkSheetAction(
            value: 'flash_sale',
            icon: MkIcons.lightning,
            label: t('New flash sale'),
          ),
        ],
      ),
    );
    if (mounted && type != null && m.can('create')) {
      context.push('/shop/promotions/new/$type');
    }
  }

  Future<void> menu(OrderData r) async {
    final action = await showMkSheet<String>(
      context,
      title: t('Promotion actions'),
      layout: MkSheetLayout.menu,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (m.can('update'))
            MkSheetAction(
              value: 'edit',
              icon: MkIcons.edit,
              label: "${t('Edit')} ${r['name']}",
            ),
          if (m.can('delete'))
            MkSheetAction(
              value: 'delete',
              icon: MkIcons.delete,
              destructive: true,
              label: "${t('Delete')} ${r['name']}",
            ),
        ],
      ),
    );
    if (!mounted) return;
    if (action == 'edit') edit(r['id']);
    if (action == 'delete') await confirm(row: r);
  }

  String bulkLabel(bool publish, bool ids, {bool confirm = false}) => t(
    ids
        ? (publish ? 'Publish selected' : 'Unpublish selected')
        : confirm
        ? (publish ? 'Publish all' : 'Unpublish all')
        : (publish ? 'Publish all filtered' : 'Unpublish all filtered'),
  );
  Future<void> confirm({OrderData? row, bool publish = false}) async {
    if (saving) return;
    final ids = row != null ? <int>[row['id']] : selected.toList();
    final byId = ids.isNotEmpty;
    final query = data.query;
    final count = byId ? ids.length : list.total ?? list.items.length;
    final title = m.contacts
        ? 'Delete contact'
        : m.promo
        ? 'Delete promotions'
        : byId
        ? (publish
              ? 'Publish selected products'
              : 'Unpublish selected products')
        : publish
        ? 'Publish all filtered products'
        : 'Unpublish all filtered products';
    final epoch = m.epoch;
    String? failure;
    await showMkSheet<void>(
      context,
      title: t(title),
      child: StatefulBuilder(
        builder: (sheet, change) {
          Future<void> run() async {
            if (saving || epoch != m.epoch) return;
            setState(() => saving = true);
            change(() => failure = null);
            try {
              final bool saved;
              if (m.catalog) {
                saved = await m.write(
                  sheet,
                  '$publications/bulk${byId ? '' : '?${Uri(queryParameters: query).query}'}',
                  method: 'PUT',
                  action: 'update',
                  body: {'published': publish, if (byId) 'product_ids': ids},
                );
              } else if (m.contacts) {
                saved = await m.write(
                  sheet,
                  '$publicContacts/${ids.single}',
                  method: 'DELETE',
                  action: 'delete',
                );
              } else {
                saved = await m.write(
                  sheet,
                  '$promotions/bulk-delete',
                  method: 'POST',
                  action: 'delete',
                  body: {'ids': ids},
                );
              }
              if (saved && mounted && epoch == m.epoch) {
                selected.removeAll(ids);
                if (sheet.mounted) Navigator.pop(sheet);
                await data.refresh();
              }
            } catch (e) {
              if (sheet.mounted) change(() => failure = e.toString());
            } finally {
              if (mounted) setState(() => saving = false);
              if (sheet.mounted) change(() {});
            }
          }

          return PopScope(
            canPop: !saving,
            child: MkStack(
              children: [
                Text(
                  m.contacts
                      ? _contactName(row!)
                      : "$count ${t(m.promo
                            ? 'selected promotions'
                            : byId
                            ? 'selected products'
                            : 'matching products')}",
                  style: _strong,
                ),
                Text(
                  t(
                    m.contacts
                        ? 'This contact will be removed from your customer shop.'
                        : m.promo
                        ? 'Customers will no longer be able to use these promotions. Existing order discounts are preserved.'
                        : byId
                        ? 'Only the selected products will change. Existing orders keep their product snapshots.'
                        : 'This affects all matching products. Existing orders keep their product snapshots.',
                  ),
                ),
                if (m.catalog && !byId) ...[
                  for (final e in {
                    t('Search'): data.search.isEmpty
                        ? t('All products')
                        : data.search,
                    t('Category'): query['category'] == ''
                        ? t('All categories')
                        : query['category']!,
                    for (final f in productFilters.entries)
                      t(f.value.$1): t(f.value.$2[query[f.key]]!),
                  }.entries)
                    Row(
                      children: [
                        Expanded(child: _small(context, e.key)),
                        Expanded(
                          child: Text(e.value, textAlign: TextAlign.end),
                        ),
                      ],
                    ),
                ],
                if (failure != null)
                  MkNotice(message: failure!, tone: MkTone.danger),
                Row(
                  children: [
                    Expanded(
                      child: MkButton(
                        label: t('Cancel'),
                        variant: MkButtonVariant.cancel,
                        onPressed: saving ? null : () => Navigator.pop(sheet),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: MkButton(
                        label: m.catalog
                            ? bulkLabel(publish, byId, confirm: true)
                            : t('Delete'),
                        variant: m.catalog
                            ? MkButtonVariant.primary
                            : MkButtonVariant.danger,
                        busy: saving,
                        onPressed: saving ? null : run,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  String _contactName(OrderData r) => (r['label'] ?? '').toString().isEmpty
      ? t(platforms[r['platform']] ?? r['platform'])
      : r['label'];

  Widget contact(OrderData r, bool table) {
    final icon = switch (r['platform']) {
      'phone' => MkIcons.phone,
      'email' => MkIcons.envelope,
      'instagram' => MkIcons.camera,
      'youtube' || 'tiktok' => MkIcons.videoCamera,
      'telegram' => MkIcons.chat,
      'viber' || 'whatsapp' => MkIcons.deviceMobile,
      _ => MkIcons.translate,
    };
    final actions = <Widget>[
      if (m.can('update'))
        IconButton(
          tooltip: "${t('Edit')} ${_contactName(r)}",
          onPressed: () => edit(r['id']),
          icon: const MkIcon(MkIcons.edit, size: 19),
        ),
      if (m.can('delete'))
        IconButton(
          tooltip: "${t('Delete')} ${_contactName(r)}",
          onPressed: () => confirm(row: r),
          color: Theme.of(context).colorScheme.error,
          icon: const MkIcon(MkIcons.delete, size: 20),
        ),
    ];
    if (table) {
      return _table.row(
        context,
        cells: [
          Text(t(platforms[r['platform']] ?? r['platform']), style: _strong),
          Text(r['label'] ?? ''),
          Text(r['value'] ?? ''),
          Wrap(children: actions),
        ],
      );
    }
    return MkPanel(
      child: Row(
        children: [
          _tileIcon(context, icon, size: 36),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            t(platforms[r['platform']] ?? r['platform']),
                            style: _strong,
                          ),
                          if ((r['label'] ?? '') != '')
                            _small(context, r['label']),
                        ],
                      ),
                    ),
                    ...actions,
                  ],
                ),
                Text(r['value'] ?? ''),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget publication(OrderData r) {
    final update = m.can('update');
    final product = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(r['name'], style: _strong),
        _small(context, r['category'] ?? r['base_unit'] ?? ''),
        const SizedBox(height: 4),
        _stockBadge(m, r),
      ],
    );
    final pricing = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          "${_price(m, r)}${r[r['unit'] == 'purchase' ? 'purchase_price' : 'base_price'] == null ? '' : ' / ${_unit(r)}'}",
          style: _strong,
        ),
        _small(
          context,
          "${t('Online price')} (${r['price_type'] ?? 'Retail'})",
        ),
        const SizedBox(height: 4),
        _publicationBadge(m, shopFlag(r['published'])),
      ],
    );
    return MkPanel(
      padding: const EdgeInsets.only(right: 8, top: 10, bottom: 10),
      child: Row(
        children: [
          if (update) select(r) else const SizedBox(width: 10),
          Expanded(
            child: Semantics(
              button: update,
              label: update
                  ? "${t('Edit publication for')} ${r['name']}"
                  : null,
              child: InkWell(
                onTap: update && !saving ? () => edit(r['id']) : null,
                child: LayoutBuilder(
                  builder: (context, box) {
                    final narrow =
                        box.maxWidth < 274 ||
                        MediaQuery.textScalerOf(context).scale(13) > 16;
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _productImage(m, r, size: narrow ? 40 : 48),
                        const SizedBox(width: 8),
                        if (narrow)
                          Expanded(child: MkStack(children: [product, pricing]))
                        else ...[
                          Expanded(child: product),
                          const SizedBox(width: 6),
                          Expanded(child: pricing),
                        ],
                        if (update) const MkIcon(MkIcons.edit, size: 16),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget promotion(OrderData r, bool table) {
    final flash = r['type'] == 'flash_sale';
    final used = r[flash ? 'used_quantity' : 'used_count'] ?? 0,
        limit = r[flash ? 'quantity_limit' : 'usage_limit'];
    String date(String k) =>
        _reportDate(_scheduleLocal(m, r[k], m.timezone).split('T').first);
    final from = date('starts_at'), to = date('ends_at');
    final schedule = from.isNotEmpty && to.isNotEmpty
        ? '$from – $to'
        : from.isNotEmpty
        ? "${t('From')} $from"
        : to.isNotEmpty
        ? "${t('Until')} $to"
        : t('No time restriction');
    final stats = [
      (
        'Discount',
        r['discount_type'] == 'percentage'
            ? "${r['discount_value']}%"
            : saleMoney(
                saleNumber(r['discount_value']),
                r['currency'] ?? m.currency,
              ),
      ),
      ('Schedule', schedule),
      (
        'Used',
        "$used${limit == null ? '' : ' / $limit'}${flash && r['unit'] != null ? ' ${r['unit']}' : ''}",
      ),
    ];
    if (table) {
      return _table.row(
        context,
        selected: selected.contains(r['id']),
        action: m.can('update') || m.can('delete')
            ? IconButton(
                tooltip: "${t('Actions for')} ${r['name']}",
                onPressed: saving ? null : () => menu(r),
                icon: const MkIcon(MkIcons.dotsThreeBold),
              )
            : null,
        cells: [
          Row(
            children: [
              if (m.can('delete')) select(r),
              Expanded(
                child: MkStack(
                  gap: MkSpace.xs,
                  children: [
                    Text(
                      flash ? r['name'] : r['code'] ?? r['name'],
                      style: _strong,
                    ),
                    if (!flash && r['name'] != r['code'])
                      _small(context, r['name']),
                    _small(context, t(flash ? 'Flash sale' : 'Coupon')),
                    if (r['product_name'] != null)
                      _small(context, r['product_name']),
                  ],
                ),
              ),
            ],
          ),
          _promotionStatus(m, r),
          for (final stat in stats) Text(stat.$2),
        ],
      );
    }
    return MkPanel(
      child: MkStack(
        gap: 12,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (m.can('delete')) select(r),
              _promotionIcon(context, flash),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      flash ? r['name'] : r['code'] ?? r['name'],
                      style: _strong,
                    ),
                    if (!flash && r['name'] != r['code'])
                      _small(context, r['name']),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 4,
                      runSpacing: 4,
                      children: [
                        MkBadge(
                          t(flash ? 'Flash sale' : 'Coupon'),
                          tone: flash ? MkTone.warning : MkTone.success,
                        ),
                        _promotionStatus(m, r),
                      ],
                    ),
                  ],
                ),
              ),
              if (m.can('update') || m.can('delete'))
                IconButton(
                  tooltip: "${t('Actions for')} ${r['name']}",
                  onPressed: () => menu(r),
                  icon: const MkIcon(MkIcons.dotsThreeBold),
                ),
            ],
          ),
          if (MediaQuery.textScalerOf(context).scale(12) > 16)
            for (final e in stats) Text('${t(e.$1)} · ${e.$2}')
          else
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, e) in stats.indexed) ...[
                    if (i > 0) const VerticalDivider(width: 16),
                    Expanded(
                      flex: [9, 14, 7][i],
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _small(context, t(e.$1)),
                          Text(
                            e.$2,
                            style: i == 0
                                ? _strong
                                : Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          if (r['product_name'] != null) _small(context, r['product_name']),
        ],
      ),
    );
  }

  Widget header() {
    final rows = list.items,
        all = rows.isNotEmpty && rows.every((r) => selected.contains(r['id'])),
        partial = !all && rows.any((r) => selected.contains(r['id']));
    if (m.contacts) {
      return MkPanel(
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 8,
          children: [
            Text("${list.total ?? 0} ${t('of 100 contacts')}"),
            _small(context, t('You can add up to 100 contacts.')),
          ],
        ),
      );
    }
    if (m.promo) {
      return _small(
        context,
        list.total == null
            ? t('Loading promotions...')
            : "${list.total} ${t('promotions')}",
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: _small(
                context,
                list.total == null
                    ? t('Products')
                    : "${list.total} ${t('products')}",
              ),
            ),
            Flexible(
              child: _small(
                context,
                list.total == null || m.published == null
                    ? t('Online publication')
                    : "${m.published} ${t('published')}",
              ),
            ),
          ],
        ),
        if (m.can('update'))
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              InkWell(
                onTap: rows.isEmpty || saving ? null : () => selectLoaded(!all),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Checkbox(
                      tristate: true,
                      value: partial ? null : all,
                      onChanged: rows.isEmpty || saving
                          ? null
                          : (_) => selectLoaded(!all),
                    ),
                    Flexible(child: Text(t('Select loaded products'))),
                  ],
                ),
              ),
              if (selected.isNotEmpty) clear(),
            ],
          ),
      ],
    );
  }

  Widget bottom() {
    final ids = selected.isNotEmpty;
    final disabled =
        saving ||
        !ids &&
            (list.items.isEmpty ||
                list.loading ||
                list.refreshing ||
                list.error != null ||
                search.text.trim() != data.search);
    final small = MediaQuery.sizeOf(context).height < 530;
    return Material(
      color: Theme.of(context).colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        child: m.catalog
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    "${ids ? selected.length : list.total ?? 0} ${t(ids ? 'selected products' : 'matching products')}",
                    style: _strong,
                  ),
                  if (!small)
                    _small(
                      context,
                      t(
                        ids
                            ? 'Only selected products, including selections in other filters'
                            : 'All filtered results, including unloaded products',
                      ),
                    ),
                  Row(
                    children: [
                      for (final publish in [false, true]) ...[
                        if (publish) const SizedBox(width: 8),
                        Expanded(
                          child: MkButton(
                            label: bulkLabel(publish, ids),
                            variant: publish
                                ? MkButtonVariant.primary
                                : MkButtonVariant.secondary,
                            onPressed: disabled
                                ? null
                                : () => confirm(publish: publish),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              )
            : Row(
                children: [
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "${selected.length} ${t('selected')}",
                          style: _strong,
                        ),
                        Wrap(
                          spacing: 8,
                          children: [
                            TextButton(
                              style: TextButton.styleFrom(
                                tapTargetSize: MaterialTapTargetSize.padded,
                              ),
                              onPressed: saving || list.items.isEmpty
                                  ? null
                                  : () => selectLoaded(true),
                              child: Text(t('Select loaded promotions')),
                            ),
                            clear(),
                          ],
                        ),
                        if (!small)
                          _small(
                            context,
                            t(
                              'Selection is retained across filters. Select up to 1,000 promotions.',
                            ),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: "${t('Delete selected')} (${selected.length})",
                    onPressed: saving ? null : () => confirm(),
                    color: Theme.of(context).colorScheme.error,
                    icon: const MkIcon(MkIcons.delete),
                  ),
                ],
              ),
      ),
    );
  }

  MkRecordTable get _table => m.contacts
      ? const MkRecordTable(
          [('Platform', 3), ('Label', 3), ('Contact', 6), ('Actions', 3)],
          actions: false,
          minWidth: AppLayout.tablet + 2 * MkSpace.pageEdge,
        )
      : m.promo
      ? const MkRecordTable([
          ('Promotion', 5),
          ('Status', 3),
          ('Discount', 3),
          ('Schedule', 4),
          ('Used', 3),
        ], minWidth: AppLayout.tablet + 2 * MkSpace.pageEdge)
      : const MkRecordTable([
          ('Product', 6),
          ('Category', 3),
          ('Stock', 3),
          ('Online price', 4),
          ('Status', 3),
        ], minWidth: AppLayout.tablet + 2 * MkSpace.pageEdge);
  @override
  Widget build(BuildContext context) => _table.layout(_catalog);
  Widget _catalog(bool table) => ListenableBuilder(
    listenable: Listenable.merge([list, m.c.w, m.c.w.auth]),
    builder: (context, _) {
      final create = !m.catalog && m.can('create');
      final filtered = data.search.isNotEmpty || data.count > 0;
      return Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                MkRefreshIndicator(
                  onRefresh: () async {
                    await Future.wait([m.c.w.refresh(), data.refresh()]);
                  },
                  child: MkSearchList.separated(
                    afterSearch: data.count > 0
                        ? MkActiveFilters(
                            data.filters,
                            apply,
                            defaults: data.defaults,
                          )
                        : null,
                    localShortcut: true,
                    search: m.contacts
                        ? null
                        : Row(
                            children: [
                              Expanded(
                                child: MkSearchField(
                                  controller: search,
                                  label: t(
                                    m.catalog
                                        ? 'Search products'
                                        : 'Search promotions',
                                  ),
                                  maxLength: m.catalog ? 255 : 120,
                                  clearLabel: t(
                                    m.catalog
                                        ? 'Clear product search'
                                        : 'Clear promotion search',
                                  ),
                                  onChanged: changed,
                                  onSubmitted: (_) => apply(),
                                  onClear: () => changed(''),
                                ),
                              ),
                              const SizedBox(width: 8),
                              MkFilterButton(
                                label: t('Filters'),
                                count: data.count,
                                onPressed: filter,
                              ),
                            ],
                          ),
                    controller: scroll,
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.fromLTRB(
                      14,
                      m.contacts ? 12 : 0,
                      14,
                      create ? 82 : 12,
                    ),
                    itemCount: list.items.length + 2,
                    separatorBuilder: (_, _) => table
                        ? const SizedBox.shrink()
                        : const SizedBox(height: MkSpace.listGap),
                    itemBuilder: (context, i) {
                      if (i == 0) {
                        return MkStack(
                          children: [
                            header(),
                            if (table && list.items.isNotEmpty) _table.header(),
                          ],
                        );
                      }
                      if (i > list.items.length) {
                        return _shopListFooter(
                          context,
                          list,
                          t,
                          _shopEmpty(
                            t,
                            m.catalog
                                ? MkIcons.product
                                : m.promo
                                ? MkIcons.tag
                                : MkIcons.phone,
                            m.catalog
                                ? (filtered
                                      ? 'No matching products.'
                                      : 'No products yet')
                                : m.promo
                                ? (filtered
                                      ? 'No matching promotions.'
                                      : 'No promotions yet')
                                : 'No contacts yet.',
                            m.catalog
                                ? 'Active products will appear here for online publication.'
                                : m.promo
                                ? 'Coupons and flash sales will appear here.'
                                : 'Add public contact details for your customer shop.',
                            clear: filtered
                                ? () {
                                    search.clear();
                                    apply(Map.of(data.defaults));
                                  }
                                : null,
                            action: create
                                ? MkButton(
                                    label: t(
                                      m.contacts
                                          ? 'Add contact'
                                          : 'Add promotion',
                                    ),
                                    onPressed: saving ? null : add,
                                  )
                                : null,
                          ),
                          m.catalog
                              ? 'Retry products'
                              : m.promo
                              ? 'Retry promotions'
                              : 'Retry',
                        );
                      }
                      final r = list.items[i - 1];
                      if (table && m.catalog) {
                        final update = m.can('update');
                        void open() => edit(r['id']);
                        return KeyedSubtree(
                          key: ValueKey('${m.section.id}-${r['id']}'),
                          child: _table.row(
                            context,
                            onTap: update && !saving ? open : null,
                            selected: selected.contains(r['id']),
                            action: update
                                ? IconButton(
                                    tooltip:
                                        "${t('Edit publication for')} ${r['name']}",
                                    onPressed: saving ? null : open,
                                    icon: const MkIcon(MkIcons.edit),
                                  )
                                : null,
                            cells: [
                              Row(
                                children: [
                                  if (update) select(r),
                                  _productImage(m, r, size: 36),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(r['name'], style: _strong),
                                  ),
                                ],
                              ),
                              Text(r['category'] ?? r['base_unit'] ?? ''),
                              _stockBadge(m, r),
                              MkStack(
                                children: [
                                  Text(_price(m, r)),
                                  _small(
                                    context,
                                    "${r['price_type'] ?? 'Retail'} / ${_unit(r)}",
                                  ),
                                ],
                              ),
                              _publicationBadge(m, shopFlag(r['published'])),
                            ],
                          ),
                        );
                      }
                      return KeyedSubtree(
                        key: ValueKey('${m.section.id}-${r['id']}'),
                        child: m.catalog
                            ? publication(r)
                            : m.promo
                            ? promotion(r, table)
                            : contact(r, table),
                      );
                    },
                  ),
                ),
                if (create)
                  Positioned(
                    right: 16,
                    bottom: 16,
                    child: MkToolbarItem(
                      action: true,
                      child: MkAddButton(
                        tooltip: t(
                          m.contacts ? 'Add contact' : 'Add promotion',
                        ),
                        onPressed:
                            saving ||
                                m.contacts &&
                                    (list.total == null || list.total! >= 100)
                            ? null
                            : add,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (MediaQuery.viewInsetsOf(context).bottom == 0 &&
              (m.catalog && m.can('update') ||
                  m.promo && selected.isNotEmpty && m.can('delete')))
            bottom(),
        ],
      );
    },
  );
}
