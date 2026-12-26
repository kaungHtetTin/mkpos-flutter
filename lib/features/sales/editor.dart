part of '../transactions/transactions.dart';

class _EditLine {
  SaleLine line;
  final TextEditingController price;
  _EditLine(this.line)
    : price = TextEditingController(text: line.unitPrice.round().toString());
  factory _EditLine.saved(SaleRow r) => _EditLine(
    SaleLine(
      product: {
        ...r,
        'id': r['product_id'],
        'name': r['product_name'],
        'base_unit': r['unit_name'],
      },
      priceType: r['price_type'] ?? 'Retail',
      unitPrice: saleNumber(r['unit_price']),
      quantity: saleNumber(r['quantity']),
      free: saleNumber(r['foc_quantity']),
    ),
  );
}

class _SaleEditor extends StatefulWidget {
  final SalesController controller;
  final SaleRow row;
  const _SaleEditor({required this.controller, required this.row});
  @override
  State<_SaleEditor> createState() => _SaleEditorState();
}

class _SaleEditorState extends State<_SaleEditor> {
  SalesController get c => widget.controller;
  final scroll = ScrollController();
  late final lines = (widget.row['items'] as List)
      .cast<SaleRow>()
      .map(_EditLine.saved)
      .toList();
  late final discount = TextEditingController(
    text: saleNumber(widget.row['discount']).round().toString(),
  );
  late final paid = TextEditingController(
    text: saleNumber(widget.row['paid_amount']).round().toString(),
  );
  late SaleRow? customer = widget.row['customer_id'] == null
      ? null
      : {'id': widget.row['customer_id'], 'name': widget.row['customer_name']};
  late String method =
      ['FOC', 'Credit', null, ''].contains(widget.row['payment_method'])
      ? c.paymentMethods.first
      : widget.row['payment_method'];
  int step = 0;
  bool loading = false;
  String? error;
  SaleTotals get totals =>
      SaleTotals(lines.map((l) => l.line).toList(), discount.text, paid.text);
  @override
  void dispose() {
    scroll.dispose();
    discount.dispose();
    paid.dispose();
    for (final l in lines) {
      l.price.dispose();
    }
    super.dispose();
  }

  void top() {
    if (scroll.hasClients) scroll.jumpTo(0);
  }

  void fail(String message) {
    setState(() => error = message);
    top();
  }

  void changeStep(int next) {
    if (loading) return;
    if (next == 1 &&
        (lines.isEmpty ||
            lines.any(
              (l) => l.line.quantity + l.line.free <= 0 || l.price.text.isEmpty,
            ))) {
      fail('Enter a price and a sold or free quantity for every product.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      step = next;
      error = null;
    });
    top();
  }

  Future<void> add() async {
    final chosen = <Object, SaleRow>{};
    final added = await showMkSheet<bool>(
      context,
      title: 'Add product',
      layout: MkSheetLayout.picker,
      child: StatefulBuilder(
        builder: (ctx, change) => Column(
          children: [
            Expanded(
              child: _Choices(
                c,
                (row) => change(() {
                  final id = row['id'];
                  if (chosen.remove(id) == null) chosen[id] = row;
                }),
                selected: chosen.keys.toSet(),
              ),
            ),
            MkFormActions(
              secondary: MkButton(
                label: 'Clear all',
                variant: MkButtonVariant.cancel,
                onPressed: chosen.isEmpty ? null : () => change(chosen.clear),
              ),
              primary: MkButton(
                label:
                    'Add ${chosen.length} ${chosen.length == 1 ? 'product' : 'products'}',
                onPressed: chosen.isEmpty
                    ? null
                    : () => Navigator.pop(ctx, true),
              ),
            ),
          ],
        ),
      ),
    );
    if (!mounted || added != true) return;
    final type = c.priceTypes.first;
    setState(() {
      error = null;
      for (final product in chosen.values) {
        lines.add(
          _EditLine(
            SaleLine(
              product: product,
              priceType: type,
              unitPrice: productPrice(product, type),
            ),
          ),
        );
      }
    });
  }

  Future<void> priceType(_EditLine item, String? type) async {
    if (type == null || loading || item.line.priceType == type) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final product = await c.read('/products/${item.line.id}') as SaleRow;
      if (!mounted) return;
      final prices = (product['prices'] as List? ?? []).whereType<Map>();
      final value =
          prices
              .where(
                (p) => p['name'].toString().toLowerCase() == type.toLowerCase(),
              )
              .firstOrNull?['price'] ??
          (type.toLowerCase() == 'retail' ? product['price'] : null);
      final price = double.tryParse('$value');
      if (price == null || !price.isFinite || price < 0) {
        throw ApiException('$type price is not set for ${item.line.name}.');
      }
      item.price.text = price.round().toString();
      item.line = item.line.copyWith(type: type, price: price);
    } catch (e) {
      if (mounted) fail(e.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> chooseCustomer() async {
    final selected = await showSellCustomerPicker(
      context,
      c.inventory.sell,
      editingSale: true,
      selected: customer,
    );
    if (mounted && selected != null) {
      setState(() {
        customer = selected['walk_in'] == true ? null : selected;
        error = null;
      });
    }
  }

  Future<void> save() async {
    if (loading || c.busy) return;
    final total = totals;
    if (total.unpaid > 0 && customer == null) {
      fail('Select a customer for the unpaid balance.');
      return;
    }
    if (saleNumber(discount.text) > total.subtotal) {
      fail('Discount cannot exceed the subtotal.');
      return;
    }
    final free = lines.every((i) => i.line.quantity == 0);
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final saved = await c.submit(context, 'PUT', widget.row['id'], {
        'items': [
          for (final i in lines)
            {...i.line.toPayload(), 'product_name': i.line.name},
        ],
        'discount': total.discount,
        'payment_type': total.unpaid > 0 ? 'credit' : 'cash',
        'payment_method': free
            ? 'FOC'
            : total.unpaid > 0 && total.paid == 0
            ? 'Credit'
            : method,
        'paid_amount': total.paid,
        'customer_id': customer?['id'],
      });
      if (!mounted ||
          saved == null ||
          ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      showMkSnackBar(context, 'Sale updated.', tone: MkTone.success);
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        final fields = (e is ApiException) ? (e.payload?['errors']) : null;
        fail(
          fields is Map && fields.isNotEmpty
              ? fields.values.expand((v) => v is List ? v : [v]).join('\n')
              : e.toString(),
        );
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Widget number(
    String label,
    TextEditingController field, {
    ValueChanged<String>? changed,
  }) => MkTextField(
    label: label,
    controller: field,
    keyboardType: TextInputType.number,
    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
    onChanged: (v) => setState(() => changed?.call(v)),
  );
  Widget lineCard(_EditLine item) {
    final l = item.line;
    Widget control(bool free) => SellQuantityControl(
      value: free ? l.free : l.quantity,
      label: free ? 'FOC for ${l.name}' : l.name,
      onChanged: (v) => setState(
        () => item.line = free
            ? item.line.copyWith(free: v)
            : item.line.copyWith(quantity: v),
      ),
    );
    Widget quantity(bool free) => MkStack(
      gap: MkSpace.xs,
      children: [
        _caption(context, free ? 'Free (FOC)' : 'Sold quantity'),
        control(free),
      ],
    );
    final remove = IconButton(
      tooltip: context.tr('Remove ${l.name}'),
      icon: MkIcon(MkIcons.delete, color: Theme.of(context).colorScheme.error),
      onPressed: () {
        setState(() => lines.remove(item));
        item.price.dispose();
      },
    );
    final type = MkSelect<String>(
      label: 'Price type',
      value: l.priceType,
      options: {
        for (final t in [...c.priceTypes, l.priceType]) t: t,
      },
      onChanged: (v) => priceType(item, v),
    );
    final price = number(
      'Price (${c.inventory.sell.currency})',
      item.price,
      changed: (v) => item.line = item.line.copyWith(price: saleNumber(v)),
    );
    return MkLineEditor(
      key: ObjectKey(item),
      first: identical(item, lines.first),
      columns: const [
        ('Product', 21),
        ('Price type', 17),
        ('Price', 15),
        ('Sold quantity', 18),
        ('Free (FOC)', 18),
        ('Line total', 15),
      ],
      remove: remove,
      cells: () => [
        MkStack(
          gap: MkSpace.xs,
          children: [
            Text(l.name, style: Theme.of(context).textTheme.titleSmall),
            _caption(
              context,
              [
                l.baseUnit,
                if (l.product['sku'] != null) l.product['sku'],
              ].join(' \u00b7 '),
            ),
          ],
        ),
        type,
        price,
        control(false),
        control(true),
        Text(
          c.money(l.lineTotal),
          style: Theme.of(context).textTheme.titleSmall,
        ),
      ],
      card: () => MkPanel(
        child: MkStack(
          gap: MkSpace.sm,
          children: [
            _identity(
              context,
              l.name,
              leading: _photo(c, l.product),
              lines: [
                l.baseUnit,
                if (l.product['sku'] != null) "SKU ${l.product['sku']}",
              ],
              trailing: remove,
            ),
            _pair(type, price),
            _pair(quantity(false), quantity(true)),
            _total(context, 'Line total', c.money(l.lineTotal)),
          ],
        ),
      ),
    );
  }

  List<Widget> cart() => [
    MkPanel(
      child: _identity(
        context,
        _receipt(widget.row),
        leading: _mark(context, MkIcons.sales),
        lines: [
          _saleDate(widget.row),
          lines.map((l) => l.line.priceType).toSet().length == 1
              ? lines.first.line.priceType
              : 'Mixed prices',
        ],
      ),
    ),
    Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        MkLabel(
          '${lines.length} ${lines.length == 1 ? 'item' : 'items'}',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        MkButton(
          label: 'Add product',
          icon: MkIcons.add,
          variant: MkButtonVariant.secondary,
          onPressed: add,
        ),
      ],
    ),
    for (final item in lines) lineCard(item),
    _total(context, 'Subtotal', c.money(totals.subtotal)),
  ];
  List<Widget> checkout() {
    final t = totals;
    return [
      MkResponsiveColumns.form(
        primary: MkStack(
          gap: MkSpace.sectionGap,
          children: [
            MkPanel(
              title: 'Customer',
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const MkIcon(MkIcons.customer),
                title: Text(
                  customer?['name'] ?? context.tr('Walk-in customer'),
                ),
                trailing: const MkIcon(MkIcons.chevronRight),
                onTap: chooseCustomer,
              ),
            ),
            MkPanel(
              title: 'Order summary',
              child: MkStack(
                children: [
                  _total(
                    context,
                    'Subtotal (${lines.length} ${lines.length == 1 ? 'item' : 'items'})',
                    c.money(t.subtotal),
                  ),
                  number('Discount', discount),
                  _total(context, 'Total', c.money(t.total)),
                ],
              ),
            ),
          ],
        ),
        secondary: MkPanel(
          title: 'Payment',
          child: MkStack(
            children: [
              number('Amount paid now', paid),
              MkFieldWidth(
                maxWidth: AppLayout.numberWidth,
                child: SizedBox(
                  width: double.infinity,
                  child: MkButton(
                    label: 'Pay full',
                    variant: MkButtonVariant.secondary,
                    onPressed: () =>
                        setState(() => paid.text = t.total.toString()),
                  ),
                ),
              ),
              _fieldLabel(context, 'Payment method'),
              Wrap(
                spacing: MkSpace.sm,
                runSpacing: MkSpace.xs,
                children: [
                  for (final m in {...c.paymentMethods, method})
                    MkChoiceButton(
                      label: m,
                      selected: m == method,
                      onPressed: () => setState(() => method = m),
                    ),
                ],
              ),
              _total(context, 'Balance', c.money(t.unpaid), due: t.unpaid > 0),
              _caption(
                context,
                t.unpaid > 0 ? 'Customer owes shop' : 'Paid in full',
              ),
              if (t.change > 0) _total(context, 'Change', c.money(t.change)),
            ],
          ),
        ),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Expanded(
        child: IgnorePointer(
          ignoring: loading,
          child: MkRefreshIndicator(
            onRefresh: () async {
              await c.workspace.refresh();
              if (mounted) setState(() {});
            },
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              controller: scroll,
              padding: MkSpace.pagePadding,
              child: MkStack(
                gap: MkSpace.sectionGap,
                children: [
                  _TransactionSteps(
                    step,
                    true,
                    changeStep,
                    stages: const ['Cart', 'Checkout'],
                  ),
                  if (error != null)
                    MkNotice(message: error!, tone: MkTone.danger),
                  if (loading) const MkLoadingState(),
                  ...(step == 0 ? cart() : checkout()),
                ],
              ),
            ),
          ),
        ),
      ),
      MkFormActions(
        secondary: MkButton(
          label: step == 0 ? 'Cancel' : 'Previous',
          variant: MkButtonVariant.cancel,
          onPressed: loading
              ? null
              : () {
                  if (step == 0) {
                    context.pop();
                  } else {
                    changeStep(0);
                  }
                },
        ),
        primary: MkButton(
          label: step == 0 ? 'Continue' : 'Save changes',
          busy: loading,
          onPressed: step == 0 ? () => changeStep(1) : save,
        ),
      ),
    ],
  );
}
