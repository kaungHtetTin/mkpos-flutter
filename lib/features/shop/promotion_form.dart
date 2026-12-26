part of 'orders.dart';

String _scheduleLocal(CatalogResource m, dynamic raw, String? timezone) {
  if (raw == null || raw == '') return '';
  final instant = DateTime.tryParse(raw.toString());
  if (instant == null) return '';
  var zone = m.c.location;
  if (timezone != null && timezone != zone.name) {
    try {
      zone = tz.getLocation(timezone);
    } on tz.LocationNotFoundException {
      zone = m.c.location;
    }
  }
  return tz.TZDateTime.from(instant, zone).toIso8601String().substring(0, 16);
}

extension _PromotionEditing on _EditorState {
  OrderData promotionPayload() {
    int number(
      OrderData row,
      String key, {
      String prefix = '',
      int min = 1,
      int max = 1000000000,
    }) {
      final value = int.tryParse(row[key].toString().trim());
      if (value == null || value < min || value > max) {
        errors['$prefix$key'] =
            "${t('Enter a whole number between')} $min – $max.";
      }
      return value ?? 0;
    }

    bool blank(dynamic v) => v == null || v.toString().trim().isEmpty;
    OrderData discount(OrderData r, [String prefix = '']) {
      final qty = r['quantity_limit'];
      final quantity = blank(qty) ? null : num.tryParse(qty.toString());
      if (!blank(qty) &&
          (quantity == null ||
              quantity < math.max(0.001, saleNumber(r['used_quantity'])) ||
              quantity > 1000000 ||
              !RegExp(r'^\d+(?:\.\d{1,3})?$').hasMatch(qty.toString()))) {
        errors['${prefix}quantity_limit'] = t(
          'Enter a valid quantity, with up to 3 decimal places.',
        );
      }
      return {
        'discount_type': r['discount_type'],
        'discount_value': number(
          r,
          'discount_value',
          prefix: prefix,
          max: r['discount_type'] == 'percentage' ? 99 : 1000000000,
        ),
        'quantity_limit': quantity,
      };
    }

    if (blank(form['name'])) errors['name'] = t('Promotion name is required.');
    final code = (form['code'] ?? '').toString().trim().toUpperCase();
    if (!flash && !RegExp(r'^[A-Z0-9_-]{1,40}$').hasMatch(code)) {
      errors['code'] = t(
        'Use letters, numbers, hyphens or underscores for the coupon code.',
      );
    }
    if (flash && !editing && products.isEmpty) {
      errors['product_id'] = t('Choose at least one product.');
    }
    if (!validSchedule) {
      errors['ends_at'] = t('End time must be later than start time.');
    }
    return {
      'type': form['type'],
      'name': form['name'].toString().trim(),
      'code': flash ? null : code,
      'product_id': flash ? form['product_id'] : null,
      ...discount(form),
      'enabled': form['enabled'],
      'minimum_subtotal': blank(form['minimum_subtotal'])
          ? 0
          : number(form, 'minimum_subtotal', min: 0),
      'usage_limit': blank(form['usage_limit'])
          ? null
          : number(
              form,
              'usage_limit',
              min: math.max(1, saleNumber(form['used_count']).toInt()),
              max: 1000000,
            ),
      for (final k in ['starts_at', 'ends_at'])
        k: blank(form[k]) ? null : form[k],
      if (flash && !editing)
        'items': [
          for (final (i, r) in products.indexed)
            {'product_id': r['product_id'], ...discount(r, 'items.$i.')},
        ],
    };
  }

  bool get validSchedule =>
      form['starts_at'] == '' ||
      form['ends_at'] == '' ||
      form['starts_at'].compareTo(form['ends_at']) < 0;
  Future<void> settings() async {
    if (!allowed || busy || !ready) return;
    final draft = Map<String, dynamic>.of(form);
    final input = controls.putIfAbsent(
      'defaultDiscount',
      TextEditingController.new,
    )..text = draft['discount_value'].toString();
    String? invalid;
    final ok = await showMkSheet<bool>(
      context,
      title: t('Default product discount'),
      child: StatefulBuilder(
        builder: (ctx, change) => MkStack(
          children: [
            Text(
              t(
                'Used for newly added products. Each product can have its own discount.',
              ),
            ),
            MkSelect<String>(
              stackedLabel: true,
              label: t('Discount type'),
              options: discountOptions,
              value: draft['discount_type'],
              onChanged: (v) => change(() => draft['discount_type'] = v),
            ),
            MkTextField(
              label: t('Discount value'),
              stackedLabel: true,
              controller: input,
              error: invalid,
              keyboardType: TextInputType.number,
            ),
            MkButton(
              label: t('Done'),
              onPressed: () {
                final v = int.tryParse(input.text),
                    max = draft['discount_type'] == 'percentage'
                        ? 99
                        : 1000000000;
                if (v == null || v < 1 || v > max) {
                  change(
                    () => invalid =
                        "${t('Enter a whole number between')} 1 – $max.",
                  );
                  return;
                }
                draft['discount_value'] = v;
                Navigator.pop(ctx, true);
              },
            ),
          ],
        ),
      ),
    );
    if (ok == true && mounted) update(() => form.addAll(draft));
  }

  Future<void> pick() async {
    if (!validSchedule) {
      update(() => showError(t('End time must be later than start time.')));
      return;
    }
    final selected = await showMkSheet<List<OrderData>>(
      context,
      title: t('Select products'),
      layout: MkSheetLayout.picker,
      child: _PromotionPicker(m, form, widget.id, products),
    );
    if (!mounted || selected == null || selected.isEmpty) return;
    update(() {
      errors.clear();
      error = null;
      if (editing) {
        form['product_id'] = selected.first['id'];
        form['product_name'] = selected.first['name'];
        return;
      }
      final old = {for (final r in products) r['product_id']: r};
      products.clear();
      for (final row in selected) {
        products.add(
          old[row['id']] ??
              {
                ...row,
                'product_id': row['id'],
                'discount_type': form['discount_type'],
                'discount_value': form['discount_value'],
                'quantity_limit': '',
              },
        );
      }
      controls.removeWhere((key, v) {
        if (!key.contains('.') ||
            products.any((r) => key.startsWith("${r['product_id']}."))) {
          return false;
        }
        v.dispose();
        return true;
      });
    });
  }

  Map<String, String> get discountOptions => {
    'percentage': t('Percentage'),
    'fixed': t('Fixed amount'),
  };
  Widget discountFields(OrderData r, {int? index, bool coupon = false}) {
    final prefix = index == null ? '' : 'items.$index.';
    final amount = field(
      'discount_value',
      'Discount value',
      prefix: prefix,
      row: r,
      keyboard: TextInputType.number,
      suffix: Padding(
        padding: const EdgeInsets.all(12),
        child: Text(r['discount_type'] == 'percentage' ? '%' : m.currency),
      ),
    );
    return MkStack(
      children: [
        if (coupon) ...[
          Text(t('Discount type')),
          _pairs(
            context,
            [
              for (final k in discountOptions.keys)
                ChoiceChip(
                  showCheckmark: false,
                  avatar: MkIcon(
                    k == 'percentage' ? MkIcons.percent : MkIcons.payment,
                    size: 18,
                  ),
                  label: Text(
                    t(k == 'percentage' ? 'Percent' : 'Fixed amount'),
                  ),
                  selected: form['discount_type'] == k,
                  onSelected: (_) => update(() => form['discount_type'] = k),
                ),
            ],
            minimum:
                MediaQuery.textScalerOf(context).scale(13) > 15 ||
                    m.c.w.auth.myanmar
                ? 190
                : 146,
          ),
        ] else
          select(
            'discount_type',
            'Discount type',
            discountOptions,
            row: r,
            prefix: prefix,
          ),
        if (coupon)
          amount
        else
          _pairs(context, [
            amount,
            field(
              'quantity_limit',
              'Quantity limit (optional)',
              row: r,
              prefix: prefix,
              keyboard: const TextInputType.numberWithOptions(decimal: true),
            ),
          ], minimum: 142),
      ],
    );
  }

  Widget date(String name, String label) {
    final value = form[name] as String, day = DateTime.tryParse(value);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(t(label)),
        const SizedBox(height: 4),
        InkWell(
          key: ValueKey(name),
          onTap: () async {
            final selected = await showDatePicker(
              context: context,
              initialDate: day ?? m.c.today,
              firstDate: DateTime(1),
              lastDate: DateTime(9999, 12, 31),
            );
            if (mounted && selected != null) {
              update(
                () => form[name] =
                    "${selected.toIso8601String().substring(0, 10)}T00:00",
              );
            }
          },
          child: InputDecorator(
            decoration: InputDecoration(
              constraints: const BoxConstraints(
                minHeight: AppLayout.touchTarget,
              ),
              errorText: errors[name],
              suffixIcon: day == null
                  ? const MkIcon(MkIcons.calendarBlank, size: 17)
                  : IconButton(
                      tooltip: "${t('Clear')} ${t(label)}",
                      onPressed: () => update(() => form[name] = ''),
                      icon: const MkIcon(MkIcons.close, size: 18),
                    ),
            ),
            child: Text(
              day == null ? '—' : _reportDate(value.substring(0, 10)),
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> promotion() {
    final enabled = Row(
      children: [
        Expanded(child: Text(t(flash ? 'Enable sale' : 'Enabled'))),
        Switch(
          value: form['enabled'],
          onChanged: (v) => update(() => form['enabled'] = v),
        ),
      ],
    );
    final used = form[flash ? 'used_quantity' : 'used_count'] ?? 0,
        limit = form[flash ? 'quantity_limit' : 'usage_limit'];
    final locked = editing && saleNumber(form['used_count']) > 0;
    return [
      if (editing)
        panel([
          Row(
            children: [
              _promotionIcon(context, flash),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      (flash ? form['name'] : form['code']) ?? '',
                      style: _strong,
                    ),
                    _promotionStatus(m, form),
                  ],
                ),
              ),
            ],
          ),
        ]),
      panel([
        field('name', 'Promotion name', limit: 255),
        if (flash)
          enabled
        else ...[
          _small(context, t('This name is for your reference only.')),
          field('code', 'Coupon code', limit: 40),
          _small(context, t('Customers will enter this code at checkout.')),
        ],
      ]),
      if (!flash) ...[
        panel([discountFields(form, coupon: true)]),
        panel([
          Text(t('Purchase requirements (optional)'), style: _strong),
          field(
            'minimum_subtotal',
            'Minimum subtotal',
            keyboard: TextInputType.number,
          ),
          _small(
            context,
            t('Minimum purchase amount before discount is applied.'),
          ),
        ]),
        panel([
          Text(t('Usage limits (optional)'), style: _strong),
          field(
            'usage_limit',
            'Usage limit (optional)',
            keyboard: TextInputType.number,
            live: true,
          ),
          _small(context, t('Leave empty for no limit.')),
        ]),
      ],
      panel([
        Text(t(flash ? 'Schedule' : 'Availability'), style: _strong),
        if (!flash) enabled,
        _pairs(context, [
          date('starts_at', 'Starts at (optional)'),
          date('ends_at', 'Ends at (optional)'),
        ], minimum: 142),
        _small(
          context,
          "${t('Business timezone')} · $timezone. ${t('Empty dates have no time restriction.')}",
        ),
        _small(context, t('Selected dates use 00:00:00.')),
      ]),
      if (flash)
        panel([
          Text(t('Products'), style: _strong),
          if (editing)
            Text(form['product_name'] ?? '')
          else
            Text("${products.length} ${t('of 100 selected')}"),
          MkButton(
            variant: MkButtonVariant.secondary,
            icon: MkIcons.add,
            label: t(editing ? 'Change product' : 'Choose products'),
            onPressed: locked ? null : pick,
            trailing: const MkIcon(MkIcons.chevronRight),
          ),
          if (locked)
            _small(
              context,
              t(
                'This used flash sale must keep its original product and online unit.',
              ),
            ),
          if (editing)
            discountFields(form)
          else
            for (final (index, r) in products.indexed) ...[
              const Divider(height: 1),
              Row(
                children: [
                  _productImage(m, r, size: 40),
                  const SizedBox(width: 8),
                  Expanded(child: Text(r['name'], style: _strong)),
                  IconButton(
                    tooltip: "${t('Remove')} ${r['name']}",
                    icon: const MkIcon(MkIcons.delete),
                    onPressed: () => update(() {
                      products.removeAt(index);
                      errors.clear();
                      for (final k in ['quantity_limit', 'discount_value']) {
                        controls.remove("${r['product_id']}.$k")?.dispose();
                      }
                    }),
                  ),
                ],
              ),
              KeyedSubtree(
                key: ValueKey(r['product_id']),
                child: discountFields(r, index: index),
              ),
            ],
        ]),
      if (editing)
        panel([
          Text(t('Usage so far'), style: _strong),
          Text("$used / ${saleNumber(limit) > 0 ? limit : t('Unlimited')}"),
          if (saleNumber(limit) > 0)
            LinearProgressIndicator(
              value: (saleNumber(used) / saleNumber(limit)).clamp(0.0, 1.0),
            ),
        ]),
    ];
  }
}
