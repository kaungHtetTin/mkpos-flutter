part of 'shop_configuration.dart';

extension _CheckoutConfiguration on _ConfigurationState {
  int get limit => method ? 20 : 100;
  String get addLabel => method ? 'Add payment method' : 'Add delivery zone';
  void initCheckout() {
    if (editing) {
      final item = rows
          .where((r) => r['id'].toString() == sub.split('/').first)
          .firstOrNull;
      if (item == null) {
        throw ApiException(t('This record is no longer available.'));
      }
      form.addAll(item);
    } else {
      if (rows.length >= limit) {
        throw ApiException(
          t('The maximum number of records has been reached.'),
        );
      }
      form.addAll(
        method ? {'type': 'transfer', 'is_active': true} : {'fee': 0},
      );
    }
  }

  Future<void> checkoutMenu(_Row row) async {
    final kind = method ? 'payment method' : 'delivery zone';
    final action = await showMkSheet<String>(
      context,
      localizeTitle: false,
      title: row['name'],
      layout: MkSheetLayout.menu,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (can('update'))
            MkSheetAction(
              value: 'edit',
              label: t('Edit $kind'),
              icon: MkIcons.edit,
            ),
          if (can('delete'))
            MkSheetAction(
              value: 'delete',
              label: t('Delete $kind'),
              destructive: true,
              icon: MkIcons.delete,
            ),
        ],
      ),
    );
    if (!active || action == null) return;
    final id = Uri.encodeComponent(row['id'].toString());
    if (action == 'edit' && can('update')) await open('$path/$id/edit');
    if (action == 'delete' &&
        await confirm(
          'Delete $kind',
          '${row['name']}\n${t('Existing orders will keep their recorded details.')}',
          'Delete',
        ) &&
        can('delete')) {
      await run(() async {
        await request('$endpoint/$id', method: 'DELETE');
        rows.remove(row);
      });
    }
  }

  List<Widget> checkoutList() => [
    if (method)
      panel('', [
        hint(
          'These are the ways you receive payments for shop orders. You can set up to 20 payment methods.',
        ),
        heading('${rows.length} ${t('of 20')}'),
      ])
    else ...[
      if (!shopFlag(form['_hide']))
        MkNotice(
          message: t(
            'Set the delivery options your customers can choose at checkout.',
          ),
          onDismiss: () => update(() {
            form['_hide'] = true;
          }),
        ),
      hint('${rows.length} ${t('of 100 delivery options')}'),
    ],
    if (rows.isEmpty)
      MkEmptyState(
        title: t(
          method ? 'No payment methods yet.' : 'No delivery options yet.',
        ),
        message: t(
          method
              ? 'Add a manual payment method for checkout.'
              : 'Add a delivery zone and the fee customers pay at checkout.',
        ),
        icon: method ? MkIcons.creditCard : MkIcons.truck,
        action: can('create')
            ? button(addLabel, () => open('$path/new'), primary: true)
            : null,
      ),
    if (rows.isNotEmpty)
      checkoutTable.layout(
        (table) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (table) checkoutTable.header(),
            for (final row in rows.take(visible))
              Padding(
                padding: EdgeInsets.only(
                  bottom: table ? 0 : MkSpace.sectionGap,
                ),
                child: checkoutRow(row, table),
              ),
          ],
        ),
      ),
  ];
  MkRecordTable get checkoutTable => MkRecordTable(
    method
        ? [
            ('Method name', 4),
            ('Payment type', 3),
            ('Bank account details', 4),
            ('Status', 3),
          ]
        : [('Option name', 6), ('Fee', 3)],
    minWidth: 728,
  );
  Widget checkoutRow(_Row row, bool table) {
    final cash = row['type'] == 'cash',
        active = shopFlag(row['is_active'] ?? true),
        no = (row['account_no'] ?? '').toString();
    final account = [
      if ((row['account_name'] ?? '') != '')
        row['account_name']
      else
        row['bank'] ?? '',
      if (no.isNotEmpty) '(•••• ${no.substring(math.max(0, no.length - 4))})',
    ].join(' ').trim();
    final actions = can('update') || can('delete')
        ? IconButton(
            tooltip: "${t('Actions')} · ${row['name']}",
            onPressed: busy ? null : () => checkoutMenu(row),
            icon: const MkIcon(MkIcons.more),
          )
        : null;
    if (table) {
      return checkoutTable.row(
        context,
        action: actions,
        cells: [
          heading(row['name'] ?? ''),
          if (method) ...[
            Text(t(cash ? 'Cash' : 'Bank transfer')),
            Text(cash ? '' : account),
            MkBadge(
              t(active ? 'Active' : 'Disabled'),
              tone: active ? MkTone.success : MkTone.neutral,
            ),
          ] else
            Text(saleMoney(saleNumber(row['fee']), currency)),
        ],
      );
    }
    return MkPanel(
      child: Row(
        children: [
          MkIcon(
            method ? (cash ? MkIcons.payment : MkIcons.bank) : MkIcons.truck,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: MkStack(
              gap: MkSpace.labelGap,
              children: [
                heading(row['name'] ?? ''),
                if (method && !cash && account.isNotEmpty) hint(account),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  children: [
                    if (method) ...[
                      hint('Manual payment'),
                      MkBadge(
                        t(active ? 'Active' : 'Disabled'),
                        tone: active ? MkTone.success : MkTone.neutral,
                      ),
                    ] else ...[
                      Text(saleMoney(saleNumber(row['fee']), currency)),
                      if (saleNumber(row['fee']) == 0)
                        MkBadge(t('Free'), tone: MkTone.success),
                    ],
                  ],
                ),
              ],
            ),
          ),
          ?actions,
        ],
      ),
    );
  }

  List<Widget> checkoutEditor() => [
    panel('', [
      field(
        'name',
        method ? 'Method name' : 'Option name',
        max: method ? 100 : 255,
        required: true,
      ),
      hint('This name will be shown to your customers at checkout.'),
      if (!method) ...[
        field(
          'fee',
          "${t('Fee')} ($currency)",
          numeric: true,
          required: true,
          max: 10,
        ),
        hint(
          editing
              ? 'Existing orders will retain their recorded fee.'
              : 'Zero means free delivery.',
        ),
      ],
    ]),
    if (method) ...[
      panel('Payment type', [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final type in ['cash', 'transfer']) ...[
                if (type == 'transfer') const SizedBox(width: 8),
                Expanded(
                  child: button(
                    type == 'cash' ? 'Cash' : 'Bank transfer',
                    writable ? () => change('type', type) : null,
                    icon: type == 'cash' ? MkIcons.payment : MkIcons.bank,
                    primary: value('type') == type,
                  ),
                ),
              ],
            ],
          ),
        ),
        hint('Manual payment'),
      ]),
      if (value('type') == 'transfer')
        panel('Bank account details', [
          field('bank', 'Bank / wallet', max: 100),
          field('account_name', 'Account holder name'),
          field('account_no', 'Account number / phone', max: 100),
          hint(
            'Use the receiving bank or wallet details customers should pay.',
          ),
        ]),
      panel('Payment instructions', [
        hint('Shown to customers when they choose this payment method.'),
        field('instructions', 'Instructions', lines: 4, max: 2000),
        hint("${value('instructions').length}/2000"),
      ]),
      panel('Active status', [
        toggle(
          'is_active',
          'Active',
          'Make this payment method available to customers.',
        ),
        hint(
          'Keep at least one active payment method. Payments are reviewed manually.',
        ),
      ]),
    ],
  ];
  Future<void> saveCheckout() => run(() async {
    if (!writable) return;
    final fee = int.tryParse(value('fee'));
    if (value('name').trim().isEmpty) {
      errors['name'] = t('This field is required.');
    }
    if (!method && (fee == null || fee < 0 || fee > 1000000000)) {
      errors['fee'] = t('Enter a whole number from 0 to 1,000,000,000.');
    }
    if (errors.isNotEmpty) throw ApiException(errors.values.first);
    final payload = {
      'name': value('name').trim(),
      if (!method) 'fee': fee,
      if (method) ...{
        'provider': 'manual',
        'type': value('type'),
        'is_active': shopFlag(form['is_active']),
        'instructions': value('instructions'),
        if (value('type') == 'transfer')
          for (final k in ['bank', 'account_name', 'account_no'])
            k: value(k).trim(),
      },
    };
    final saved = await request(
      editing ? '$endpoint/${Uri.encodeComponent(value('id'))}' : endpoint,
      method: editing ? 'PUT' : 'POST',
      body: payload,
    );
    back(saved);
  });
}
