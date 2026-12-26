part of 'settings.dart';

extension _Prices on _SettingsState {
  List<String> get names =>
      (original['items'] as List? ?? []).whereType<String>().toList();
  int usage(String name) =>
      int.tryParse(original['usage']?[name].toString() ?? '0') ?? 0;
  _Row rule(String name) =>
      (original['rules'] as List? ?? []).whereType<_Row>().firstWhere(
        (r) => r['name'].toString().toLowerCase() == name.toLowerCase(),
        orElse: () => {},
      );
  void initPrice() {
    final name = section == 'new' ? '' : parts[2];
    if (section == 'edit' && !names.contains(name)) {
      throw const ApiException('Price type not found.');
    }
    draft = {
      'pricing_mode': 'manual',
      'markup_percent': 0,
      'minimum_profit': 0,
      'rounding': 1,
      ...rule(name),
      'name': name,
      'apply_to_existing': '0',
    };
  }

  Future<void> priceWrite(String path, String method, _Row body) async {
    final response = await inventoryAction(context, (pin) {
      if (!current) throw const ApiException('Account changed.');
      return api.request(
        path,
        method: method,
        body: {...body, 'authorization_pin': ?pin},
      );
    });
    if (!current || response == null) return;
    if (response is! _Row || response['items'] is! List) {
      throw const ApiException('Refresh to check price types.');
    }
    widget.page.onSaved(response);
    if (priceEdit) {
      back(response);
    } else {
      redraw(() => original = response);
    }
  }

  Future<void> savePrice() async {
    final name = value('name').trim();
    if (name.isEmpty || name.length > 50 || name.contains(RegExp(r'[,/\\]'))) {
      throw const ApiException(
        'Enter a name up to 50 characters without commas or slashes.',
      );
    }
    final auto = value('pricing_mode') == 'automatic';
    final markup = double.tryParse(value('markup_percent')),
        minimum = int.tryParse(value('minimum_profit'));
    if (auto &&
        (markup == null ||
            !markup.isFinite ||
            markup < 0 ||
            markup > 1000 ||
            minimum == null ||
            minimum < 0)) {
      throw const ApiException(
        'Enter markup from 0 to 1000% and a non-negative whole minimum profit.',
      );
    }
    final edit = section == 'edit';
    await priceWrite(
      edit ? '/price-types/${Uri.encodeComponent(parts[2])}' : '/price-types',
      edit ? 'PUT' : 'POST',
      {
        'name': name,
        'pricing_mode': value('pricing_mode'),
        'markup_percent': markup ?? 0,
        'rounding': int.tryParse(value('rounding')) ?? 1,
        'minimum_profit': minimum ?? 0,
        'apply_to_existing': edit && auto && value('apply_to_existing') == '1',
      },
    );
  }

  Future<void> priceActions(String name) async {
    final used = usage(name), canDelete = used == 0 && names.length > 1;
    final result = await showMkSheet<String>(
      context,
      title: 'Price type actions',
      layout: MkSheetLayout.menu,
      child: Column(
        children: [
          Padding(padding: MkSpace.pagePadding, child: Text(name)),
          const MkSheetAction(
            value: 'edit',
            icon: MkIcons.edit,
            label: 'Edit price type',
            subtitle: 'Update its name and pricing rule',
          ),
          MkSheetAction(
            value: 'delete',
            icon: MkIcons.delete,
            label: 'Delete price type',
            enabled: canDelete,
            destructive: true,
            subtitle: used > 0
                ? 'Used by $used products'
                : names.length <= 1
                ? 'At least one price type is required'
                : 'Remove this unused price type',
          ),
        ],
      ),
    );
    if (!mounted || !current) return;
    if (result == 'edit') {
      return open('prices/${Uri.encodeComponent(name)}/edit');
    }
    if (result == 'delete' &&
        canDelete &&
        await showMkConfirmation(
          context,
          title: 'Delete price type?',
          message: 'Remove $name? Only unused price types can be deleted.',
          confirmLabel: 'Delete',
          danger: true,
        )) {
      await run(
        () => priceWrite(
          '/price-types/${Uri.encodeComponent(name)}',
          'DELETE',
          {},
        ),
      );
    }
  }

  List<Widget> prices() => [
    small(
      'Create and manage price types. Each type can be set manually or calculated automatically.',
    ),
    if (names.isEmpty)
      MkEmptyState(
        title: 'No price types yet',
        message: 'Add a price type to set manual or automatic prices.',
        icon: MkIcons.tag,
        action: MkButton(
          label: 'New price type',
          onPressed: busy ? null : () => open('prices/new'),
        ),
      ),
    for (final name in names)
      MkPanel(
        child: Row(
          children: [
            Expanded(
              child: MkStack(
                gap: MkSpace.labelGap,
                children: [
                  Text(name, style: Theme.of(context).textTheme.titleMedium),
                  small(
                    rule(name)['pricing_mode'] == 'automatic'
                        ? '${rule(name)['markup_percent']}% markup · round ${rule(name)['rounding']}'
                        : 'Manual pricing',
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: MkBadge(
                      '${usage(name)} ${usage(name) == 1 ? 'product' : 'products'}',
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: context.tr('Actions for $name'),
              icon: const MkIcon(MkIcons.more),
              onPressed: () => priceActions(name),
            ),
          ],
        ),
      ),
  ];
  List<Widget> priceForm() {
    final auto = value('pricing_mode') == 'automatic';
    final step = int.tryParse(value('rounding')) ?? 1;
    final cost =
        1000 +
        math.max(
          (double.tryParse(value('markup_percent')) ?? 0) * 10,
          int.tryParse(value('minimum_profit')) ?? 0,
        );
    return [
      panel('Name', [
        field('name', 'Price type name'),
      ], 'A name to identify this price type.'),
      panel('Pricing mode', [
        RadioGroup<String>(
          groupValue: value('pricing_mode'),
          onChanged: (v) => update('pricing_mode', v),
          child: Column(
            children: [
              for (final (id, title, description) in const [
                ('manual', 'Manual', 'Set prices manually for each product.'),
                (
                  'automatic',
                  'Automatic',
                  'Calculate prices from buying cost, markup and rounding.',
                ),
              ])
                RadioListTile<String>(
                  contentPadding: EdgeInsets.zero,
                  value: id,
                  title: MkLabel(
                    title,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  subtitle: small(description),
                ),
            ],
          ),
        ),
      ], 'Choose how prices are calculated for each product.'),
      panel('Automatic pricing settings', [
        number('markup_percent', 'Markup %', enabled: auto),
        select('rounding', 'Round up to', {
          for (final i in {1, 10, 50, 100, 500, 1000, step}) '$i': '$i Ks',
        }, enabled: auto),
        number('minimum_profit', 'Minimum profit', enabled: auto),
        if (auto && cost.isFinite && step > 0)
          MkNotice(
            message:
                'For a cost of 1,000, the calculated price is ${(cost / step).ceil() * step}.',
          ),
      ], 'Set how to calculate the selling price from cost.'),
      if (section == 'edit')
        panel('Usage', [small('Used by ${usage(parts[2])} active products.')]),
      if (auto && section == 'edit')
        panel('Apply to existing products', [
          toggle('apply_to_existing', 'Apply to existing products'),
          small('Replaces current prices using the latest buying cost.'),
        ]),
    ];
  }
}
