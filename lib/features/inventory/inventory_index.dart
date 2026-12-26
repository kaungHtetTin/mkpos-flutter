import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../core/ui/mk_ui.dart';
import '../../core/ui/reference_icon.dart';
import '../../core/theme/sell_theme.dart';
import '../../core/theme/filter_theme.dart';
import '../../core/theme/navigation_theme.dart';
import '../../core/network/paged_controller.dart';
import '../sell/sale_models.dart';
import '../sell/sell_widgets.dart';
import '../sell/sell_overlays.dart';
import 'inventory_controller.dart';
import 'inventory_widgets.dart';
import 'inventory_models.dart';

class InventoryIndex extends StatefulWidget {
  final InventoryController controller;
  const InventoryIndex({super.key, required this.controller});
  @override
  State<InventoryIndex> createState() => _InventoryIndexState();
}

class _InventoryIndexState extends State<InventoryIndex> {
  InventoryController get c => widget.controller;
  final search = TextEditingController(), scroll = ScrollController();
  Timer? debounce;
  bool selecting = false;
  final selected = <int, Map<String, dynamic>>{};
  @override
  void initState() {
    super.initState();
    search.text = c.search;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(c.ensureLoaded());
    });
    scroll.addListener(() {
      if (scroll.position.extentAfter < 300 && c.list.error == null) {
        unawaited(c.list.loadMore());
      }
    });
  }

  @override
  void dispose() {
    debounce?.cancel();
    search.dispose();
    scroll.dispose();
    super.dispose();
  }

  void clearSelection({bool finish = false}) {
    final previous = Map.of(selected);
    setState(() {
      selecting = !finish;
      selected.clear();
    });
    if (previous.isEmpty) return;
    offerUndo(context, 'Selection cleared', () {
      if (!mounted || c.mutating || selected.isNotEmpty) return;
      setState(() {
        selecting = true;
        for (final row in c.list.items) {
          final id = (row['id'] as num).toInt();
          if (previous.containsKey(id)) selected[id] = row;
        }
      });
    });
  }

  void open(Map<String, dynamic> row, String action) {
    c.records[(row['id'] as num).toInt()] = row;
    context.push('/products/${row['id']}/$action');
  }

  Future<void> delete(List<Map<String, dynamic>> rows) async {
    if (c.mutating || !c.can('products.delete')) return;
    final confirmed = await showMkConfirmation(
      context,
      title: rows.length == 1 ? 'Delete product?' : 'Delete selected products?',
      message:
          '${rows.map((r) => r['name']).join(', ')}\nThis removes products from the active list while preserving linked history.',
      confirmLabel: 'Delete',
      danger: true,
    );
    if (!confirmed || !mounted) return;
    try {
      final ids = rows.map((r) => (r['id'] as num).toInt()).toList();
      final result = await inventoryAction(
        context,
        (pin) => c.mutation(
          rows.length == 1 ? '/products/${ids.first}' : '/products/bulk-delete',
          rows.length == 1 ? 'DELETE' : 'POST',
          rows.length == 1 ? {} : {'ids': ids},
          pin: pin,
        ),
      );
      if (result == null || !mounted) return;
      final deleted = result is Map && result['deleted_ids'] is List
          ? (result['deleted_ids'] as List)
                .map((id) => (id as num).toInt())
                .toList()
          : ids;
      await c.deleted(deleted);
      if (!mounted) return;
      setState(() => selected.removeWhere((id, _) => deleted.contains(id)));
      showMkSnackBar(
        context,
        result is Map && (result['skipped_count'] ?? 0) > 0
            ? 'Some products are reserved by online orders and were not deleted.'
            : 'Product deleted',
      );
    } catch (e) {
      if (mounted) showMkSnackBar(context, e.toString(), tone: MkTone.danger);
    }
  }

  Future<void> actions(
    BuildContext sheetContext,
    Map<String, dynamic> row,
  ) async {
    final action = await showMkSheet<String>(
      sheetContext,
      localizeTitle: false,
      title: row['name'].toString(),
      layout: MkSheetLayout.menu,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (c.can('products.adjust_stock'))
            const MkSheetAction(
              value: 'stock',
              icon: MkIcons.refresh,
              label: 'Stock',
            ),
          if (c.can('products.update'))
            const MkSheetAction(
              value: 'edit',
              icon: MkIcons.edit,
              label: 'Edit product',
            ),
          if ((row['barcode'] ?? '').toString().trim().isNotEmpty)
            const MkSheetAction(
              value: 'barcode',
              icon: MkIcons.printer,
              label: 'Print barcode',
            ),
          const MkSheetAction(
            value: 'details',
            icon: MkIcons.info,
            label: 'Product details',
          ),
          if (c.can('products.delete')) ...[
            const Divider(height: 1),
            const MkSheetAction(
              value: 'delete',
              icon: MkIcons.delete,
              label: 'Delete product',
              destructive: true,
            ),
          ],
        ],
      ),
    );
    if (!mounted || action == null) return;
    if (action == 'barcode') {
      context.push('/products/barcodes/${row['id']}');
    } else if (action == 'delete') {
      await delete([row]);
    } else if (action == 'details') {
      c.records[(row['id'] as num).toInt()] = row;
      context.push('/products/${row['id']}');
    } else {
      open(row, action);
    }
  }

  Future<void> scan() async {
    final code = await showSellBarcodeScanner(context);
    if (code == null || !mounted) return;
    search.text = code;
    await c.filters(text: code);
  }

  static const _table = MkRecordTable(
    [
      ('Product', 33),
      ('SKU', 16),
      ('Category', 16),
      ('Stock', 17),
      ('Selling price', 18),
    ],
    numeric: {3, 4},
    fitWidth: true,
    minWidth: 640,
  );

  @override
  Widget build(BuildContext context) => _table.layout(_list);

  Widget _list(bool table) => Theme(
    data: MkSellStyle.theme(Theme.of(context)),
    child: ListenableBuilder(
      listenable: c,
      builder: (context, _) => Stack(
        children: [
          MkRefreshIndicator(
            onRefresh: c.refresh,
            child: MkResults(
              filters: (c.category, c.stock, c.sort),
              count: c.list.items.length,
              child: CustomScrollView(
                key: const PageStorageKey('inventory-list'),
                controller: scroll,
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverPadding(
                    padding: MkSpace.pagePadding,
                    sliver: SliverToBoxAdapter(
                      child: MkStack(
                        gap: MkSpace.md,
                        children: [
                          if (c.notice != null)
                            MkNotice(
                              message: c.notice!,
                              onDismiss: () => setState(() => c.notice = null),
                            ),
                          if (c.error != null && c.list.items.isNotEmpty)
                            MkNotice(message: c.error!, tone: MkTone.danger),
                          MkMetricPair(
                            stackForLargeText: false,
                            MkMetricCard(
                              icon: const MkReferenceIcon('package', size: 19),
                              label: 'Total products',
                              value: (c.summary['total_products'] ?? 0)
                                  .toString(),
                              tone: MkTone.primary,
                            ),
                            MkMetricCard(
                              icon: const MkIcon(MkIcons.warning),
                              label: 'Low stock items',
                              value: (c.summary['low_stock'] ?? 0).toString(),
                              tone: MkTone.warning,
                              onTap: () => showInventoryStockList(context, c),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  MkFloatingSearch(
                    child: CatalogSearch(
                      controller: search,
                      recent: c.workspace.recentProducts,
                      choose: (q) {
                        debounce?.cancel();
                        c.filters(text: q);
                      },
                      filters: [
                        if (c.category.isNotEmpty)
                          (c.category, () => c.filters(category: '')),
                        if (c.stock != 'all')
                          (
                            context.tr(
                              const {
                                    'low_stock': 'Low stock',
                                    'in_stock': 'In stock',
                                    'out_of_stock': 'Out of stock',
                                  }[c.stock] ??
                                  c.stock,
                            ),
                            () => c.filters(stock: 'all'),
                          ),
                        if (c.sort != 'name_asc')
                          (
                            context.tr('Name Z-A'),
                            () => c.filters(sort: 'name_asc'),
                          ),
                      ],
                      clear: () => c.filters(
                        category: '',
                        stock: 'all',
                        sort: 'name_asc',
                      ),
                      row: Row(
                        children: [
                          Expanded(
                            child: MkProductSearchField(
                              key: const ValueKey('inventory-search'),
                              label: 'Search products',
                              controller: search,
                              onScan: scan,
                              onChanged: (v) {
                                debounce?.cancel();
                                debounce = Timer(
                                  const Duration(milliseconds: 300),
                                  () {
                                    c.workspace.rememberProduct(v);
                                    c.filters(text: v);
                                  },
                                );
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          MkFilterButton(
                            label: 'Filter products',
                            count:
                                (c.category.isNotEmpty ? 1 : 0) +
                                (c.stock != 'all' ? 1 : 0) +
                                (c.sort != 'name_asc' ? 1 : 0),
                            onPressed: () => showInventoryFilters(context, c),
                          ),
                          IconButton(
                            tooltip: context.tr(
                              selecting ? 'Done selecting' : 'Select products',
                            ),
                            onPressed: c.mutating
                                ? null
                                : () => clearSelection(finish: selecting),
                            icon: MkIcon(
                              selecting ? MkIcons.close : MkIcons.listChecks,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(
                      MkSpace.pageEdge,
                      0,
                      MkSpace.pageEdge,
                      12,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: MkStack(
                        children: [
                          if (selecting)
                            Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 8,
                              children: [
                                TextButton(
                                  onPressed: c.mutating
                                      ? null
                                      : () {
                                          if (selected.length ==
                                              c.list.items.length) {
                                            clearSelection();
                                            return;
                                          }
                                          setState(() {
                                            for (final row in c.list.items.take(
                                              1000,
                                            )) {
                                              selected[(row['id'] as num)
                                                      .toInt()] =
                                                  row;
                                            }
                                          });
                                        },
                                  child: const MkLabel('Select loaded'),
                                ),
                                MkLabel('${selected.length} selected'),
                                if (c.can('products.delete'))
                                  MkButton(
                                    label: 'Delete selected',
                                    variant: MkButtonVariant.danger,
                                    onPressed: selected.isEmpty || c.mutating
                                        ? null
                                        : () =>
                                              delete(selected.values.toList()),
                                  ),
                              ],
                            )
                          else
                            MkLabel(
                              '${c.list.total ?? c.list.items.length} products',
                              style: Theme.of(context).textTheme.labelMedium
                                  ?.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  if (c.list.refreshing || c.loading && c.list.items.isEmpty)
                    const SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: MkSpace.pageEdge,
                        ),
                        child: MkLoadingState(),
                      ),
                    ),
                  if (table && c.list.items.isNotEmpty)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: MkSpace.pageEdge,
                        ),
                        child: _table.header(),
                      ),
                    ),
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: MkSpace.pageEdge,
                    ),
                    sliver: SliverList.builder(
                      itemCount: c.list.items.length,
                      itemBuilder: (context, index) {
                        final row = c.list.items[index],
                            id = (row['id'] as num).toInt(),
                            state = inventoryStockStatus(row);
                        final prices = inventoryPrices(row);
                        final colors = Theme.of(context).colorScheme;
                        final imageSize = table
                            ? AppLayout.touchTarget
                            : MkSellStyle.productImageSize(context);
                        final check = selecting
                            ? Checkbox(
                                value: selected.containsKey(id),
                                onChanged: c.mutating
                                    ? null
                                    : (v) => setState(() {
                                        if (v == true &&
                                            selected.length < 1000) {
                                          selected[id] = row;
                                        } else {
                                          selected.remove(id);
                                        }
                                      }),
                              )
                            : null;
                        final menu = selecting
                            ? null
                            : IconButton(
                                key: ValueKey('inventory-actions-$id'),
                                tooltip: context.tr(
                                  'Actions for ${row['name']}',
                                ),
                                onPressed: c.mutating
                                    ? null
                                    : () => actions(context, row),
                                icon: MkReferenceIcon(
                                  'ellipsis-vertical',
                                  color: colors.onSurfaceVariant,
                                ),
                              );
                        final photo = HeroMode(
                          enabled: !MediaQuery.disableAnimationsOf(context),
                          child: Hero(
                            tag: ('inventory-photo', row['id']),
                            child: SellPhoto(
                              controller: c.sell,
                              product: row,
                              width: imageSize,
                              height: imageSize,
                            ),
                          ),
                        );
                        final warning =
                            prices.any(
                              (p) =>
                                  saleNumber(p['price']) <
                                  saleNumber(row['cost']),
                            )
                            ? Padding(
                                padding: const EdgeInsets.only(top: MkSpace.sm),
                                child: MkLabel(
                                  'Selling price below cost',
                                  style: Theme.of(context).textTheme.labelSmall
                                      ?.copyWith(color: colors.error),
                                ),
                              )
                            : null;
                        final name = Text(
                          row['name'].toString(),
                          style: MkSellStyle.productTitle,
                        );
                        final sku = Text(
                          (row['sku'] ?? '').toString().isEmpty
                              ? context.tr('No SKU')
                              : row['sku'].toString(),
                          style: MkSellStyle.small.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        );
                        final price = ProductPriceLine(
                          price: prices.isEmpty
                              ? null
                              : saleMoney(
                                  saleNumber(prices.first['price']),
                                  c.currency,
                                ),
                          unit: (row['base_unit'] ?? 'Unit').toString(),
                        );
                        final badge = MkBadge(
                          '${quantityLabel(saleNumber(row['stock']))} ${context.tr(state)}',
                          tone: mkStatusTone(state),
                        );
                        void openProduct() {
                          c.records[id] = row;
                          context.push('/products/$id');
                        }

                        final openActions = selecting || c.mutating
                            ? null
                            : () => actions(context, row);
                        if (table) {
                          return _table.row(
                            context,
                            selected: selected.containsKey(id),
                            onTap: selecting ? null : openProduct,
                            onActions: openActions,
                            action: check ?? menu,
                            cells: [
                              Row(
                                children: [
                                  photo,
                                  const SizedBox(width: MkSpace.sm),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [name, ?warning],
                                    ),
                                  ),
                                ],
                              ),
                              sku,
                              Text(
                                (row['category'] ?? '')
                                        .toString()
                                        .trim()
                                        .isEmpty
                                    ? '?'
                                    : row['category'].toString(),
                              ),
                              badge,
                              price,
                            ],
                          );
                        }
                        return MkMotion(
                          value: id,
                          effect: MkEffect.row,
                          child: Padding(
                            padding: const EdgeInsets.only(
                              bottom: MkSpace.listGap,
                            ),
                            child: RecordActions(
                              open: openActions,
                              tap: selecting ? null : openProduct,
                              child: Card(
                                color: selected.containsKey(id)
                                    ? MkSurfaceStyle.selectedFill(colors)
                                    : null,
                                shape: selected.containsKey(id)
                                    ? MkSurfaceStyle.selectedShape(colors)
                                    : null,
                                child: Padding(
                                  padding: MkSpace.cardPadding,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          ?check,
                                          photo,
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: MkStack(
                                              gap: MkSpace.labelGap,
                                              children: [
                                                name,
                                                sku,
                                                price,
                                                Align(
                                                  alignment:
                                                      Alignment.centerLeft,
                                                  child: badge,
                                                ),
                                              ],
                                            ),
                                          ),
                                          ?menu,
                                        ],
                                      ),
                                      ?warning,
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
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(
                      MkSpace.pageEdge,
                      0,
                      MkSpace.pageEdge,
                      90,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: MkStack(
                        children: [
                          if (c.error != null &&
                              c.list.items.isEmpty &&
                              !c.loading &&
                              !c.list.refreshing)
                            MkEmptyState.failure(
                              message: c.error!,
                              retryLabel: 'Retry inventory',
                              onRetry: c.ready ? c.refresh : c.ensureLoaded,
                            )
                          else if (!c.loading || c.list.items.isNotEmpty)
                            InventoryListFooter(
                              list: c.list,
                              empty:
                                  c.search.trim().isNotEmpty ||
                                      c.category.isNotEmpty ||
                                      c.stock != 'all'
                                  ? MkEmptyState.filtered(
                                      title: 'No matching products',
                                      icon: MkIcons.product,
                                      onClear: () {
                                        debounce?.cancel();
                                        search.clear();
                                        c.filters(
                                          text: '',
                                          category: '',
                                          stock: 'all',
                                          sort: 'name_asc',
                                        );
                                      },
                                    )
                                  : MkEmptyState(
                                      title: 'No products yet',
                                      message: 'Your stock and selling prices will appear here.',
                                      icon: MkIcons.product,
                                      action:
                                          c.can('products.create') && !selecting
                                          ? MkButton(
                                              label: 'Add product',
                                              onPressed: () =>
                                                  context.push('/products/new'),
                                            )
                                          : null,
                                    ),
                            ),

                          if (c.error != null && c.list.items.isNotEmpty)
                            MkButton(
                              label: 'Retry inventory',
                              onPressed: c.ready ? c.refresh : c.ensureLoaded,
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (c.can('products.create') && !selecting)
            Positioned(
              right: 16,
              bottom: 16,
              child: MkToolbarItem(
                action: true,
                child: MkAddButton(
                  tooltip: context.tr('Add product'),
                  onPressed: () => context.push('/products/new'),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

Future<void> showInventoryFilters(
  BuildContext context,
  InventoryController c,
) async {
  var category = c.category, stock = c.stock, sort = c.sort;
  final identity = c.workspace.identity;
  final reset = await showMkFilterDrawer(
    context,
    RawDialogRoute<bool>(
      barrierDismissible: true,
      barrierLabel: 'Close filters',
      barrierColor: Colors.black54,
      pageBuilder: (context, _, _) => ListenableBuilder(
        listenable: c,
        builder: (context, _) => Align(
          alignment: Alignment.centerRight,
          child: SizedBox(
            width: MkNavigationStyle.drawerWidth(
              MediaQuery.sizeOf(context).width,
            ),
            child: Material(
              child: SafeArea(
                child: Theme(
                  data: MkFilterStyle.theme(Theme.of(context)),
                  child: StatefulBuilder(
                    builder: (context, setLocal) => Column(
                      children: [
                        Padding(
                          padding: MkFilterStyle.headerPadding,
                          child: Row(
                            children: [
                              Expanded(
                                child: MkLabel(
                                  'Filters',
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
                          child: SingleChildScrollView(
                            padding: MkFilterStyle.bodyPadding,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                MkFilterChoices(
                                  label: 'Category',
                                  value: category,
                                  options: {
                                    '': 'All categories',
                                    for (final name in c.categories) name: name,
                                  },
                                  onChanged: (v) =>
                                      setLocal(() => category = v),
                                ),
                                const SizedBox(height: MkSpace.md),
                                MkFilterChoices(
                                  label: 'Stock status',
                                  value: stock,
                                  options: const {
                                    'all': 'All',
                                    'in_stock': 'In stock',
                                    'low_stock': 'Low stock',
                                    'out_of_stock': 'Out of stock',
                                  },
                                  onChanged: (v) => setLocal(() => stock = v),
                                ),
                                const SizedBox(height: MkSpace.md),
                                MkFilterChoices(
                                  label: 'Sort by',
                                  value: sort,
                                  options: const {
                                    'name_asc': 'Name A-Z',
                                    'name_desc': 'Name Z-A',
                                  },
                                  onChanged: (v) => setLocal(() => sort = v),
                                ),
                              ],
                            ),
                          ),
                        ),
                        MkFormActions(
                          keepInline: true,
                          secondary: MkButton(
                            label: 'Reset',
                            variant: MkButtonVariant.cancel,
                            onPressed: () => Navigator.pop(context, true),
                          ),
                          primary: MkButton(
                            label: 'Apply',
                            onPressed: () => Navigator.pop(context, false),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  if (reset == null || !context.mounted || identity != c.workspace.identity) {
    return;
  }
  await c.filters(
    category: reset ? '' : category,
    stock: reset ? 'all' : stock,
    sort: reset ? 'name_asc' : sort,
  );
}

Future<void> showInventoryStockList(
  BuildContext context,
  InventoryController c,
) async {
  final row = await showMkSheet<Map<String, dynamic>>(
    context,
    title: 'Low stock products',
    closeLabel: 'Close low stock products',
    layout: MkSheetLayout.picker,
    child: _StockList(c: c),
  );
  if (row == null || !context.mounted) return;
  c.records[(row['id'] as num).toInt()] = row;
  context.push('/products/${row['id']}/stock');
}

class _StockList extends StatefulWidget {
  final InventoryController c;
  const _StockList({required this.c});
  @override
  State<_StockList> createState() => _StockListState();
}

class _StockListState extends State<_StockList> {
  late final PagedController list;
  final scroll = ScrollController();
  @override
  void initState() {
    super.initState();
    list = PagedController(
      fetch: (q) =>
          widget.c.api.request('/products?${Uri(queryParameters: q).query}'),
    );
    unawaited(list.reload(parameters: {'stock_status': 'low_stock'}));
    scroll.addListener(() {
      if (scroll.position.extentAfter < 200) unawaited(list.loadMore());
    });
  }

  @override
  void dispose() {
    list.dispose();
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: list,
    builder: (context, _) => MkSearchList(
      search: null,
      localShortcut: true,
      controller: scroll,
      padding: const EdgeInsets.all(MkSpace.sm),
      children: [
        for (final row in list.items)
          MkSheetAction<Map<String, dynamic>>(
            value: row,
            icon: MkIcons.product,
            label: row['name'].toString(),
            literal: true,
            subtitle:
                '${quantityLabel(saleNumber(row['stock']))} ${row['base_unit'] ?? 'Unit'}',
            enabled: widget.c.can('products.adjust_stock'),
          ),
        InventoryListFooter(
          list: list,
          empty: const MkEmptyState(
            title: 'No low-stock products',
            message: 'Products that reach their low-stock threshold will appear here.',
            icon: MkIcons.product,
          ),
        ),
      ],
    ),
  );
}
