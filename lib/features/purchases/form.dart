part of '../transactions/transactions.dart';

class PurchaseForm extends StatefulWidget {
  final PurchaseController controller;
  final int? id;
  final String? draftId;
  const PurchaseForm({
    super.key,
    required this.controller,
    this.id,
    this.draftId,
  });
  @override
  State<PurchaseForm> createState() => _PurchaseFormState();
}

class _PurchaseFormState extends State<PurchaseForm> {
  FormSession? session;
  String? operationId;
  Map<String, dynamic> lineData(PurchaseLine l) => {
    'product': l.product,
    'unit': l.unit,
    'qty': l.qty.text,
    'free': l.free.text,
    'cost': l.cost.text,
  };
  PurchaseLine fromData(Map d) {
    final l = PurchaseLine(Map<String, dynamic>.from(d['product']));
    if (l.units.containsKey(d['unit'])) l.unit = d['unit'];
    l.qty.text = d['qty'];
    l.free.text = d['free'];
    l.cost.text = d['cost'];
    return l;
  }

  Map<String, dynamic> snapshot() => {
    'step': step,
    'supplier': supplier.text,
    'supplierId': supplierId,
    'supplierData': supplierData,
    'reference': reference.text,
    'note': note.text,
    'paid': paid.text,
    'auto': autoPaid,
    'date': date,
    'delivery': delivery,
    'method': method,
    'lines': lines.map(lineData).toList(),
  };
  void restoreDraft(Map<String, dynamic> d) => setState(() {
    supplier.text = d['supplier'];
    supplierId = d['supplierId'];
    supplierData = d['supplierData'];
    reference.text = d['reference'];
    note.text = d['note'];
    paid.text = d['paid'];
    autoPaid = d['auto'];
    date = d['date'];
    delivery = d['delivery'];
    if (methods.contains(d['method'])) method = d['method'];
    lines.addAll((d['lines'] as List).cast<Map>().map(fromData));
    step = d['step'];
  });
  void removeLine(int index) {
    final line = lines[index], data = lineData(line), id = line.id;
    final oldStep = step;
    setState(() {
      lines.removeAt(index);
      errors.clear();
    });
    line.dispose();
    if (lines.isEmpty && step == 2) move(1);
    offerUndo(context, 'Product removed', () {
      if (!mounted ||
          saving ||
          uncertain ||
          lines.any((l) => l.product['id'] == line.product['id'])) {
        return;
      }
      final restored = id == null
          ? fromData(data)
          : PurchaseLine(line.product, {
              'id': id,
              'unit_name': line.unit,
              'conversion_factor': line.factor,
            });
      restored.qty.text = data['qty'];
      restored.free.text = data['free'];
      restored.cost.text = data['cost'];
      setState(() {
        lines.insert(index.clamp(0, lines.length), restored);
        if (oldStep == 2 && step == 1) step = 2;
      });
    });
  }

  PurchaseController get c => widget.controller;
  bool get editing => widget.id != null;
  final supplier = TextEditingController(),
      reference = TextEditingController(),
      paid = TextEditingController(),
      note = TextEditingController();
  final lines = <PurchaseLine>[];
  final scroll = ScrollController();
  int? supplierId;
  String date = _date(DateTime.now()), delivery = '', method = 'Cash';
  int step = 0;
  bool loading = true, saving = false, uncertain = false, autoPaid = true;
  String? error;
  Map<String, dynamic> errors = {};
  PurchaseRow? supplierData;
  int get total => lines.fold<double>(0, (sum, l) => sum + l.amount).round();
  int get amount => paid.text.isEmpty ? 0 : int.tryParse(paid.text) ?? -1;
  List<String> get methods {
    final choices = (c.settings['payment_methods'] ?? '')
        .toString()
        .split(',')
        .map((e) => e.trim())
        .where((v) => v != '' && v.toLowerCase() != 'credit')
        .toSet();
    return choices.isEmpty ? c.inventory.sell.paymentMethods : choices.toList();
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      await c.configure();
      if (!mounted) return;
      method = methods.first;
      for (final controller in [supplier, reference, note, paid]) {
        controller.addListener(_changed);
      }
      if (widget.draftId != null && !editing) {
        final data = await c.read(
          '/ai-assistant/purchase-drafts/${widget.draftId}',
        ) as PurchaseRow;
        if (!mounted) return;
        final form = data['form'] as PurchaseRow;
        supplierId = form['supplier_id'];
        supplier.text = form['supplier_name'] ?? '';
        note.text = form['note'] ?? '';
        if (methods.contains(form['payment_method'])) {
          method = form['payment_method'];
        }
        paid.text = '0';
        autoPaid = false;
        for (final item in (form['items'] as List).whereType<PurchaseRow>()) {
          lines.add(PurchaseLine(item['product'], item));
        }
      } else if (editing) {
        final row = await c.detail(widget.id!);
        if (!mounted) return;
        if (row['status'] == 'voided') {
          throw const ApiException('Voided purchases cannot be edited.');
        }
        final items = (row['items'] as List).whereType<PurchaseRow>().toList();
        final products = <int, PurchaseRow>{};
        final ids = items.map((i) => i['product_id'] as int).toSet().toList();
        for (var start = 0; start < ids.length; start += 5) {
          if (!mounted) return;
          await Future.wait(
            ids.skip(start).take(5).map((id) async {
              products[id] = await c.read('/products/$id') as PurchaseRow;
            }),
          );
        }
        if (!mounted) return;
        supplierId = row['supplier_id'] as int?;
        supplier.text = row['supplier_name'] ?? '';
        reference.text = row['reference_no'] ?? '';
        note.text = row['note'] ?? '';
        date = _day(row['purchase_date'] ?? row['created_at']);
        delivery = _day(row['expected_delivery']);
        method = row['payment_method'] ?? method;
        paid.text = saleNumber(row['paid_amount']).round().toString();
        autoPaid = false;
        for (final item in items) {
          lines.add(PurchaseLine(products[item['product_id']]!, item));
        }
      }
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
      return;
    }
    if (mounted) setState(() => loading = false);
  }

  @override
  void dispose() {
    session?.dispose();
    for (final field in [supplier, reference, paid, note]) {
      field.dispose();
    }
    for (final line in lines) {
      line.dispose();
    }
    scroll.dispose();
    super.dispose();
  }

  void move(int next, {String? message}) {
    if (scroll.hasClients) scroll.jumpTo(0);
    FocusScope.of(context).unfocus();
    setState(() {
      step = next;
      error = message;
    });
    if (next == 0 && message != null) {
      focusFormError(
        context,
        supplier.text.trim().isEmpty || supplier.text.length > 255
            ? supplier
            : reference,
      );
    }
  }

  Future<void> chooseSupplier() async {
    final row = await showMkSheet<PurchaseRow>(
      context,
      title: 'Choose supplier',
      layout: MkSheetLayout.picker,
      child: Builder(
        builder: (ctx) =>
            _Choices(c, (row) => Navigator.pop(ctx, row), suppliers: true),
      ),
    );
    selectSupplier(row);
  }

  void selectSupplier(PurchaseRow? row) {
    if (mounted && row != null) {
      setState(() {
        supplierData = row;
        supplierId = row['id'];
        supplier.text = row['name'];
        errors.remove('supplier_id');
      });
    }
  }

  void _changed() => session?.changed();
  void toggle(PurchaseRow product) {
    final i = lines.indexWhere((l) => l.product['id'] == product['id']);
    if (i >= 0) {
      removeLine(i);
      return;
    }
    setState(() {
      lines.add(PurchaseLine(product));
      error = null;
    });
  }

  void next() {
    errors = {};
    if (step == 0) {
      if (editing &&
          (supplier.text.trim().isEmpty ||
              reference.text.trim().isEmpty ||
              date.isEmpty)) {
        move(
          0,
          message: 'Enter the supplier, reference number and purchase date.',
        );
        return;
      }
      if (reference.text.trim().length > 255 ||
          supplier.text.trim().length > 255) {
        move(
          0,
          message: 'Use up to 255 characters for supplier and reference.',
        );
        return;
      }
    }
    if (step >= 1 && lines.isEmpty) {
      move(1, message: 'Select at least one product.');
      return;
    }
    if (step >= 2 && lines.any((l) => !l.valid)) {
      final l = lines.firstWhere((l) => !l.valid);
      focusFormError(
        context,
        saleNumber(l.qty.text) <= 0
            ? l.qty
            : saleNumber(l.free.text) < 0
            ? l.free
            : l.cost,
      );
      move(
        2,
        message: 'Enter a positive quantity and a non-negative unit cost for each item.',
      );
      return;
    }
    if (step == 2 && autoPaid) paid.text = '$total';
    if (step < 3) {
      move(step + 1);
      return;
    }
    if (amount < 0 || amount > total) {
      focusFormError(context, paid);
      setState(
        () => errors['paid_amount'] = 'Enter an amount between 0 and $total.',
      );
      return;
    }
    if (amount < total && supplierId == null) {
      if (scroll.hasClients) scroll.jumpTo(0);
      setState(
        () => errors['supplier_id'] = 'Choose a saved supplier for credit.',
      );
      return;
    }
    save();
  }

  Future<void> save() async {
    if (saving || uncertain || c.busy) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      final warnings = lines
          .where((l) => l.warning)
          .map((l) => l.product['name'])
          .join(', ');
      if (warnings != '') {
        final ok = await showMkConfirmation(
          context,
          title: 'Cost exceeds selling price',
          message:
              'Check the manual prices for $warnings. Receive this stock anyway?',
          confirmLabel: 'Receive stock',
        );
        if (!mounted || !ok) return;
      }
      operationId = newRequestId();
      final result = await c.submit(
        context,
        editing ? 'PUT' : 'POST',
        widget.id,
        {
          'operation_uuid': operationId,
          'supplier_id': supplierId,
          'supplier_name': supplier.text.trim(),
          'reference_no': reference.text.trim().isEmpty
              ? null
              : reference.text.trim(),
          'purchase_date': date.isEmpty ? null : date,
          'expected_delivery': delivery.isEmpty ? null : delivery,
          'payment_method': method,
          'paid_amount': amount,
          'note': note.text.trim(),
          'items': lines.map((l) => l.payload).toList(),
        },
      );
      if (!mounted || result == null) return;
      session?.finish();
      final count = (result['price_changes'] as List?)?.length ?? 0;
      showMkSnackBar(
        context,
        'Purchase #${result['id']} saved.${count > 0 ? ' $count prices updated.' : ''}',
        tone: MkTone.success,
      );
      if (ModalRoute.of(context)?.isCurrent == true) {
        context.pop();
      } else {
        setState(() => uncertain = true);
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.status == null ||
          e.status! >= 500 ||
          e.status! < 300 ||
          e.payload?['code'] == 'operation_exists') {
        session?.finish();
        setState(() {
          uncertain = true;
          error = 'Save not confirmed. Check purchase history before entering it again.';
        });
      } else {
        final fields = e.payload?['errors'];
        if (fields is Map) errors = Map<String, dynamic>.from(fields);
        move(
          errors.keys.any((k) => k.startsWith('items'))
              ? 2
              : errors.containsKey('paid_amount')
              ? 3
              : errors.isNotEmpty
              ? 0
              : step,
          message: e.message,
        );
        final inputs = {
          'supplier_id': supplier,
          'supplier_name': supplier,
          'reference_no': reference,
          'paid_amount': paid,
          'note': note,
          for (final (i, l) in lines.indexed) ...{
            'items.$i.quantity': l.qty,
            'items.$i.foc_quantity': l.free,
            'items.$i.unit_cost': l.cost,
          },
        };
        focusFormError(
          context,
          errors.keys
              .map((key) => inputs[key])
              .whereType<TextEditingController>()
              .firstOrNull,
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  String? fieldError(String name) {
    final v = errors[name];
    return v is List ? v.firstOrNull?.toString() : v?.toString();
  }

  Widget supplierControl() {
    final details = supplierData;
    return MkStack(
      gap: MkSpace.sm,
      children: [
        if (supplierId == null || editing)
          MkTextField(
            label: 'Supplier',
            stackedLabel: true,
            controller: supplier,
            textInputAction: TextInputAction.next,
            hint: 'Select or enter supplier',
            error: fieldError('supplier_id') ?? fieldError('supplier_name'),
            onChanged: (_) => setState(() {
              supplierId = null;
              supplierData = null;
              errors.remove('supplier_id');
            }),
            prefix: editing ? null : const MkIcon(MkIcons.shop),
            suffix: IconButton(
              tooltip: context.tr('Choose supplier'),
              onPressed: chooseSupplier,
              icon: const MkIcon(MkIcons.expand),
            ),
          )
        else
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _fieldLabel(context, 'Supplier'),
              InkWell(
                onTap: chooseSupplier,
                child: InputDecorator(
                  decoration: InputDecoration(
                    errorText: fieldError('supplier_id'),
                    suffixIcon: IconButton(
                      tooltip: context.tr('Clear supplier'),
                      icon: const MkIcon(MkIcons.close),
                      onPressed: () => setState(() {
                        supplierId = null;
                        supplierData = null;
                        supplier.clear();
                      }),
                    ),
                  ),
                  child: _identity(
                    context,
                    supplier.text,
                    lines: [
                      if (details?['address'] != null) details!['address'],
                      if (details?['phone'] != null) details!['phone'],
                      if ((details?['address'] ?? '') == '' &&
                          (details?['phone'] ?? '') == '')
                        'Saved supplier',
                    ],
                  ),
                ),
              ),
            ],
          ),
        if (!editing && c.canAddSupplier)
          MkButton(
            label: 'Add new supplier',
            icon: MkIcons.add,
            variant: MkButtonVariant.secondary,
            onPressed: () async => selectSupplier(
              await context.push<PurchaseRow>('/purchases/supplier/new'),
            ),
          ),
      ],
    );
  }

  Widget supplierSummary({bool review = false}) => MkPanel(
    child: _identity(
      context,
      supplier.text.trim().isEmpty ? 'Not specified' : supplier.text,
      lines: [
        'Supplier',
        if (review && reference.text.isNotEmpty) reference.text,
        if (review && date.isNotEmpty) _displayDate(date),
      ],
      trailing: review
          ? IconButton(
              tooltip: context.tr('Choose supplier'),
              onPressed: chooseSupplier,
              icon: const MkIcon(MkIcons.edit),
            )
          : MkButton(
              label: 'Change',
              variant: MkButtonVariant.secondary,
              onPressed: () => move(0),
            ),
    ),
  );
  Widget information() {
    final ref = MkTextField(
      label: 'Reference number',
      stackedLabel: true,
      controller: reference,
      textInputAction: TextInputAction.next,
      error: fieldError('reference_no'),
    );
    final purchaseDate = _DateField(
      'Purchase date',
      date,
      (v) => setState(() => date = v),
      compact: true,
    );
    final notes = MkTextField(
      label: 'Notes (optional)',
      hint: 'Add any notes (optional)',
      stackedLabel: true,
      controller: note,
      maxLines: 2,
      error: fieldError('note'),
      inputFormatters: editing ? null : [LengthLimitingTextInputFormatter(500)],
      onChanged: (_) => setState(() {}),
    );
    if (!editing) {
      return MkPanel(
        child: MkResponsiveColumns.inPanel(
          primary: MkStack(
            children: [
              supplierControl(),
              for (final field in const {
                'contact_person': 'Contact person',
                'phone': 'Phone number',
                'address': 'Address',
              }.entries)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _fieldLabel(context, field.value),
                    const SizedBox(height: MkSpace.xs),
                    InputDecorator(
                      decoration: const InputDecoration(),
                      child: Text(
                        (supplierData?[field.key] ?? '').toString().isEmpty
                            ? '—'
                            : supplierData![field.key].toString(),
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ),
                  ],
                ),
            ],
          ),
          secondary: MkStack(
            children: [
              _pair(ref, purchaseDate),
              notes,
              _caption(
                context,
                '${note.text.characters.length}/500',
                end: true,
              ),
            ],
          ),
        ),
      );
    }
    final details = MkPanel(
      title: 'Purchase information',
      child: MkStack(
        children: [
          _pair(supplierControl(), ref),
          _pair(
            purchaseDate,
            _DateField(
              'Expected delivery',
              delivery,
              (v) => setState(() => delivery = v),
              compact: true,
            ),
          ),
          notes,
          const MkNotice(
            message: 'Saving will recalculate stock and account balances.',
          ),
        ],
      ),
    );
    return MkResponsiveColumns.form(
      primary: details,
      secondary: MkStack(
        gap: MkSpace.sectionGap,
        children: [
          MkPanel(
            child: MkStack(
              gap: MkSpace.sm,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: MkLabel(
                        'Products (${lines.length})',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                    MkButton(
                      label: 'Add product',
                      icon: MkIcons.plusCircle,
                      variant: MkButtonVariant.secondary,
                      onPressed: () => move(1),
                    ),
                  ],
                ),
                for (final l in lines) ...[
                  const Divider(height: 1),
                  _identity(
                    context,
                    l.product['name'],
                    leading: _photo(c, l.product, size: 44),
                    lines: ['${l.unit} · ${c.money(l.cost.text)}'],
                    trailing: IconButton(
                      tooltip: context.tr('Remove ${l.product['name']}'),
                      icon: const MkIcon(MkIcons.delete),
                      onPressed: () => removeLine(lines.indexOf(l)),
                    ),
                  ),
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SizedBox(
                        width: 144,
                        child: SellQuantityControl(
                          value: saleNumber(l.qty.text),
                          label: 'Quantity for ${l.product['name']}',
                          onChanged: (v) {
                            if (v > 0) {
                              setState(() => l.qty.text = quantityLabel(v));
                            }
                          },
                        ),
                      ),
                      Text(
                        c.money(l.amount),
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          MkPanel(
            title: 'Purchase summary',
            child: MkStack(
              gap: MkSpace.xs,
              children: [
                MkKeyValue('Subtotal', c.money(total)),
                MkKeyValue('Discount', c.money(0)),
                _total(context, 'Total amount', c.money(total)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget number(
    String label,
    TextEditingController controller,
    String key, {
    bool decimal = false,
    bool inline = false,
  }) => MkTextField(
    key: ValueKey(key),
    label: label,
    stackedLabel: !inline,
    controller: controller,
    textInputAction: controller == paid
        ? TextInputAction.done
        : TextInputAction.next,
    error: fieldError(key),
    inputFormatters: [
      TextInputFormatter.withFunction(
        (old, next) =>
            RegExp(decimal ? r'^\d{0,10}(\.\d{0,3})?$' : r'^\d{0,14}$')
                .hasMatch(next.text)
            ? next
            : old,
      ),
    ],
    keyboardType: TextInputType.numberWithOptions(decimal: decimal),
    onChanged: (_) => setState(() {
      if (key == 'paid_amount') autoPaid = false;
      errors.remove(key);
    }),
  );
  Widget resultField(String label, String value, {bool highlight = false}) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _fieldLabel(context, label),
          const SizedBox(height: MkSpace.xs),
          InputDecorator(
            decoration: InputDecoration(
              filled: true,
              fillColor: highlight
                  ? Theme.of(context).colorScheme.primaryContainer
                  : Theme.of(context).colorScheme.surfaceContainerLow,
            ),
            child: Text(value, style: Theme.of(context).textTheme.bodyMedium),
          ),
        ],
      );
  Widget lineCard(PurchaseLine line, int i) {
    final product = line.product;
    final remove = IconButton(
      tooltip: context.tr('Remove ${product['name']}'),
      icon: const MkIcon(MkIcons.delete),
      onPressed: () => removeLine(i),
    );
    final unit = DropdownButtonFormField<String>(
      key: ValueKey(line.unit),
      initialValue: line.unit,
      isExpanded: true,
      items: [
        for (final u in line.units.keys)
          DropdownMenuItem(
            value: u,
            child: Text(u, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (v) {
        if (v != null && v != line.unit) {
          setState(() => line.changeUnit(v));
        }
      },
    );
    final conversion =
        '1 ${line.unit} = ${quantityLabel(line.factor)} ${line.base}';
    const warning = MkNotice(
      message: 'Cost exceeds a manual selling price.',
      tone: MkTone.warning,
    );
    return MkLineEditor(
      key: ObjectKey(line),
      first: i == 0,
      columns: const [
        ('Product', 20),
        ('Buying unit', 15),
        ('Paid qty', 14),
        ('FOC qty', 14),
        ('Unit cost', 17),
        ('Line total', 18),
      ],
      remove: remove,
      cells: () => [
        MkStack(
          gap: MkSpace.xs,
          children: [
            Text(
              product['name'],
              style: Theme.of(context).textTheme.titleSmall,
            ),
            _caption(context, product['sku'] ?? line.base),
          ],
        ),
        Semantics(label: context.tr('Buying unit'), child: unit),
        number(
          line.unit,
          line.qty,
          'items.$i.quantity',
          decimal: true,
          inline: true,
        ),
        number(
          line.base,
          line.free,
          'items.$i.foc_quantity',
          decimal: true,
          inline: true,
        ),
        number(line.unit, line.cost, 'items.$i.unit_cost', inline: true),
        Text(
          c.money(line.amount),
          style: Theme.of(context).textTheme.titleSmall,
        ),
      ],
      details: MkStack(
        children: [
          Wrap(
            spacing: MkSpace.lg,
            runSpacing: MkSpace.xs,
            children: [
              _caption(context, conversion),
              _caption(
                context,
                "${context.tr('Received quantity')}: ${quantityLabel(line.received)} ${line.base}",
              ),
              _caption(
                context,
                "${context.tr('Cost per ${line.base}')}: ${c.money(line.effective)}",
              ),
            ],
          ),
          if (line.warning) warning,
        ],
      ),
      card: () => MkPanel(
        child: MkStack(
          children: [
            _identity(
              context,
              product['name'],
              leading: _photo(c, product, size: 60),
              lines: [product['sku'] ?? line.base],
              trailing: remove,
            ),
            _pair(
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _fieldLabel(context, 'Buying unit'),
                  const SizedBox(height: MkSpace.xs),
                  unit,
                ],
              ),
              resultField('Conversion', conversion),
            ),
            _pair(
              number(
                'Paid qty (${line.unit})',
                line.qty,
                'items.$i.quantity',
                decimal: true,
              ),
              number(
                'FOC qty (${line.base})',
                line.free,
                'items.$i.foc_quantity',
                decimal: true,
              ),
            ),
            _pair(
              number(
                'Unit cost (${line.unit})',
                line.cost,
                'items.$i.unit_cost',
              ),
              resultField('Line total', c.money(line.amount), highlight: true),
            ),
            const Divider(height: 1),
            _pair(
              resultField(
                'Received quantity',
                '${quantityLabel(line.received)} ${line.base}',
              ),
              resultField('Cost per ${line.base}', c.money(line.effective)),
            ),
            if (line.warning) warning,
          ],
        ),
      ),
    );
  }

  Widget payment() => MkResponsiveColumns.form(
    primary: MkStack(
      gap: MkSpace.sectionGap,
      children: [
        supplierSummary(review: true),
        if (fieldError('supplier_id') != null)
          MkNotice(message: fieldError('supplier_id')!, tone: MkTone.danger),
        MkPanel(
          title:
              'Products (${lines.length} ${lines.length == 1 ? 'item' : 'items'})',
          child: MkStack(
            children: [
              for (final l in lines) ...[
                const Divider(height: 1),
                _itemSummary(
                  context,
                  leading: _photo(c, l.product),
                  name: l.product['name'],
                  info: 'Received ${quantityLabel(l.received)} ${l.base}',
                  unit: '${c.money(l.effective)} per ${l.base}',
                  total: c.money(l.amount),
                ),
              ],
            ],
          ),
        ),
        MkPanel(child: _total(context, 'Purchase total', c.money(total))),
      ],
    ),
    secondary: MkStack(
      gap: MkSpace.sectionGap,
      children: [
        MkPanel(
          title: 'Payment',
          child: MkStack(
            gap: MkSpace.sm,
            children: [
              _pair(
                MkSelect<String>(
                  label: 'Payment method',
                  value: method,
                  options: {
                    for (final v in {...methods, method})
                      v: context.paymentLabel(v),
                  },
                  onChanged: (v) => setState(() => method = v ?? method),
                ),
                number('Paid amount', paid, 'paid_amount', inline: true),
              ),
              Wrap(
                spacing: MkSpace.sm,
                children: [
                  ActionChip(
                    label: const MkLabel('Pay in full'),
                    onPressed: () => setState(() {
                      autoPaid = true;
                      paid.text = '$total';
                      errors.clear();
                    }),
                  ),
                  ActionChip(
                    label: const MkLabel('Unpaid'),
                    onPressed: () => setState(() {
                      autoPaid = false;
                      paid.text = '0';
                      errors.clear();
                    }),
                  ),
                ],
              ),
              const Divider(),
              _total(
                context,
                'Balance',
                c.money(total - amount),
                due: total > amount,
              ),
              if (total > amount)
                _caption(context, 'Shop owes supplier', end: true),
            ],
          ),
        ),
        if (editing)
          MkPanel(
            title: 'Resulting changes',
            child: MkStack(
              children: [
                for (final l in lines)
                  MkKeyValue(
                    l.product['name'],
                    '${quantityLabel(l.received)} ${l.base} received',
                  ),
                MkKeyValue('Supplier balance', c.money(total - amount)),
              ],
            ),
          ),
        MkPanel(
          title: 'Note',
          child: Text(note.text.isEmpty ? 'No note' : note.text),
        ),
      ],
    ),
  );
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: c.workspace,
    builder: (context, _) {
      if (!c.can(editing ? 'update' : 'create')) {
        return const MkNotice(
          message: 'You do not have permission to change purchases.',
        );
      }
      if (loading) {
        return ListView(
          padding: MkSpace.pagePadding,
          children: [
            if (error == null)
              const MkLoadingState()
            else ...[
              MkNotice(message: error!, tone: MkTone.danger),
              MkButton(label: 'Retry', onPressed: load),
            ],
          ],
        );
      }
      session ??= FormSession(
        context,
        c.workspace.formExits,
        snapshot,
        () => saving,
        key: editing || widget.draftId != null
            ? null
            : WorkStore.key(c.workspace.workScope, 'purchase'),
        restore: restoreDraft,
      );
      session!.changed();
      return Column(
        children: [
          _TransactionSteps(step, editing, saving || uncertain ? null : move),
          if (error != null)
            MkNotice(
              message: error!,
              tone: MkTone.danger,
              onDismiss: uncertain ? null : () => setState(() => error = null),
            ),
          if (uncertain && operationId != null)
            _CheckOperation(c.inventory.api, operationId!, (id) {
              session?.finish();
              showMkSnackBar(context, 'Record confirmed', tone: MkTone.success);
              c.records.clear();
              c.inventory.records.clear();
              c.inventory.sell.local?.invalidate();
              c.onContactChange?.call();
              unawaited(c.history.refreshLoaded());
              if (c.inventory.sell.enabled) {
                unawaited(c.inventory.sell.products.refreshLoaded());
              }
              context.pop();
            }),
          Expanded(
            child: MkMotion(
              value: step,
              effect: MkEffect.step,
              child: IgnorePointer(
                ignoring: saving,
                child: step == 1
                    ? _Choices(
                        c,
                        toggle,
                        selected: lines.map((l) => l.product['id']).toSet(),
                        summary: supplierSummary(),
                      )
                    : MkRefreshIndicator(
                        onRefresh: () async {
                          try {
                            await c.workspace.refresh();
                            if (mounted) await c.configure();
                          } catch (e) {
                            if (mounted) setState(() => error = e.toString());
                          }
                        },
                        child: ListView(
                          key: ValueKey(step),
                          controller: scroll,
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: MkSpace.pagePadding,
                          children: [
                            if (step == 0)
                              information()
                            else if (step == 2)
                              for (var i = 0; i < lines.length; i++)
                                Padding(
                                  padding: const EdgeInsets.only(
                                    bottom: MkSpace.sm,
                                  ),
                                  child: lineCard(lines[i], i),
                                )
                            else
                              payment(),
                          ],
                        ),
                      ),
              ),
            ),
          ),
          if (step == 2)
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: MkSpace.pageEdge,
                vertical: MkSpace.xs,
              ),
              child: _tint(
                context,
                _total(context, 'Purchase subtotal', c.money(total)),
              ),
            ),
          MkFormActions(
            secondary: MkButton(
              label: step == 0 || uncertain ? 'Cancel' : 'Previous',
              variant: MkButtonVariant.cancel,
              onPressed: saving
                  ? null
                  : () async {
                      if (step == 0 || uncertain) {
                        if (!await session!.leave() || !context.mounted) return;
                        context.pop();
                      } else {
                        move(step - 1);
                      }
                    },
            ),
            primary: MkButton(
              label: step < 3 ? 'Continue' : 'Save purchase',
              trailing:
                  MediaQuery.sizeOf(context).width > 370 &&
                      MediaQuery.textScalerOf(context).scale(14) < 17
                  ? const MkIcon(MkIcons.arrowRight, size: 18)
                  : null,
              busy: saving,
              onPressed: saving || uncertain ? null : next,
            ),
          ),
        ],
      );
    },
  );
}
