part of 'setup_page.dart';

const shopDescriptions = [
  'Give your online shop a name, a look and a customer link.',
  'Customers pay you directly. Verify payments before approving orders.',
  'Publish products with valid prices. Changes save immediately.',
  'Let your sales representative help customers in shop chat.',
  'Review your setup and choose when to open your shop.',
];
const _visibility = {
  'storefront_enabled': 'Enable storefront',
  'accepting_orders': 'Accept new orders',
  'marketplace_enabled': 'List in marketplace',
};
const _bankFields = {
  'bank': 'Bank / wallet',
  'account_name': 'Account holder',
  'account_no': 'Account number / phone',
};

extension _ShopSteps on _SetupState {
  void initShop() {
    for (final k in ['display_name', 'slug', 'phone', 'address']) {
      put(k, data[k]);
    }
    for (final k in _visibility.keys) {
      flags[k] = tracked || shopFlag(data[k]);
    }
    accounts.clear();
    for (final row
        in (data['payment_methods'] as List? ?? []).whereType<Map>()) {
      accounts.add(SetupData.from(row));
      for (final k in _bankFields.keys) {
        put('${row['id']}-$k', row[k]);
      }
    }
    if (!accounts.any((m) => m['type'] == 'cash')) {
      accounts.insert(0, {
        'id': const Uuid().v4(),
        'type': 'cash',
        'name': 'Cash on delivery',
        'provider': 'manual',
        'is_active': true,
        'instructions': 'Pay on delivery or pickup.',
      });
    }
    prepareStep();
  }

  void prepareStep() {
    if (done || step < 3) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!active || done) return;
      if (step == 3) {
        reloadProducts();
      } else if (step >= 4 && ai.isEmpty) {
        loadAi();
      }
    });
  }

  void useAi(SetupData result) {
    ai = SetupData.from(result['settings']);
    put('representative', ai['name']);
    flags['credit'] = result['wallet']?['available'];
  }

  Future<void> loadAi() async {
    if (childBusy) return;
    update(() {
      childBusy = true;
      error = null;
    });
    try {
      useAi(await request('/shop-admin/sales-ai'));
    } catch (e) {
      if (active) error = e.toString();
    } finally {
      update(() => childBusy = false);
    }
  }

  Widget toggle(String label, SetupData draft, String k) => SwitchListTile(
    contentPadding: EdgeInsets.zero,
    dense: true,
    title: MkLabel(label),
    subtitle: switch (k) {
      'storefront_enabled' => const MkLabel(
        'Make the shop available at its customer link.',
      ),
      'accepting_orders' => const MkLabel('Allow customers to place orders.'),
      'marketplace_enabled' => const MkLabel(
        'Help customers discover your shop.',
      ),
      _ => null,
    },
    value: shopFlag(draft[k]),
    onChanged: locked ? null : (v) => update(() => draft[k] = v),
  );
  List<Widget> shopBody() => switch (step) {
    1 => [
      panel([
        Row(children: [branding(true), branding(false)]),
        const MkLabel('Logo and cover uploads are saved immediately.'),
      ]),
      panel([
        field('display_name', 'Public shop name', required: true),
        field(
          'slug',
          'Shop slug',
          required: true,
          max: 100,
          readOnly: shopFlag(data['slug_locked']),
        ),
        MkLabel(
          shopFlag(data['slug_locked'])
              ? 'Your shop link is locked after receiving orders.'
              : 'Use lowercase letters, numbers and hyphens.',
        ),
        field('phone', 'Phone', max: 50),
        field('address', 'Address', max: 1000, lines: 3),
      ]),
    ],
    2 => [
      panel([
        const MkLabel('Cash on delivery'),
        const MkLabel('Pay on delivery or pickup.'),
      ]),
      for (final (i, row) in accounts.indexed)
        if (row['type'] != 'cash')
          panel([
            for (final e in _bankFields.entries)
              field(
                '${row['id']}-${e.key}',
                e.value,
                apiKey: 'payment_methods.$i.${e.key}',
                max: e.key == 'account_name' ? 255 : 100,
              ),
            toggle('Available at checkout', row, 'is_active'),
            if (row['name'] == '')
              TextButton(
                onPressed: locked
                    ? null
                    : () => update(() => accounts.remove(row)),
                child: const MkLabel('Remove'),
              ),
          ]),
      MkButton(
        label: 'Add payment method',
        variant: MkButtonVariant.secondary,
        onPressed: locked || accounts.length >= 20
            ? null
            : () => update(
                () => accounts.add({
                  'id': const Uuid().v4(),
                  'name': '',
                  'type': 'transfer',
                  'provider': 'manual',
                  'is_active': true,
                  'instructions': '',
                }),
              ),
      ),
    ],
    3 => publicationList(),
    _ when ai.isEmpty => [if (childBusy) const MkLoadingState()],
    4 => [
      panel([
        const MkLabel(
          'Sales AI sends customer messages and relevant shop data to AI providers to generate replies.',
        ),
        toggle('Enable Sales AI', ai, 'enabled'),
        field(
          'representative',
          'Representative name',
          required: true,
          max: 80,
          apiKey: 'name',
        ),
      ]),
    ],
    _ => [
      panel([
        for (final entry in {
          'Public shop name': data['display_name'],
          'Online price type': data['price_type'],
          'Payment methods': accounts
              .where((row) => row['is_active'] != false)
              .length,
          'Sales AI': context.tr(
            shopFlag(ai['enabled']) ? 'Enabled' : 'Disabled',
          ),
        }.entries)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: MkLabel(entry.key),
            subtitle: Text(entry.value.toString()),
          ),
      ]),
      panel([
        for (final e in _visibility.entries) toggle(e.value, flags, e.key),
      ]),
      if (shopFlag(data['marketplace_suspended']))
        MkNotice(
          message:
              data['marketplace_suspension_reason'] ?? 'Marketplace suspended',
        ),
      if (shopFlag(ai['enabled']) &&
          (num.tryParse('${flags['credit']}') ?? 0) <= 0)
        const MkNotice(
          message: 'Sales AI needs available credit to reply to customers.',
        ),
    ],
  };
  Future<void> saveShop() async {
    if (step == 4) {
      useAi(
        await request(
          '/shop-admin/sales-ai',
          method: 'PUT',
          body: {...ai, 'name': value('representative')},
        ),
      );
    } else if (step != 3) {
      final saved = await request('/shop-admin/settings');
      final body = <String, dynamic>{
        for (final k in [
          'slug',
          'display_name',
          'phone',
          'address',
          'currency',
          'description',
          'price_type',
          'pickup_instructions',
          'pickup_address',
          'pickup_hours',
          'opening_hours',
          'announcement',
          'closed_until',
          'delivery_zones',
          'payment_methods',
        ])
          if (saved.containsKey(k)) k: saved[k],
        for (final k in _visibility.keys)
          k: step == 5 ? flags[k] : shopFlag(saved[k]),
      };
      if (step != 2 && (saved['payment_methods'] as List?)?.isEmpty == true) {
        body.remove('payment_methods');
      }
      if (step == 1) {
        for (final k in ['display_name', 'slug', 'phone', 'address']) {
          body[k] = value(k);
        }
        if (shopFlag(saved['slug_locked'])) body['slug'] = saved['slug'];
        if (tracked || (saved['price_type'] ?? '').isEmpty) {
          body['price_type'] = 'Retail';
        }
      }
      if (step == 2) {
        body['payment_methods'] = [
          for (final row in accounts)
            if (row['type'] == 'cash')
              {...row, 'is_active': true}
            else
              {
                ...row,
                for (final k in _bankFields.keys) k: value('${row['id']}-$k'),
                if (row['name'] == '')
                  'name': value("${row['id']}-bank").isEmpty
                      ? 'Bank transfer'
                      : value("${row['id']}-bank"),
              },
        ];
      }
      data = await request('/shop-admin/settings', method: 'PUT', body: body);
      updates.add('settings');
      if (step == 2) {
        accounts
          ..clear()
          ..addAll((data['payment_methods'] as List).cast<SetupData>());
      }
    }
    if (tracked) {
      await request(
        '/shop-admin/setup',
        method: 'PUT',
        body: {
          'status': step == 5 ? 'complete' : 'pending',
          'step': shopStages[step.clamp(0, 4)],
          'version': 2,
        },
      );
    }
  }
}
