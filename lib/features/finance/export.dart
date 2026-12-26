part of '../transactions/transactions.dart';

class FinanceActions extends StatefulWidget {
  final FinanceController c;
  final List<String> parts;
  const FinanceActions(this.c, this.parts, {super.key});
  @override
  State<FinanceActions> createState() => _FinanceActionsState();
}

class _FinanceActionsState extends State<FinanceActions> {
  bool busy = false;
  FinanceController get c => widget.c;
  FinanceView get view => switch (widget.parts.first) {
    'expenses' => FinanceView.expenses,
    'reports' =>
      widget.parts.length == 1 ? FinanceView.reports : FinanceView.products,
    _ =>
      widget.parts.length == 1
          ? c.tab
          : widget.parts[1] == 'payments'
          ? FinanceView.customers
          : FinanceView.suppliers,
  };
  Future<void> export() async {
    if (busy) return;
    final v = view, ticket = c.epoch, query = c.feed(view).query;
    bool active() =>
        mounted &&
        c.epoch == ticket &&
        view == v &&
        c.allowed(v, 'view') &&
        (!v.report || c.allowed(v, 'export'));
    setState(() => busy = true);
    try {
      Uint8List bytes;
      if (v == FinanceView.reports) {
        bytes = await c.read(
          v,
          '/reports/summary.csv?${Uri(queryParameters: query).query}',
          csv: true,
        ) as Uint8List;
      } else {
        final columns = v.payment
            ? {
                'created_at': 'Date',
                '${v.party}_name': 'Account',
                'direction': 'Direction',
                'payment_method': 'Method',
                'amount': 'Amount',
                'note': 'Note',
                'id': 'ID',
              }
            : v.report
            ? {
                'product_name': 'Product',
                'sku': 'SKU',
                'category': 'Category',
                'sale_count': 'Sales',
                'quantity': 'Quantity',
                'foc_quantity': 'FOC',
                'total': 'Total',
              }
            : {
                'expense_date': 'Date',
                'title': 'Title',
                'category': 'Category',
                'payment_method': 'Payment method',
                'amount': 'Amount',
                'note': 'Note',
                'status': 'Status',
              };
        final rows = <List<Object?>>[columns.values.toList()];
        int offset = 0;
        while (active()) {
          final params = {
            ...query,
            'limit': '100',
            'offset': '$offset',
            'with_total': 'true',
          };
          final data = await c.read(
            v,
            '/${v.path}?${Uri(queryParameters: params).query}',
          ) as Map;
          final items = data['items'] as List;
          if (items.isEmpty) {
            if (offset < (data['total'] ?? 0)) {
              throw const ApiException('History changed. Try again.');
            }
            break;
          }
          for (final row in items) {
            rows.add([
              for (final key in columns.keys)
                key == 'direction' ? _directions(v)[row[key]] : row[key],
            ]);
          }
          offset += items.length;
          if (offset > 50000) {
            throw const ApiException(
              'Narrow your filters to 50,000 records or fewer.',
            );
          }
          if (data['total'] != null
              ? offset >= data['total']
              : items.length < 100) {
            break;
          }
        }
        if (!mounted || !active()) return;
        if (rows.length == 1) {
          showMkSnackBar(
            context,
            'No records to export.',
            tone: MkTone.warning,
          );
          return;
        }
        bytes = contactCsvBytes(rows);
      }
      if (!mounted || !active()) return;
      final result = await FilePicker.saveFile(
        dialogTitle: 'Save CSV',
        fileName:
            'mkpos-${v.path.replaceAll('/', '-')}-${_date(DateTime.now())}.csv',
        bytes: bytes,
        mimeType: 'text/csv',
      );
      if (mounted && active() && result != null) {
        showMkSnackBar(context, 'CSV saved.', tone: MkTone.success);
      }
    } catch (e) {
      if (mounted && active()) {
        showMkSnackBar(
          context,
          e is ApiException ? e.message : 'Unable to save CSV.',
          tone: MkTone.danger,
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: c,
    builder: (_, _) {
      final v = view;
      if (widget.parts.last == 'edit') {
        final id = int.parse(widget.parts[widget.parts.length - 2]);
        if (!c.allowed(v, 'delete')) return const SizedBox.shrink();
        return IconButton(
          tooltip: 'Delete ${v.noun}',
          onPressed: c.busy ? null : c.deleteActions[(v, id)],
          icon: const MkNavigationIcon(MkNavGlyph.delete),
        );
      }
      if (widget.parts.last == 'new' ||
          !c.allowed(v, 'view') ||
          v.report && !c.allowed(v, 'export')) {
        return const SizedBox.shrink();
      }
      return IconButton(
        tooltip: 'Export CSV',
        onPressed: busy ? null : export,
        icon: busy
            ? const MkSpinner()
            : const MkNavigationIcon(MkNavGlyph.export),
      );
    },
  );
}
