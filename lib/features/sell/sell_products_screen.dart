import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../core/ui/mk_ui.dart';
import '../../core/theme/sell_theme.dart';
import 'sell_controller.dart';
import 'sell_cart_screen.dart';
import 'sell_copy.dart';
import 'sell_widgets.dart';
import 'sale_models.dart';
import 'sell_overlays.dart';
import 'sell_services.dart';

class SellProductsScreen extends StatefulWidget {
  final SellController controller;
  final SellServices services;
  const SellProductsScreen({
    super.key,
    required this.controller,
    required this.services,
  });
  @override
  State<SellProductsScreen> createState() => _SellProductsScreenState();
}

class _SellProductsScreenState extends State<SellProductsScreen> {
  final _scroll = ScrollController(), _search = TextEditingController();
  Timer? _debounce, _flash;
  Object? highlight;
  Future<void> _barcode(String code) async {
    _debounce?.cancel();
    if (!await c.barcode(code) || !mounted) {
      if (mounted && c.notice != null) {
        showMkSnackBar(context, c.notice!, tone: MkTone.warning);
      }
      return;
    }
    setState(() => highlight = c.scannedId);
    _flash?.cancel();
    _flash = Timer(const Duration(milliseconds: 1250), () {
      if (mounted) setState(() => highlight = null);
    });
    final line = c.cart.where((e) => e.id == c.scannedId).firstOrNull;
    if (line != null) {
      showMkSnackBar(
        context,
        line.overStock
            ? 'Quantity exceeds stock'
            : "${line.name} x ${quantityLabel(line.quantity)}",
        tone: line.overStock ? MkTone.warning : MkTone.success,
      );
    }
  }

  OverlayEntry? _flight;
  void _fly(BuildContext source, SellPhoto photo) {
    if (MediaQuery.disableAnimationsOf(source)) return;
    final anchor = source
        .getInheritedWidgetOfExactType<CartTarget>()
        ?.anchor
        .currentContext;
    final overlay = Overlay.of(source, rootOverlay: true);
    final space = overlay.context.findRenderObject();
    final from = source.findRenderObject();
    final to = anchor?.findRenderObject();
    if (space is! RenderBox ||
        from is! RenderBox ||
        to is! RenderBox ||
        !to.hasSize ||
        !from.hasSize) {
      return;
    }
    Offset center(RenderBox box) =>
        space.globalToLocal(box.localToGlobal(box.size.center(Offset.zero)));
    final a = center(from), b = center(to);
    _clearFlight();
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => TweenAnimationBuilder<double>(
        duration: const Duration(milliseconds: 300),
        tween: Tween(begin: 0, end: 1),
        onEnd: () {
          if (_flight == entry) _clearFlight();
        },
        child: IgnorePointer(
          child: ExcludeSemantics(
            child: Material(
              shape: const CircleBorder(),
              clipBehavior: Clip.antiAlias,
              elevation: 3,
              child: FittedBox(fit: BoxFit.cover, child: photo),
            ),
          ),
        ),
        builder: (_, v, child) {
          final point = Offset.lerp(a, b, Curves.easeInOutCubic.transform(v))!;
          return Positioned(
            key: const ValueKey("sell-cart-flight"),
            left: point.dx - 18 + 68 * v * (1 - v),
            top: point.dy - 18 - 104 * v * (1 - v),
            width: 36,
            height: 36,
            child: Transform.scale(
              scale: 1 - .62 * v,
              child: Opacity(opacity: 1 - v * v * v, child: child),
            ),
          );
        },
      ),
    );
    _flight = entry;
    overlay.insert(entry);
  }

  void _clearFlight() {
    _flight?.remove();
    _flight?.dispose();
    _flight = null;
  }

  void _add(
    BuildContext source,
    Map<String, dynamic> product,
    SellPhoto photo,
  ) {
    if (!c.editable) return;
    c.add(product);
    if (c.notice != null) {
      showMkSnackBar(context, c.notice!, tone: MkTone.warning);
      return;
    }
    _fly(source, photo);
    if (c.cart.any((e) => e.id == product['id'] && e.overStock)) {
      showMkSnackBar(context, 'Quantity exceeds stock', tone: MkTone.warning);
    }
  }

  SellController get c => widget.controller;
  @override
  void initState() {
    super.initState();
    _search.text = c.search;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(c.ensureLoaded());
    });
    _scroll.addListener(_next);
  }

  void _next() {
    if (c.products.error == null &&
        _scroll.hasClients &&
        _scroll.position.extentAfter < 400) {
      unawaited(c.products.loadMore());
    }
  }

  @override
  void dispose() {
    _clearFlight();
    _flash?.cancel();
    _scroll.dispose();
    _search.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  void _query(String value) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      c.workspace.rememberProduct(value);
      c.setSearch(value);
    });
  }

  Future<void> _quick() async {
    var group = 0;
    final id = await showMkSheet<int>(
      context,
      title: 'Quick products',
      child: StatefulBuilder(
        builder: (ctx, update) {
          final entries = c.shortcuts.values
              .where((r) => group == 0 ? r['star'] == true : r['time'] != null)
              .toList();
          final key = group == 1 ? 'time' : 'count';
          entries.sort((a, b) => (b[key] as int? ?? 0).compareTo(a[key] ?? 0));
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Wrap(
                alignment: WrapAlignment.center,
                spacing: MkSpace.sm,
                runSpacing: MkSpace.sm,
                children: [
                  for (final (i, label) in [
                    'Favourites',
                    'Recent sales',
                    'Frequent sales',
                  ].indexed)
                    ChoiceChip(
                      label: MkLabel(label),
                      selected: i == group,
                      onSelected: (_) => update(() => group = i),
                    ),
                ],
              ),
              const SizedBox(height: MkSpace.sm),
              if (entries.isEmpty)
                MkEmptyState(
                  message: "Quick products",
                  title: group == 0
                      ? 'Long press a product to favourite it'
                      : 'No sales on this device yet',
                  icon: MkIcons.star,
                ),
              for (final row in entries.take(20))
                ListTile(
                  title: Text(row['name']),
                  onTap: () => Navigator.pop(ctx, row['id']),
                  trailing: IconButton(
                    tooltip: context.tr('Favourite'),
                    icon: MkMotion(
                      effect: MkEffect.pulse,
                      value: row['star'],
                      child: MkIcon(
                        row['star'] == true ? MkIcons.starFill : MkIcons.star,
                      ),
                    ),
                    onPressed: () => update(() => c.favourite(row)),
                  ),
                ),
            ],
          );
        },
      ),
    );
    if (mounted && id != null) {
      await c.quickAdd(id);
      if (mounted && c.notice != null) {
        showMkSnackBar(context, c.notice!, tone: MkTone.warning);
      }
    }
  }

  Future<void> _scan() async {
    final code = await widget.services.scan(context);
    if (code != null && mounted) {
      await _barcode(code);
      if (mounted && c.notice == null) {
        _search.clear();
        await c.setSearch('');
      }
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final split = box.maxWidth >= AppLayout.rail;
      final ratio = switch (box.maxWidth) {
        >= 1700 => .35,
        >= 1400 => .37,
        >= 1200 => .40,
        _ => .45,
      };
      final cartWidth = MediaQuery.sizeOf(context).height <= 700
          ? (box.maxWidth * .34).clamp(324.0, 480.0)
          : (box.maxWidth - 1) * ratio;
      // Keep the catalog mounted across rotations and window resizing.
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: _catalog(split)),
          if (split) ...[
            const VerticalDivider(width: 1),
            SizedBox(
              width: cartWidth,
              child: SellCartScreen(controller: c, embedded: true),
            ),
          ],
        ],
      );
    },
  );

  Widget _catalog(bool split) => ListenableBuilder(
    listenable: Listenable.merge([
      c,
      c.workspace.auth,
      c.workspace.preferences,
    ]),
    builder: (context, _) => Theme(
      data: MkSellStyle.theme(Theme.of(context)),
      child: Builder(
        builder: (context) {
          final t = SellCopy(c.workspace.auth.myanmar),
              colors = Theme.of(context).colorScheme,
              list = c.products;
          final defaultType = c.priceTypes.contains('Retail')
              ? 'Retail'
              : c.priceTypes.first;
          void apply({String? category, String? type, String? sort}) {
            if (c.editable) {
              c.setFilters(
                category: category ?? c.category,
                type: type ?? c.priceType,
                sort: sort ?? c.sort,
              );
            }
          }

          final prefs = c.workspace.preferences;
          final linesById = {for (final line in c.cart) line.id: line};
          Widget productCard(int index, bool grid) => Builder(
            builder: (source) {
              final product = list.items[index],
                  price = productPrice(product, c.priceType),
                  stock = saleNumber(product['stock']);
              final selected = linesById[product['id']];
              final imageSize = MkSellStyle.productImageSize(context);
              // Use the same resize dimensions in the overlay to hit the thumbnail cache.
              final photo = SellPhoto(
                key: ValueKey('${c.workspace.identity}:${product['id']}'),
                controller: c,
                product: product,
                width: grid ? 96 : imageSize,
                height: grid ? 86 : imageSize,
              );
              final description = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    product['name'].toString(),
                    style: MkSellStyle.productTitle,
                  ),
                  if ((product['sku'] ?? '').toString().isNotEmpty)
                    Text(
                      product['sku'].toString(),
                      style: MkSellStyle.productDetail.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  const SizedBox(height: MkSpace.xs),
                  ProductPriceLine(
                    price: saleMoney(price, c.currency),
                    unit: (product['base_unit'] ?? 'Unit').toString(),
                  ),
                ],
              );
              final quantity = MkReveal(
                value: selected != null,
                alignment: Alignment.centerRight,
                child: selected == null
                    ? SellAddButton(
                        label: 'Add ${product['name']}',
                        onPressed: c.priceBusy || c.saving || c.uncertain
                            ? null
                            : () => _add(source, product, photo),
                      )
                    : LineStepper(c, selected),
              );
              return Padding(
                padding: const EdgeInsets.only(bottom: MkSellStyle.cardGap),
                child: Card(
                  key: ValueKey(product['id']),
                  shape: selected == null
                      ? null
                      : MkSurfaceStyle.selectedShape(colors),
                  color: highlight == product['id']
                      ? colors.primaryContainer
                      : selected == null
                      ? null
                      : MkSurfaceStyle.selectedFill(colors),
                  child: InkWell(
                    key: ValueKey('sell-product-${product['id']}'),
                    onLongPress: () {
                      c.favourite(product);
                      showMkSnackBar(
                        context,
                        c.shortcuts[product['id'].toString()]?['star'] == true
                            ? 'Added to favourites'
                            : 'Removed from favourites',
                      );
                    },
                    onTap: c.priceBusy || c.saving || c.uncertain
                        ? null
                        : () => _add(source, product, photo),
                    customBorder: MkSurfaceStyle.cardShape,
                    child: Padding(
                      padding: grid
                          ? const EdgeInsets.fromLTRB(6, 8, 6, 4)
                          : const EdgeInsets.fromLTRB(
                              MkSpace.md,
                              MkSpace.sm,
                              MkSpace.md,
                              MkSpace.xs,
                            ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (grid) ...[
                            Center(child: photo),
                            const SizedBox(height: MkSpace.xs),
                            description,
                            const SizedBox(height: MkSpace.xs),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: SellStockBadge(stock: stock, t: t),
                            ),
                            const Spacer(),
                            Align(
                              alignment: Alignment.centerRight,
                              child: quantity,
                            ),
                          ] else ...[
                            Row(
                              children: [
                                photo,
                                const SizedBox(width: MkSpace.md),
                                Expanded(child: description),
                              ],
                            ),
                            Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: MkSpace.xs,
                              children: [
                                SellStockBadge(stock: stock, t: t),
                                quantity,
                              ],
                            ),
                          ],
                          if (price > 0 && price < saleNumber(product['cost']))
                            Text(
                              t('belowCost', 'Below cost'),
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(color: colors.error),
                            ),
                          if (selected?.overStock == true)
                            const Align(
                              alignment: Alignment.centerLeft,
                              child: MkBadge(
                                'Quantity exceeds stock',
                                tone: MkTone.danger,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          );

          final activeFilters =
              (c.category.isEmpty ? 0 : 1) +
              (c.priceType == 'Retail' ? 0 : 1) +
              (c.sort == 'name_asc' ? 0 : 1);
          return Column(
            children: [
              Expanded(
                child: MkRefreshIndicator(
                  onRefresh: () => c.refresh(),
                  child: MkMotion(
                    value: (prefs.grid, c.category, c.priceType, c.sort),
                    child: CustomScrollView(
                      key: const PageStorageKey('sell-products-scroll'),
                      controller: _scroll,
                      physics: const AlwaysScrollableScrollPhysics(),
                      slivers: [
                        MkFloatingSearch(
                          child: CatalogSearch(
                            controller: _search,
                            recent: c.workspace.recentProducts,
                            choose: (q) {
                              _debounce?.cancel();
                              c.setSearch(q);
                            },
                            filters: [
                              if (c.sort != 'name_asc')
                                (
                                  context.tr('Name Z-A'),
                                  () => apply(sort: 'name_asc'),
                                ),
                              if (c.priceType != defaultType)
                                (
                                  t.option(c.priceType),
                                  () => apply(type: defaultType),
                                ),
                            ],
                            clear: () => apply(
                              category: '',
                              sort: 'name_asc',
                              type: defaultType,
                            ),
                            row: Row(
                              children: [
                                Expanded(
                                  child: MkProductSearchField(
                                    key: const ValueKey('sell-search'),
                                    controller: _search,
                                    onChanged: _query,
                                    label: t(
                                      'retailSearchPlaceholder',
                                      'Search products',
                                    ),
                                    scanLabel: t(
                                      'barcodeScan',
                                      'Scan product barcode',
                                    ),
                                    clearLabel: t(
                                      'clearSearch',
                                      'Clear search',
                                    ),
                                    onScan: _scan,
                                    onClear: () {
                                      _debounce?.cancel();
                                      unawaited(c.setSearch(''));
                                      setState(() {});
                                    },
                                    onSubmitted: (value) async {
                                      if (value.trim().isNotEmpty) {
                                        await _barcode(value);
                                      }
                                    },
                                  ),
                                ),
                                const SizedBox(width: 8),
                                MkFilterButton(
                                  key: const ValueKey('sell-filters'),
                                  count: activeFilters,
                                  label: t('filters', 'Filters'),
                                  onPressed: () => showSellFilters(context, c),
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
                            0,
                          ),
                          sliver: SliverToBoxAdapter(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                SellConnection(controller: c),
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    0,
                                    8,
                                    0,
                                    12,
                                  ),
                                  child: Align(
                                    alignment: Alignment.centerLeft,
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: SingleChildScrollView(
                                            scrollDirection: Axis.horizontal,
                                            child: Row(
                                              children: [
                                                for (final type in {
                                                  ...c.priceTypes,
                                                  c.priceType,
                                                })
                                                  MkChoiceButton(
                                                    key: ValueKey(
                                                      'sell-price-$type',
                                                    ),
                                                    label: t.option(type),
                                                    selected:
                                                        c.priceType == type,
                                                    onPressed:
                                                        c.priceBusy ||
                                                            c.saving ||
                                                            c.uncertain
                                                        ? null
                                                        : () => unawaited(
                                                            c.reprice(type),
                                                          ),
                                                  ),
                                              ],
                                            ),
                                          ),
                                        ),
                                        IconButton(
                                          tooltip: context.tr('Quick products'),
                                          onPressed: c.editable ? _quick : null,
                                          icon: const MkIcon(MkIcons.star),
                                        ),
                                        if (c.cart.isNotEmpty ||
                                            c.held.isNotEmpty ||
                                            c.holding)
                                          HeldSaleButton(c),
                                      ],
                                    ),
                                  ),
                                ),
                                _CatalogShortcuts(
                                  c,
                                  choose: (category) =>
                                      apply(category: category),
                                ),
                                if (c.cart.isEmpty &&
                                    c.held.any((r) => r['auto'] == true))
                                  const MkNotice(
                                    message: 'Recovered cart available in Held sales',
                                  ),
                                SellNotices(controller: c),
                                if (c.notice != null ||
                                    c.metaError != null ||
                                    c.priceType != 'Retail')
                                  const SizedBox(height: 10),
                              ],
                            ),
                          ),
                        ),
                        if (list.refreshing ||
                            list.loading && list.items.isEmpty)
                          const SliverToBoxAdapter(
                            child: Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: MkSpace.pageEdge,
                              ),
                              child: MkLoadingState(),
                            ),
                          ),
                        SliverPadding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: MkSpace.pageEdge,
                          ),
                          sliver: SliverLayoutBuilder(
                            builder: (context, bounds) {
                              final minWidth =
                                  MediaQuery.textScalerOf(context).scale(14) >
                                      20
                                  ? 214.0
                                  : 156.0;
                              final cols = prefs.grid
                                  ? ((bounds.crossAxisExtent + MkSpace.sm) /
                                            (minWidth + MkSpace.sm))
                                        .floor()
                                        .clamp(1, 6)
                                  : 1;
                              return SliverList.builder(
                                itemCount: (list.items.length / cols).ceil(),
                                itemBuilder: (context, row) {
                                  if (!prefs.grid) {
                                    return productCard(row, false);
                                  }
                                  return IntrinsicHeight(
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        for (
                                          var col = 0;
                                          col < cols;
                                          col++
                                        ) ...[
                                          if (col > 0)
                                            const SizedBox(width: MkSpace.sm),
                                          Expanded(
                                            child:
                                                row * cols + col <
                                                    list.items.length
                                                ? productCard(
                                                    row * cols + col,
                                                    true,
                                                  )
                                                : const SizedBox.shrink(),
                                          ),
                                        ],
                                      ],
                                    ),
                                  );
                                },
                              );
                            },
                          ),
                        ),
                        if (!(list.loading && list.items.isEmpty))
                          SliverToBoxAdapter(
                            child: SellListFooter(
                              list: list,
                              t: t,
                              noun: t('productsNoun', 'products'),
                              empty:
                                  c.search.trim().isNotEmpty ||
                                      c.category.isNotEmpty
                                  ? MkEmptyState.filtered(
                                      title: t(
                                        'noProducts',
                                        'No products found',
                                      ),
                                      message: t(
                                        'trySearchOrCategory',
                                        'Try another search or category.',
                                      ),
                                      icon: MkIcons.product,
                                      clearLabel: t(
                                        'clearResults',
                                        'Clear search and filters',
                                      ),
                                      onClear: () {
                                        _debounce?.cancel();
                                        _search.clear();
                                        c.clearProductSearch();
                                      },
                                    )
                                  : MkEmptyState(
                                      title: t(
                                        'noProductsYet',
                                        'No products yet',
                                      ),
                                      message: t(
                                        'sellEmptyHelp',
                                        'Products available for sale will appear here.',
                                      ),
                                      icon: MkIcons.product,
                                    ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              if (!split && c.cart.isNotEmpty)
                SellSummaryBar(
                  label: t(
                    'retailSelectedSummary',
                    '{units} units · {lines} lines',
                    {
                      'units': quantityLabel(c.soldUnits),
                      'lines': c.cart.length,
                    },
                  ),
                  amount: saleMoney(c.totals.subtotal, c.currency),
                  action: t('viewCart', 'View cart'),
                  onPressed: () => context.push('/sell/cart'),
                ),
            ],
          );
        },
      ),
    ),
  );
}

class _CatalogShortcuts extends StatelessWidget {
  const _CatalogShortcuts(this.controller, {required this.choose});
  final SellController controller;
  final ValueChanged<String> choose;
  @override
  Widget build(BuildContext context) {
    final c = controller, prefs = c.workspace.preferences;
    final categories = <String>[
      '',
      ...c.categories.where((name) => name.trim().isNotEmpty).toSet(),
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: MkSpace.xs),
      child: Row(
        children: [
          Expanded(
            child: SizedBox(
              height: (MediaQuery.textScalerOf(context).scale(12) * 1.5 + 28)
                  .clamp(AppLayout.touchTarget, double.infinity),
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: categories.length,
                itemBuilder: (context, index) {
                  final category = categories[index];
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.only(right: MkSpace.xs),
                      child: ChoiceChip(
                        key: ValueKey('sell-category-$category'),
                        chipAnimationStyle: ChipAnimationStyle(
                          selectAnimation: AnimationStyle(
                            duration: mkDuration(context, 160),
                          ),
                        ),
                        label: Text(
                          category.isEmpty ? context.tr('All') : category,
                        ),
                        showCheckmark: false,
                        selected: c.category == category,
                        onSelected: c.editable
                            ? (_) {
                                if (c.category != category) choose(category);
                              }
                            : null,
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          IconButton(
            key: const ValueKey('sell-view'),
            tooltip: context.tr(prefs.grid ? 'List view' : 'Grid view'),
            icon: MkIcon(
              prefs.grid ? MkIcons.listChecks : MkIcons.squaresFour,
              size: 21,
            ),
            onPressed: () async {
              if (!await prefs.update(useGrid: !prefs.grid) &&
                  context.mounted) {
                showMkSnackBar(
                  context,
                  'Preferences could not be saved.',
                  tone: MkTone.warning,
                );
              }
            },
          ),
        ],
      ),
    );
  }
}
