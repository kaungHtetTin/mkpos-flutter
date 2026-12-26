part of 'shop_configuration.dart';

const _week = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];
const _publicFields = [
  'slug',
  'description',
  'price_type',
  'storefront_enabled',
  'accepting_orders',
  'marketplace_enabled',
  'announcement',
  'opening_hours',
  'closed_until',
];
const _profileFields = ['display_name', 'phone', 'address', 'currency'];
const _pickupFields = ['pickup_address', 'pickup_hours', 'pickup_instructions'];

extension _StoreConfiguration on _ConfigurationState {
  tz.Location get zone {
    final fallback = c.location;
    try {
      return tz.getLocation(data['timezone'] ?? fallback.name);
    } catch (_) {
      return fallback;
    }
  }

  void initStore() {
    form['opening_hours'] = _rows(data['opening_hours']);
    final until = DateTime.tryParse(value('closed_until'));
    form['_closed'] = until != null;
    form['closed_until'] = until == null
        ? null
        : tz.TZDateTime.from(until, zone).toIso8601String().substring(0, 16);
  }

  List<Widget> fulfillment() => [
    panel('Pickup instructions', [
      hint('Tell buyers where and when to collect their orders.'),
      field(
        'pickup_address',
        'Pickup address',
        placeholder: data['address'] ?? t('Enter pickup address'),
        icon: MkIcons.mapPin,
      ),
      hint('Leave blank to use your shop address.'),
      field(
        'pickup_hours',
        'Pickup hours',
        placeholder: '09:00 – 18:00',
        icon: MkIcons.clock,
      ),
    ]),
    panel('Fulfillment instructions', [
      hint('Let buyers know how you prepare their orders.'),
      field(
        'pickup_instructions',
        'Instructions for buyers',
        lines: 4,
        max: 2000,
      ),
      hint("${value('pickup_instructions').length}/2000"),
    ]),
    panel('What buyers will see', [
      hint(
        'This is how your pickup and fulfillment details appear at checkout and in their order confirmation.',
      ),
      const Divider(height: 1),
      heading('Buyer preview'),
      for (final (icon, title, text) in [
        (
          MkIcons.mapPin,
          'Order pickup',
          [
            value('pickup_address').trim().isEmpty
                ? data['address'] ?? ''
                : value('pickup_address'),
            value('pickup_hours'),
          ].where((v) => v != '').join('\n'),
        ),
        (
          MkIcons.product,
          'Order preparation',
          value('pickup_instructions').isEmpty
              ? t('Collect your order at the shop.')
              : value('pickup_instructions'),
        ),
      ])
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            MkIcon(
              icon,
              color: Theme.of(context).colorScheme.primary,
              size: 21,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: MkStack(
                gap: MkSpace.labelGap,
                children: [heading(title), Text(text)],
              ),
            ),
          ],
        ),
    ]),
  ];
  List<Widget> storefront() {
    final slug = data['slug'] ?? '',
        url = api.config.apiUrl
            .resolve('./shop/')
            .replace(fragment: '/store/${Uri.encodeComponent(slug)}');
    final prices = <String, String>{
      for (final item in data['price_types'] ?? [])
        if (item is String)
          item: item
        else if (item is Map && item['name'] != null)
          item['name']: item['name'],
    };
    return [
      panel('Store identity', [
        heading(value('display_name')),
        hint('This name appears on your storefront.'),
        ExpansionTile(
          key: const PageStorageKey('storefront-identity'),
          shape: const Border(),
          collapsedShape: const Border(),
          tilePadding: EdgeInsets.zero,
          title: heading('Shared business details'),
          children: [
            MkStack(
              children: [
                hint(
                  'Shop name, phone, address, currency and logo are shared with main Settings.',
                ),
                for (final e in const {
                  'display_name': 'Public shop name',
                  'phone': 'Phone',
                  'address': 'Address',
                  'currency': 'Currency',
                }.entries)
                  field(
                    e.key,
                    e.value,
                    required: ['display_name', 'currency'].contains(e.key),
                    locked: !owner,
                    max: e.key == 'currency' ? 20 : 255,
                  ),
                if (!owner)
                  hint('Only the owner can change shared business details.'),
              ],
            ),
          ],
        ),
      ], icon: MkIcons.shop),
      panel('Public URL', [
        if (slug != '')
          TextButton.icon(
            icon: const MkIcon(MkIcons.arrowSquareOut, size: 17),
            label: Text(url.toString()),
            onPressed: () => run(() async {
              if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
                throw ApiException(t('Customer shop link is unavailable.'));
              }
            }),
          )
        else
          hint('Customer shop link is unavailable.'),
        field(
          'slug',
          'Store slug',
          max: 100,
          required: true,
          locked: shopFlag(data['slug_locked']),
          icon: shopFlag(data['slug_locked']) ? MkIcons.lockKey : null,
        ),
        hint('The store slug cannot change after you have orders.'),
      ], icon: MkIcons.link),
      panel('', [
        select('price_type', 'Online price type', prices),
        hint('This price type will be used for online orders.'),
      ]),
      panel('', [
        field('description', 'Store description', max: 4000, lines: 4),
        hint("${value('description').length}/4000"),
      ]),
      panel('', [
        toggle(
          'storefront_enabled',
          'Storefront',
          'Make your store visible to customers online.',
        ),
        const Divider(height: 1),
        toggle(
          'accepting_orders',
          'Accepting orders',
          'Let customers place orders on your storefront.',
        ),
        const Divider(height: 1),
        toggle(
          'marketplace_enabled',
          'Show on marketplace',
          'List your store on the marketplace so more customers can find you.',
        ),
        if (shopFlag(data['marketplace_suspended']))
          MkNotice(
            message:
                "${t('Marketplace listing suspended')} · ${data['marketplace_suspension_reason'] ?? ''}",
            tone: MkTone.warning,
          ),
      ]),
      panel('Announcement', [
        field('announcement', 'Customer announcement', lines: 3, max: 1000),
        hint("${value('announcement').length}/1000"),
      ], icon: MkIcons.megaphone),
      weeklyHours(),
      panel('', [
        toggle(
          '_closed',
          'Temporary closure',
          'Pause checkout until the selected time.',
        ),
        if (shopFlag(form['_closed'])) ...[
          hint("${t('Temporary closure ends')} (${zone.name})"),
          button(
            value('closed_until').isEmpty
                ? 'Choose date and time'
                : value('closed_until').replaceAll('T', ' '),
            writable ? chooseClosure : null,
            icon: MkIcons.calendarBlank,
          ),
        ],
      ]),
      MkNotice(
        message: t(
          'Store visibility, accepting orders, and marketplace listing are managed separately.',
        ),
      ),
    ];
  }

  Future<void> chooseClosure() async {
    final now = tz.TZDateTime.now(zone);
    final before =
        DateTime.tryParse(value('closed_until')) ??
        now.add(const Duration(hours: 1));
    final date = await showDatePicker(
      context: context,
      initialDate: before.isBefore(now) ? now : before,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(math.max(now.year + 20, before.year + 1)),
    );
    if (!mounted || !active || date == null) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(before),
    );
    if (active && time != null) {
      change(
        'closed_until',
        DateTime(
          date.year,
          date.month,
          date.day,
          time.hour,
          time.minute,
        ).toIso8601String().substring(0, 16),
      );
    }
  }

  Widget weeklyHours() {
    final days = _rows(form['opening_hours']);
    final open = days.where((v) => !shopFlag(v['closed'])).toList();
    final same =
        open.isNotEmpty &&
        open.every(
          (r) =>
              r['opens'] == open.first['opens'] &&
              r['closes'] == open.first['closes'],
        );
    return panel('', [
      ExpansionTile(
        key: const PageStorageKey('storefront-hours'),
        tilePadding: EdgeInsets.zero,
        title: heading('Opening hours'),
        leading: const MkIcon(MkIcons.clock),
        subtitle: hint(
          days.isEmpty
              ? 'No weekly hours'
              : open.isEmpty
              ? 'All days closed'
              : same
              ? "${open.length} ${t('days')} · ${open.first['opens']} – ${open.first['closes']}"
              : 'Custom hours',
        ),
        children: [
          MkStack(
            children: [
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: heading('Set weekly hours'),
                value: days.isNotEmpty,
                onChanged: busy || !writable
                    ? null
                    : (v) {
                        if (!v) form['_previous'] = days;
                        change(
                          'opening_hours',
                          v
                              ? form['_previous'] ??
                                    [
                                      for (final _ in _week)
                                        {
                                          'closed': false,
                                          'opens': '09:00',
                                          'closes': '18:00',
                                        },
                                    ]
                              : [],
                        );
                      },
              ),
              hint(
                'Opening hours describe service availability. Accepting orders controls checkout separately.',
              ),
              for (final (i, day) in days.indexed) ...[
                const Divider(height: 1),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: heading(_week[i]),
                  subtitle: hint('Closed'),
                  value: shopFlag(day['closed']),
                  onChanged: busy || !writable
                      ? null
                      : (v) {
                          day['closed'] = v;
                          change('opening_hours', days);
                        },
                ),
                if (!shopFlag(day['closed']))
                  Row(
                    children: [
                      for (final k in ['opens', 'closes']) ...[
                        if (k == 'closes') const SizedBox(width: 8),
                        Expanded(
                          child: button(
                            "${t(k == 'opens' ? 'Opens' : 'Closes')} ${day[k]}",
                            !writable
                                ? null
                                : () async {
                                    final parsed = DateTime.parse(
                                      "2026-01-01T${day[k]}",
                                    );
                                    final time = await showTimePicker(
                                      context: context,
                                      initialTime: TimeOfDay.fromDateTime(
                                        parsed,
                                      ),
                                    );
                                    if (!active || time == null) return;
                                    day[k] =
                                        "${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}";
                                    change('opening_hours', days);
                                  },
                          ),
                        ),
                      ],
                    ],
                  ),
              ],
            ],
          ),
        ],
      ),
    ]);
  }

  Future<void> saveStore() => run(() async {
    if (!writable) return;
    final store = section == ShopSection.storefront;
    if (store) {
      if (!RegExp(r'^[a-z0-9]+(?:-[a-z0-9]+)*$').hasMatch(value('slug'))) {
        throw ApiException(
          t(
            'Use lowercase letters, numbers and single hyphens for the store slug.',
          ),
        );
      }
      if (shopFlag(form['_closed']) && value('closed_until').isEmpty) {
        throw ApiException(t('Choose when the temporary closure ends.'));
      }
      for (final (i, day) in _rows(form['opening_hours']).indexed) {
        if (!shopFlag(day['closed']) &&
            day['opens'].toString().compareTo(day['closes']) >= 0) {
          throw ApiException(
            "${t(_week[i])} · ${t('Closing time must be after opening time.')}",
          );
        }
      }
    }
    // These two editors and the delivery list share one settings document.
    final current = await request(_settings);
    if (!writable) return;
    final body = <String, dynamic>{
      for (final k in [..._publicFields, ..._pickupFields, 'delivery_zones'])
        if (current.containsKey(k)) k: current[k],
      for (final k in store ? _publicFields : _pickupFields) k: form[k],
      if (store && owner)
        for (final k in _profileFields) k: form[k],
      if (store && !shopFlag(form['_closed'])) 'closed_until': null,
    };
    for (final k in [
      'storefront_enabled',
      'accepting_orders',
      'marketplace_enabled',
    ]) {
      body[k] = shopFlag(body[k]);
    }
    await request(_settings, method: 'PUT', body: body);
    if (!active) return;
    final workspace = c.w;
    final refreshProfile = store && owner;
    back(true);
    if (refreshProfile) {
      // Let go_router commit the pop before workspace notifications reparse
      // the route. Otherwise the previous Storefront push can be restored.
      await WidgetsBinding.instance.endOfFrame;
      if (workspace.identity == identity) await workspace.refresh();
    }
  });
}
