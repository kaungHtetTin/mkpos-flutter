part of '../transactions/transactions.dart';

class ContactExportActions extends StatefulWidget {
  final ContactController c;
  final int? id;
  const ContactExportActions(this.c, this.id, {super.key});
  @override
  State<ContactExportActions> createState() => _ContactExportActionsState();
}

class _ContactExportActionsState extends State<ContactExportActions> {
  bool busy = false;
  bool get canPrint =>
      !widget.c.supplier && widget.id != null && widget.c.payments('view');

  // With Back, both shortcuts and the menu, two document buttons can
  // consume the entire title on small phones. Keep printing in the sheet.
  bool get groupPrint {
    if (!canPrint) return false;
    final media = MediaQuery.of(context);
    final slots = widget.c.workspace.chatAllowed ? 6 : 5;
    final available =
        media.size.width -
        media.padding.horizontal -
        2 * MkAppBarStyle.edge -
        MkAppBarStyle.titleGap -
        slots * MkAppBarStyle.target;
    return available < media.textScaler.scale(70);
  }

  Future<void> export({bool print = false}) async {
    if (busy) return;
    final c = widget.c, id = widget.id, ticket = c.epoch;
    final account = c.accounts[id];
    bool active() =>
        mounted &&
        widget.c == c &&
        widget.id == id &&
        c.enabled &&
        ticket == c.epoch;
    if (id != null && account == null) return;
    try {
      final kind = print
          ? 'print'
          : id == null
          ? c.resource
          : await showMkSheet<String>(
              context,
              title: 'Export ${c.kind} data',
              layout: MkSheetLayout.menu,
              child: Column(
                children: [
                  if (groupPrint)
                    const MkSheetAction(
                      value: 'print',
                      icon: MkIcons.printer,
                      label: 'Print statement',
                    ),
                  if (c.supplier && c.payments('view'))
                    const MkSheetAction(
                      value: 'statement',
                      icon: MkIcons.document,
                      label: 'Statement CSV',
                    ),
                  MkSheetAction(
                    value: c.trade,
                    label: c.supplier
                        ? 'Supplier purchases CSV'
                        : 'Credit sales CSV',
                    icon: MkIcons.sales,
                  ),
                  if (c.payments('view'))
                    const MkSheetAction(
                      value: 'payments',
                      label: 'Payment records CSV',
                      icon: MkIcons.wallet,
                    ),
                ],
              ),
            );
      if (!mounted || kind == null || !active()) return;
      setState(() => busy = true);
      if (kind == 'print') {
        final query = Uri(queryParameters: account!.filters).query;
        final statement =
            await c.read('/customers/$id/statement?$query') as Map;
        if (active()) {
          await printCustomerStatement(
            c.workspace.auth.session!.businessName,
            statement,
            c.money,
          );
        }
        return;
      }
      final rows = <List<Object?>>[];
      Uint8List? purchaseBytes;
      int? purchaseCount;
      if (kind == 'purchases' && c.workspace.allowed('/purchases')) {
        final csv = await purchaseCsv(account!.params(false), (path) async {
          if (!active()) throw const ApiException('Export cancelled.');
          final uri = Uri.parse(path);
          if (uri.path == '/purchases') {
            return account.fetch(false, uri.queryParameters, exporting: true);
          }
          return c.read(path);
        });
        purchaseBytes = csv.bytes;
        purchaseCount = csv.count;
      } else if (kind == 'statement') {
        final data = await c.read('/suppliers/$id/statement') as Map;
        rows.add([
          'Date',
          'Type',
          'Reference',
          'Amount',
          'Paid',
          'Credit',
          'Note',
        ]);
        for (final row in data['purchases']) {
          rows.add([
            row['created_at'],
            'Purchase',
            row['reference_no'] ?? row['id'],
            row['total_cost'],
            row['paid_amount'],
            row['credit_amount'],
            row['note'],
          ]);
        }
        for (final row in data['payments']) {
          rows.add([
            row['created_at'],
            _movementLabel(row),
            row['id'],
            row['amount'],
            '',
            '',
            row['note'],
          ]);
        }
      } else {
        final payment = kind == 'payments';
        final query = id == null
            ? c.query
            : {
                ...account!.params(payment),
                if (kind == 'sales') 'sale_type': 'credit',
              };
        final fields = id == null
            ? {
                'name': 'Name',
                'phone': 'Phone',
                if (c.supplier)
                  'contact_person': 'Contact person'
                else
                  'email': 'Email',
                'address': 'Address',
                if (c.supplier) 'purchase_count': 'Purchases',
                'balance': 'Balance',
                'note': 'Note',
              }
            : payment
            ? {
                'created_at': 'Date',
                'direction': 'Direction',
                'payment_method': 'Method',
                'amount': 'Amount',
                'note': 'Note',
                'status': 'Status',
              }
            : {
                'created_at': 'Date',
                if (c.supplier)
                  'id': 'Purchase ID'
                else
                  'receipt_no': 'Receipt',
                if (c.supplier) 'total_cost': 'Total' else 'total': 'Total',
                'paid_amount': 'Paid',
                'credit_amount': 'Credit',
                'payment_method': 'Method',
                'status': 'Status',
                'note': 'Note',
              };
        rows.add(fields.values.toList());
        int offset = 0;
        while (active()) {
          final params = {
            ...query,
            'limit': '100',
            'offset': '$offset',
            'with_total': 'true',
          };
          final page =
              (id == null
                      ? await c.read(
                          '/${c.resource}?${Uri(queryParameters: params).query}',
                        )
                      : await account!.fetch(payment, params, exporting: true))
                  as Map;
          final batch = page['items'] as List;
          if (batch.isEmpty) break;
          if (offset + batch.length > 50000) {
            throw const ApiException(
              'Narrow the filters to 50,000 records or fewer.',
            );
          }
          for (final row in batch) {
            rows.add([
              for (final key in fields.keys)
                key == 'direction' ? _movementLabel(row) : row[key],
            ]);
          }
          offset += batch.length;
          if (page['total'] != null
              ? offset >= page['total']
              : batch.length < 100) {
            break;
          }
        }
      }
      if (!mounted || !active()) return;
      final count = purchaseCount ?? rows.length - 1;
      if (count == 0) {
        showMkSnackBar(
          context,
          'No matching records to export.',
          tone: MkTone.warning,
        );
        return;
      }
      final prefix = id == null ? kind : '${c.kind}-$id-$kind';
      final saved = await FilePicker.saveFile(
        dialogTitle: 'Save CSV',
        fileName: '$prefix-${_date(DateTime.now())}.csv',
        bytes: purchaseBytes ?? contactCsvBytes(rows),
        mimeType: 'text/csv',
      );
      if (mounted && active() && saved != null) {
        showMkSnackBar(
          context,
          "Saved $count ${count == 1 ? 'record' : 'records'} to CSV.",
          tone: MkTone.success,
        );
      }
    } catch (e) {
      if (mounted && active()) {
        showMkSnackBar(
          context,
          e is ApiException
              ? e.message
              : 'Could not complete the export. Please try again.',
          tone: MkTone.danger,
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (canPrint && !groupPrint)
        IconButton(
          tooltip: 'Print statement',
          onPressed: busy ? null : () => export(print: true),
          icon: const MkNavigationIcon(MkNavGlyph.printer),
        ),
      IconButton(
        tooltip: 'Export CSV',
        onPressed: busy ? null : export,
        icon: busy
            ? const MkSpinner()
            : const MkNavigationIcon(MkNavGlyph.export),
      ),
    ],
  );
}
