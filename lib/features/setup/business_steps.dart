part of 'setup_page.dart';

const businessDescriptions = [
  'We filled in what you already told us. Check these details before you begin.',
  'Keep Cash ready, then enable any other methods you accept.',
  'One product is enough to begin. Your inventory can grow later.',
];
const _payments = ['Cash', 'KPay', 'Wave Pay', 'Bank transfer'];

extension _BusinessSteps on _SetupState {
  void initBusiness() {
    final basics = data['basics'] as Map? ?? {};
    for (final k in ['name', 'phone', 'address', 'currency', 'timezone']) {
      put(k, basics[k]);
    }
    if (value('timezone').isEmpty) put('timezone', 'Asia/Yangon');
    if (value('currency').isEmpty) put('currency', 'Ks');
    final current = List<String>.from(data['payment_methods'] ?? []);
    methods
      ..clear()
      ..add('Cash')
      ..addAll(current.where(_payments.contains));
    put('other', current.where((s) => !_payments.contains(s)).join(', '));
    put('base_unit', 'Piece');
    put('purchase_conversion_factor', 1);
    put('stock', 0);
  }

  bool get existing =>
      data['progress']?['product_id'] != null ||
      (data['product_count'] ?? 0) > 0;
  Future<void> timezone() async {
    final zone = await showMkSheet<String>(
      context,
      title: 'Business time zone',
      layout: MkSheetLayout.picker,
      child: BusinessZonePicker({
        value('timezone'),
        ...(data['timezones'] as List? ?? []).whereType<String>(),
      }, value('timezone')),
    );
    if (zone != null && active) update(() => put('timezone', zone));
  }

  List<Widget> businessBody() => switch (step) {
    1 => [
      panel([
        field('name', 'Business name', required: true),
        field('phone', 'Phone', max: 50),
        field('address', 'Address', max: 1000, lines: 2),
      ]),
      panel([
        field(
          'currency',
          'Currency',
          required: true,
          max: 20,
          readOnly: data['currency_locked'] == true,
        ),
        if (data['currency_locked'] == true)
          const MkLabel(
            'Currency is fixed because transactions already exist.',
          ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: const MkLabel('Business time zone'),
          subtitle: Text(value('timezone')),
          trailing: const MkIcon(MkIcons.expand),
          onTap: locked ? null : timezone,
        ),
      ]),
      panel([
        Row(children: [branding(false)]),
        const MkLabel('Logo uploads are saved immediately.'),
      ]),
    ],
    2 => [
      panel([
        for (final name in _payments)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            secondary: MkIcon(
              name == 'Cash'
                  ? MkIcons.payment
                  : name == 'Bank transfer'
                  ? MkIcons.bank
                  : MkIcons.deviceMobile,
            ),
            title: MkLabel(name),
            value: methods.contains(name),
            onChanged: locked || name == 'Cash'
                ? null
                : (v) => update(() {
                    if (v == true) {
                      methods.add(name);
                    } else {
                      methods.remove(name);
                    }
                  }),
          ),
        field('other', 'Other payment methods (optional)', max: 1000),
        const MkLabel('Separate names with commas.'),
      ]),
    ],
    _ =>
      data['can_products'] != true
          ? [
              const MkNotice(
                message: 'Product management is not enabled for this business. You can finish setup now.',
              ),
            ]
          : existing
          ? [
              const MkNotice(
                message: 'Your first product is saved',
                tone: MkTone.success,
              ),
            ]
          : [
              panel([
                field(
                  'product',
                  'Product name',
                  required: true,
                  apiKey: 'name',
                ),
                field('price', 'Selling price', numeric: true, required: true),
              ]),
              panel([
                const MkLabel('Units'),
                field('base_unit', 'Base unit', max: 50, required: true),
                field('purchase_unit', 'Purchase unit', max: 50),
                field(
                  'purchase_conversion_factor',
                  'Units per purchase unit',
                  numeric: true,
                ),
              ]),
              panel([
                const MkLabel('Stock & cost'),
                field('stock', 'Opening stock', numeric: true),
                field('cost', 'Cost', numeric: true),
              ]),
            ],
  };
  Future<void> saveBusiness() async {
    Future<SetupData> write(String action, [SetupData values = const {}]) =>
        request(
          '/business-setup',
          method: 'PUT',
          body: {'action': action, ...values},
        );
    if (data['progress'] == null) data = await write('start');
    if (step == 1) {
      data = await write('basics', {
        for (final k in ['name', 'phone', 'address', 'currency', 'timezone'])
          k: value(k),
      });
      updates.add('settings');
    } else if (step == 2) {
      final selected = {
        ...methods,
        ...value('other')
            .split(',')
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty),
      };
      data = await write('payments', {'payment_methods': selected.toList()});
      updates.add('settings');
    } else {
      if (data['can_products'] == true && !existing) {
        num parse(String key, {num? fallback}) {
          final raw = value(key);
          if (raw.isEmpty && fallback != null) return fallback;
          final n = num.tryParse(raw);
          if (n == null || !n.isFinite) {
            throw const ApiException('Invalid number');
          }
          return n;
        }

        final price = parse('price');
        data = await request(
          '/business-setup/product',
          method: 'POST',
          body: {
            'name': value('product'),
            'base_unit': value('base_unit'),
            'purchase_unit': value('purchase_unit').isEmpty
                ? null
                : value('purchase_unit'),
            'purchase_conversion_factor': parse(
              'purchase_conversion_factor',
              fallback: 1,
            ),
            'price': price,
            'stock': parse('stock', fallback: 0),
            'cost': parse('cost', fallback: 0),
            'prices': [
              {'name': 'Retail', 'price': price, 'is_manual': true},
            ],
          },
        );
        updates.add('products');
      }
      data = await write('finish', {
        'product_choice': data['can_products'] == true ? 'add' : 'later',
      });
    }
  }
}
