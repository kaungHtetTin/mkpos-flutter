import 'dart:async';

import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/network/api_client.dart';
import '../../core/network/paged_controller.dart';
import '../../core/ui/mk_ui.dart';
import '../printing/receipt_printer.dart';
import '../printing/barcode_layout.dart';
import 'inventory_controller.dart';

typedef _Product = Map<String, dynamic>;

class BarcodePage extends StatefulWidget {
  const BarcodePage(this.controller, {super.key, this.initialId});
  final InventoryController controller;
  final int? initialId;
  @override
  State<BarcodePage> createState() => _BarcodePageState();
}

class _BarcodePageState extends State<BarcodePage> {
  InventoryController get c => widget.controller;
  late final scope = c.workspace.identity;
  bool get active => mounted && scope == c.workspace.identity && c.enabled;
  final search = TextEditingController();
  final selected = <int, _Product>{};
  final code = pw.Barcode.code128();
  final scroll = ScrollController();
  Timer? debounce;
  String? format, error;
  bool printing = false, preparing = false, sent = false;
  int copies = 1;
  late final list = PagedController(
    fetch: (params) {
      if (!active) throw const ApiException('Your account changed.');
      return c.api.request(
        '/products?${Uri(queryParameters: {...params, 'has_barcode': 'true'}).query}',
      );
    },
  );
  @override
  void initState() {
    super.initState();
    if (widget.initialId == null) {
      reload();
    } else {
      preparing = true;
      loadProduct(widget.initialId!);
    }
  }

  Future<void> loadProduct(int id) async {
    try {
      final p = await c.product(id);
      if (!active) return;
      if (valid(p)) {
        search.text = p['barcode'].toString();
        toggle(p, true);
      }
    } catch (e) {
      if (active) error = e.toString();
    }
    if (active) {
      preparing = false;
      await reload();
    }
  }

  Future<void> reload({bool refresh = false}) async {
    debounce?.cancel();
    if (refresh) {
      selected.clear();
      error = null;
    }
    if (scroll.hasClients) scroll.jumpTo(0);
    await list.reload(
      parameters: {
        if (search.text.trim().isNotEmpty) 'q': search.text.trim(),
        'sort': 'name_asc',
      },
    );
  }

  @override
  void dispose() {
    debounce?.cancel();
    list.dispose();
    search.dispose();
    scroll.dispose();
    super.dispose();
  }

  bool valid(_Product p) {
    final barcode = (p['barcode'] ?? '').toString();
    return barcode.trim().isNotEmpty && code.isValid(barcode);
  }

  void toggle(_Product p, bool check) {
    if (check) {
      selected[p['id']] = p;
    } else {
      selected.remove(p['id']);
    }
  }

  Future<void> printLabels() async {
    if (printing || !active || selected.isEmpty) return;
    setState(() {
      printing = true;
      sent = false;
      error = null;
    });
    try {
      final raw = await c.api.request('/settings');
      if (!active) return;
      if (raw is! Map) throw const ApiException('Unable to load settings.');
      final layout = format ?? raw['barcode_label_format'];
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      final status = await BarcodePrinter.print(
        settings: raw,
        format: barcodeFormats.containsKey(layout) ? layout : 'sheet_a4_3x8',
        products: selected.values.toList(),
        copies: copies,
        title: context.tr('Barcode printing'),
        allowed: () => active && ModalRoute.of(context)?.isCurrent == true,
      );
      if (status == 'sent' && active && mounted) {
        setState(() => sent = true);
        if (scroll.hasClients) scroll.jumpTo(0);
      }
    } catch (e) {
      if (active) {
        if (scroll.hasClients) scroll.jumpTo(0);
        setState(
          () => error = e is ApiException
              ? e.message
              : 'Unable to print barcodes.',
        );
      }
    } finally {
      if (mounted) setState(() => printing = false);
    }
  }

  static const table = MkRecordTable(
    [('Product', 42), ('Barcode', 26), ('Preview', 32)],
    minWidth: 560,
    fitWidth: true,
    actionFirst: true,
  );

  Widget settings() {
    final paper = MkSelect<String>(
      label: 'Sticker paper format',
      stackedLabel: true,
      value: format ?? '',
      options: {
        '': context.tr('Use barcode settings'),
        for (final e in barcodeFormats.entries) e.key: context.tr(e.value),
      },
      onChanged: printing
          ? null
          : (v) => setState(() => format = v == '' ? null : v),
    );
    final theme = Theme.of(context);
    final stepper = DecoratedBox(
      decoration: MkSurfaceStyle.controlDecoration(theme.colorScheme),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: context.tr('Decrease quantity'),
            onPressed: printing || copies == 1
                ? null
                : () => setState(() => copies--),
            icon: const MkIcon(MkIcons.minus),
          ),
          Semantics(
            liveRegion: true,
            child: Text('$copies', style: theme.textTheme.titleMedium),
          ),
          IconButton(
            tooltip: context.tr('Increase quantity'),
            onPressed: printing || copies >= 99
                ? null
                : () => setState(() => copies++),
            icon: const MkIcon(MkIcons.add),
          ),
        ],
      ),
    );
    final label = MkLabel(
      'Copies per product',
      style: theme.textTheme.labelMedium,
    );
    return MkPanel(
      child: MkStack(
        children: [
          if (sent)
            MkNotice(
              message: 'Labels sent. Check the printed barcodes.',
              tone: MkTone.success,
              onDismiss: () => setState(() => sent = false),
            ),
          if (error != null)
            MkNotice(
              message: error!,
              tone: MkTone.danger,
              onDismiss: () => setState(() => error = null),
            ),
          LayoutBuilder(
            builder: (context, box) {
              final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
              if (box.maxWidth < 510 * scale) {
                return MkStack(
                  children: [
                    paper,
                    Row(
                      children: [
                        Expanded(child: label),
                        const SizedBox(width: MkSpace.sm),
                        stepper,
                      ],
                    ),
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        MkIconTile(MkIcons.printer),
                        const SizedBox(width: MkSpace.md),
                        Expanded(child: paper),
                      ],
                    ),
                  ),
                  const SizedBox(width: MkSpace.lg),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      label,
                      const SizedBox(height: MkSpace.xs),
                      stepper,
                    ],
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget tile(_Product row, bool wide) {
    final ok = valid(row), checked = selected.containsKey(row['id']);
    final theme = Theme.of(context), colors = theme.colorScheme;
    final name = Text('${row['name']}', style: theme.textTheme.titleSmall);
    final sku = (row['sku'] ?? '').toString();
    final number = Text(
      '${row['barcode']}',
      style: theme.textTheme.bodySmall?.copyWith(
        letterSpacing: .6,
        color: colors.onSurfaceVariant,
      ),
    );
    final preview = ok
        ? SvgPicture.string(
            code.toSvg(
              row['barcode'].toString(),
              width: 170,
              height: 30,
              drawText: false,
            ),
            width: 170,
            height: 30,
            alignment: Alignment.centerLeft,
            colorFilter: ColorFilter.mode(colors.onSurface, BlendMode.srcIn),
          )
        : const MkLabel('Unsupported barcode');
    void change(bool? value) => setState(() => toggle(row, value == true));
    final enabled = ok && !printing;
    if (wide) {
      return table.row(
        context,
        selected: checked,
        onTap: enabled ? () => change(!checked) : null,
        action: Checkbox(
          value: checked,
          onChanged: enabled ? change : null,
          semanticLabel: row['name'],
        ),
        cells: [
          MkStack(
            gap: MkSpace.xs,
            children: [
              name,
              if (sku.isNotEmpty)
                Text(
                  sku,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
            ],
          ),
          number,
          preview,
        ],
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: MkSpace.sm),
      child: Card(
        clipBehavior: Clip.antiAlias,
        color: checked ? MkSurfaceStyle.selectedFill(colors) : null,
        shape: checked ? MkSurfaceStyle.selectedShape(colors) : null,
        child: CheckboxListTile(
          value: checked,
          onChanged: enabled ? change : null,
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: const EdgeInsets.only(
            left: MkSpace.md,
            right: MkSpace.xs,
            top: MkSpace.sm,
            bottom: MkSpace.sm,
          ),
          title: name,
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (sku.isNotEmpty) Text(sku, style: theme.textTheme.bodySmall),
              const SizedBox(height: MkSpace.sm),
              preview,
              const SizedBox(height: MkSpace.xs),
              number,
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: list,
    builder: (context, _) {
      if (preparing) {
        return const Align(
          alignment: Alignment.topCenter,
          child: MkLoadingState(),
        );
      }
      final rows = list.items;
      final printable = rows.where(valid).toList();
      final all =
          printable.isNotEmpty &&
          printable.every((r) => selected.containsKey(r['id']));
      final total = selected.length * copies;
      return table.layout(
        (wide) => Column(
          children: [
            if (list.loading && rows.isEmpty) const MkLoadingState(),
            Expanded(
              child: MkRefreshIndicator(
                onRefresh: () async {
                  if (!printing) {
                    await reload(refresh: true);
                  }
                },
                child: NotificationListener<ScrollNotification>(
                  onNotification: (n) {
                    if (n.depth == 0 &&
                        n.metrics.extentAfter < 300 &&
                        list.error == null &&
                        list.hasMore) {
                      list.loadMore();
                    }
                    return false;
                  },
                  child: MkSearchList.builder(
                    search: MkSearchField(
                      controller: search,
                      label: 'Search products',
                      onChanged: (_) {
                        debounce?.cancel();
                        debounce = Timer(
                          const Duration(milliseconds: 300),
                          reload,
                        );
                      },
                    ),
                    localShortcut: true,
                    controller: scroll,
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.symmetric(
                      horizontal: MkSpace.pageEdge,
                    ),
                    itemCount: rows.length + 2,
                    itemBuilder: (context, index) {
                      if (index == 0) {
                        return Column(
                          children: [
                            const SizedBox(height: MkSpace.sm),
                            settings(),
                            Row(
                              children: [
                                Expanded(
                                  child: CheckboxListTile(
                                    value: all,
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: MkSpace.sm,
                                    ),
                                    dense: true,
                                    controlAffinity:
                                        ListTileControlAffinity.leading,
                                    title: const MkLabel('Select loaded'),
                                    onChanged: printing || printable.isEmpty
                                        ? null
                                        : (v) => setState(() {
                                            for (final p in printable) {
                                              toggle(p, v == true);
                                            }
                                          }),
                                  ),
                                ),
                                if (wide)
                                  MkBadge(
                                    '${selected.length} selected',
                                    tone: MkTone.primary,
                                  ),
                                if (selected.isNotEmpty)
                                  Flexible(
                                    fit: wide ? FlexFit.tight : FlexFit.loose,
                                    child: Align(
                                      alignment: Alignment.centerRight,
                                      child: TextButton(
                                        onPressed: printing
                                            ? null
                                            : () => setState(selected.clear),
                                        child: const MkLabel('Clear selection'),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            if (wide && rows.isNotEmpty) table.header(),
                          ],
                        );
                      }
                      if (index <= rows.length) {
                        return tile(rows[index - 1], wide);
                      }
                      if (list.error != null) {
                        return MkEmptyState.failure(
                          message: list.error!,
                          onRetry: list.loadMore,
                        );
                      }
                      if (list.loading) {
                        return rows.isEmpty
                            ? const SizedBox.shrink()
                            : const MkLoadingMore();
                      }
                      if (rows.isEmpty) {
                        return const MkEmptyState(
                          title: 'No products with barcodes',
                          message: 'Try a different search or add a barcode to a product.',
                          icon: MkIcons.qrCode,
                        );
                      }
                      return const SizedBox(height: MkSpace.xl);
                    },
                  ),
                ),
              ),
            ),
            if (MediaQuery.viewInsetsOf(context).bottom == 0)
              MkFormActions(
                primary: MkButton(
                  literal: true,
                  label: '${context.tr('Print labels')} ($total)',
                  icon: MkIcons.printer,
                  busy: printing,
                  onPressed: printing || total == 0 ? null : printLabels,
                ),
              ),
          ],
        ),
      );
    },
  );
}
