import 'dart:typed_data';

import 'package:flutter/foundation.dart' show compute;
import 'package:file_picker/file_picker.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/network/api_client.dart';
import '../../core/network/paged_controller.dart';
import '../../core/ui/mk_ui.dart';
import 'inventory_controller.dart';
import 'product_csv.dart';

class ProductTransferActions extends StatefulWidget {
  const ProductTransferActions(this.controller, {super.key});
  final InventoryController controller;
  @override
  State<ProductTransferActions> createState() => _TransferActions();
}

class _TransferActions extends State<ProductTransferActions> {
  bool busy = false;
  Future<void> export() async {
    final c = widget.controller, scope = c.workspace.identity;
    bool active() => mounted && c.enabled && c.workspace.identity == scope;
    if (busy || !active()) return;
    setState(() => busy = true);
    try {
      final filters = c.query;
      await c.ensureLoaded();
      if (!active()) return;
      if (!c.ready) throw ApiException(c.error ?? 'Unable to load products.');
      final csv = await productCsv(filters, c.priceTypes, (path) {
        if (!active()) throw const ApiException('Export cancelled.');
        return c.api.request(path);
      });
      if (!mounted || !active()) return;
      if (csv.count == 0) {
        showMkSnackBar(context, 'No products match the current filters.');
        return;
      }
      final saved = await FilePicker.saveFile(
        dialogTitle: context.tr('Export CSV'),
        fileName:
            'products-${DateTime.now().toIso8601String().split('T').first}.csv',
        bytes: csv.bytes,
        mimeType: 'text/csv',
      );
      if (mounted && active() && saved != null) {
        showMkSnackBar(
          context,
          'Saved ${csv.count} records to CSV.',
          tone: MkTone.success,
        );
      }
    } catch (e) {
      if (mounted && active()) {
        showMkSnackBar(
          context,
          e is ApiException ? e.message : 'Unable to export products.',
          tone: MkTone.danger,
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> chooseAction() async {
    final action = await showMkSheet<String>(
      context,
      title: 'Product CSV',
      layout: MkSheetLayout.menu,
      child: const Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          MkSheetAction(
            value: 'import',
            label: 'Import CSV',
            icon: MkIcons.importFile,
          ),
          MkSheetAction(
            value: 'export',
            label: 'Export CSV',
            icon: MkIcons.exportFile,
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (action == 'import') {
      context.push('/products/import');
    }
    if (action == 'export') {
      await export();
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller.workspace,
    builder: (context, _) =>
        widget.controller.workspace.allowed('/products/import') &&
            MkAppBarStyle.compactTransfers(context)
        ? IconButton(
            tooltip: context.tr('Product CSV'),
            onPressed: busy ? null : chooseAction,
            icon: busy
                ? const MkSpinner()
                : const MkNavigationIcon(MkNavGlyph.transfers),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.controller.workspace.allowed('/products/import'))
                IconButton(
                  tooltip: context.tr('Import CSV'),
                  onPressed: busy
                      ? null
                      : () => context.push('/products/import'),
                  icon: const MkNavigationIcon(MkNavGlyph.importFile),
                ),
              IconButton(
                tooltip: context.tr('Export CSV'),
                onPressed: busy ? null : export,
                icon: busy
                    ? const MkSpinner()
                    : const MkNavigationIcon(MkNavGlyph.export),
              ),
            ],
          ),
  );
}

typedef _Row = Map<String, dynamic>;

class ProductImportPage extends StatefulWidget {
  const ProductImportPage(this.controller, {super.key});
  final InventoryController controller;
  @override
  State<ProductImportPage> createState() => _ProductImportState();
}

class _ProductImportState extends State<ProductImportPage> {
  InventoryController get c => widget.controller;
  late final scope = c.workspace.identity;
  bool get active =>
      mounted &&
      c.workspace.identity == scope &&
      c.enabled &&
      c.can('products.import');
  _Row? summary;
  List<_Row>? local;
  Uint8List? bytes;
  String filename = '', endpoint = '/product-imports';
  String? error;
  bool busy = false, processing = false, paused = false;
  int visible = 20;
  late final list = PagedController(
    fetch: (q) {
      if (!active) throw const ApiException('Your account changed.');
      return c.api.request('$endpoint?${Uri(queryParameters: q).query}');
    },
  );
  @override
  void initState() {
    super.initState();
    list.reload();
  }

  @override
  void dispose() {
    paused = true;
    list.dispose();
    super.dispose();
  }

  Future<void> run(Future<void> Function() task) async {
    if (!active || busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await task();
    } catch (e) {
      if (active) {
        setState(
          () => error = e is ApiException
              ? e.message
              : 'Unable to continue import.',
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          processing = false;
        });
      }
    }
  }

  Future<void> choose() => run(() async {
    final f = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['csv'],
    );
    if (f == null || !active) return;
    if (f.extension?.toLowerCase() != 'csv' ||
        (await f.length() ?? 0) > productCsvLimit) {
      throw const ApiException('Choose a UTF-8 CSV up to 5 MB.');
    }
    final data = await f.readAsBytes();
    if (!active) return;
    final review = data.length < 32768
        ? reviewProducts(data)
        : await compute(reviewProducts, data);
    if (!active) return;
    setState(() {
      filename = f.name;
      bytes = data;
      local = review;
      visible = 20;
      summary = null;
    });
  });
  void accept(Object? value) {
    if (value is! Map || value['id'] == null || value['status'] == null) {
      throw const ApiException('Invalid import response.');
    }
    summary = Map<String, dynamic>.from(value);
    filename = summary!['filename'] ?? filename;
    endpoint = '/product-imports/${summary!['id']}/rows';
    bytes = null;
    local = null;
  }

  Future<void> open([String? id]) => run(() async {
    final result = id == null
        ? await c.api.uploadProducts(filename, bytes!)
        : await c.api.request('/product-imports/$id');
    if (!active) return;
    setState(() => accept(result));
    await list.reload();
  });
  Future<void> reset() async {
    if (busy) return;
    setState(() {
      summary = null;
      bytes = null;
      local = null;
      error = null;
      endpoint = '/product-imports';
    });
    await list.reload();
  }

  Future<void> process() => run(() async {
    final controller = c, tenant = scope;
    final route = ModalRoute.of(context);
    final id = summary!['id'];
    setState(() {
      processing = true;
      paused = false;
    });
    try {
      do {
        final next = await controller.api.request(
          '/product-imports/$id/process',
          method: 'POST',
          requestTimeout: const Duration(minutes: 2),
        );
        if (!active) return;
        final previous = summary!['ready'];
        setState(() => accept(next));
        if (summary!['status'] == 'completed') break;
        if (summary!['ready'] == previous) {
          throw const ApiException('Unable to continue import.');
        }
      } while (active && !paused && route?.isCurrent == true);
    } finally {
      // A timed-out batch may have committed. Reconcile from the server even on Back.
      if (controller.workspace.identity == tenant && controller.enabled) {
        controller.sell.local?.invalidate();
        try {
          await Future.wait([
            controller.reconcile(),
            if (controller.sell.enabled)
              controller.sell.products.refreshLoaded(),
            if (active) list.reload(),
          ]);
        } catch (_) {
          if (active) error = 'Refresh products to see the latest changes.';
        }
      }
    }
  });
  Future<void> refresh() async {
    if (busy) return;
    if (summary != null) {
      await open(summary!['id']);
    } else if (local == null) {
      await list.refreshLoaded();
    }
  }

  Widget record(_Row row, bool history) {
    final status = row['status'].toString();
    final issues = (row['errors'] as List? ?? [])
        .map(
          (e) => e is String && e.startsWith('Invalid number in ')
              ? "${context.tr('Invalid number')} (${e.substring('Invalid number in '.length, e.length - 1)})"
              : context.tr('$e'),
        )
        .join('\n');
    return Padding(
      padding: const EdgeInsets.only(bottom: MkSpace.sm),
      child: MkPanel(
        padding: EdgeInsets.zero,
        child: ListTile(
          dense: true,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: MkSpace.cardInset,
          ),
          title: Text(
            history
                ? row['filename'] ?? 'CSV'
                : '#${row['row_number']}  ${row['name'] ?? ''}',
          ),
          subtitle: Text(
            [
              if (history) '${row['total_rows']} · ${row['created_at'] ?? ''}',
              if (row['prices'] is Map) ...[
                if ((row['sku'] ?? '') != '' || (row['barcode'] ?? '') != '')
                  [
                    row['sku'],
                    row['barcode'],
                  ].where((v) => v != null && v != '').join(' / '),
                "${context.tr('Cost')} ${row['cost']}  ${context.tr('Stock')} ${row['stock']}",
                for (final entry in (row['prices'] as Map).entries)
                  "${entry.key} ${entry.value}",
              ],
              context.tr(status),
              if (issues.isNotEmpty) issues,
            ].join(' · '),
          ),
          leading: MkIcon(
            history
                ? MkIcons.document
                : const {'invalid', 'failed'}.contains(status)
                ? MkIcons.error
                : status == 'skipped'
                ? MkIcons.skipForward
                : MkIcons.checkCircle,
            color: const {'invalid', 'failed'}.contains(status)
                ? Theme.of(context).colorScheme.error
                : Theme.of(context).colorScheme.primary,
          ),
          trailing: history ? const MkIcon(MkIcons.chevronRight) : null,
          onTap: history && !busy ? () => open(row['id']) : null,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: list,
    builder: (context, _) {
      final history = local == null && summary == null,
          done = summary?['status'] == 'completed';
      final rows = local ?? list.items;
      final invalid =
          local?.where((r) => r['status'] == 'invalid').length ??
          summary?['invalid'] ??
          0;
      final count = local == null ? rows.length : visible.clamp(0, rows.length);
      final metrics =
          summary ??
          {
            'total_rows': rows.length,
            'invalid': invalid,
            for (final key in ['valid', 'skipped'])
              key: rows.where((r) => r['status'] == key).length,
          };
      return Column(
        children: [
          if (list.loading && list.items.isEmpty && local == null)
            const MkLoadingState(),
          Expanded(
            child: MkRefreshIndicator(
              onRefresh: refresh,
              child: NotificationListener<ScrollNotification>(
                onNotification: (n) {
                  if (n.depth == 0 && n.metrics.extentAfter < 300 && !busy) {
                    if (local != null && visible < rows.length) {
                      setState(() => visible += 20);
                    } else if (local == null &&
                        list.error == null &&
                        list.hasMore) {
                      list.loadMore();
                    }
                  }
                  return false;
                },
                child: MkSearchList.builder(
                  search: null,
                  localShortcut: true,
                  key: ValueKey(local != null ? 'local-$filename' : endpoint),
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: MkSpace.pagePadding,
                  itemCount: count + 2,
                  itemBuilder: (context, index) {
                    if (index == 0) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: MkSpace.md),
                        child: MkStack(
                          children: [
                            if (error != null)
                              MkNotice(message: error!, tone: MkTone.danger),
                            if (history) ...[
                              MkPanel(
                                child: MkStack(
                                  children: [
                                    MkLabel(
                                      'Choose a CSV file',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium,
                                    ),
                                    const MkLabel(
                                      'UTF-8 CSV · Up to 5,000 products / 5 MB. Include a Name column.',
                                    ),
                                    const MkLabel(
                                      'Review locally before uploading. Existing SKU and barcode matches are skipped.',
                                    ),
                                    MkButton(
                                      label: 'Choose CSV',
                                      busy: busy,
                                      icon: MkIcons.importFile,
                                      onPressed: busy ? null : choose,
                                    ),
                                  ],
                                ),
                              ),
                              MkLabel(
                                'Saved imports',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                            ] else
                              MkPanel(
                                child: MkStack(
                                  children: [
                                    Text(
                                      filename,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium,
                                    ),
                                    MkLabel(
                                      local != null
                                          ? 'On-device review'
                                          : done
                                          ? 'Import complete'
                                          : 'Server review',
                                    ),
                                    Wrap(
                                      spacing: 12,
                                      runSpacing: 4,
                                      children: [
                                        for (final key in [
                                          'total_rows',
                                          'valid',
                                          'ready',
                                          'imported',
                                          'invalid',
                                          'skipped',
                                          'failed',
                                        ])
                                          if (metrics[key] != null)
                                            Text(
                                              '${context.tr(key == 'total_rows' ? 'Total' : key)}  ${metrics[key]}',
                                            ),
                                      ],
                                    ),
                                    if (invalid > 0)
                                      const MkNotice(
                                        message: 'Fix invalid rows and choose the corrected CSV.',
                                        tone: MkTone.danger,
                                      ),
                                    if (processing)
                                      MkLabel(
                                        paused
                                            ? 'Pausing after this batch…'
                                            : 'Importing products…',
                                      ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      );
                    }
                    if (index <= count) return record(rows[index - 1], history);
                    if (local == null && list.error != null) {
                      return MkEmptyState.failure(
                        message: list.error!,
                        onRetry: list.loadMore,
                      );
                    }
                    if (local == null && list.loading && rows.isNotEmpty) {
                      return const MkLoadingMore();
                    }
                    if (history && !list.loading && rows.isEmpty) {
                      return const MkEmptyState(
                        title: 'No saved imports',
                        message: 'Choose a CSV file to start.',
                        icon: MkIcons.importFile,
                      );
                    }
                    return const SizedBox.shrink();
                  },
                ),
              ),
            ),
          ),
          if (!history)
            MkFormActions(
              secondary: processing
                  ? MkButton(
                      label: 'Pause',
                      variant: MkButtonVariant.secondary,
                      onPressed: paused
                          ? null
                          : () => setState(() => paused = true),
                    )
                  : MkButton(
                      label: 'Back to imports',
                      variant: MkButtonVariant.secondary,
                      onPressed: busy ? null : reset,
                    ),
              primary: MkButton(
                label: done
                    ? 'Done'
                    : local != null
                    ? 'Upload for review'
                    : summary?['status'] == 'processing'
                    ? 'Resume import'
                    : 'Import products',
                busy: busy,
                onPressed: busy || invalid > 0
                    ? null
                    : done
                    ? () => context.pop()
                    : local != null
                    ? () => open()
                    : process,
              ),
            ),
        ],
      );
    },
  );
}
