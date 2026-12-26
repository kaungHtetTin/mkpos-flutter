part of 'orders.dart';

Future<Map<String, String>?> _orderFilters(
  BuildContext context,
  ShopOrdersController c, [
  BuyerResults? results,
  ShopInsights? report,
  CatalogResource? store,
]) {
  final draft = Map.of(report?.period ?? results?.filters ?? c.filters);
  final defaults = report?.original ?? results?.defaults ?? orderDefaults;
  final directory = defaults.containsKey('account');
  return showMkFilterDrawer(
    context,
    RawDialogRoute<Map<String, String>>(
      barrierLabel: _t(c, 'Close filters'),
      barrierColor: Colors.black54,
      barrierDismissible: true,
      transitionDuration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 220),
      transitionBuilder: (_, animation, _, child) => SlideTransition(
        position: Tween(
          begin: const Offset(1, 0),
          end: Offset.zero,
        ).animate(animation),
        child: child,
      ),
      pageBuilder: (context, _, _) => Align(
        alignment: Alignment.centerRight,
        child: SizedBox(
          width: MkNavigationStyle.drawerWidth(
            MediaQuery.sizeOf(context).width,
          ),
          child: Material(
            child: SafeArea(
              child: Theme(
                data: MkFilterStyle.theme(Theme.of(context)),
                child: StatefulBuilder(
                  builder: (context, change) {
                    final from = draft['date_from'] ?? '',
                        to = draft['date_to'] ?? '';
                    final invalid = report != null
                        ? !validShopPeriod(from, to)
                        : from.isNotEmpty &&
                              to.isNotEmpty &&
                              from.compareTo(to) > 0;
                    Widget dates() => MkFilterDates(
                      draft['preset']!,
                      from,
                      to,
                      (preset, start, end) => change(() {
                        draft['preset'] = preset;
                        draft['date_from'] = start;
                        draft['date_to'] = end;
                      }),
                      reference: c.today,
                      boundedPeriod: report != null,
                    );
                    Widget choices(
                      String key,
                      String title,
                      Map<String, String> options,
                    ) => MkFilterChoices(
                      label: _t(c, title),
                      value: draft[key]!,
                      options: options.map((k, v) => MapEntry(k, _t(c, v))),
                      onChanged: (v) => change(() => draft[key] = v),
                    );
                    return Column(
                      children: [
                        Padding(
                          padding: MkFilterStyle.headerPadding,
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  _t(c, 'Filters'),
                                  style: MkFilterStyle.title,
                                ),
                              ),
                              MkDismissButton(
                                label: _t(c, 'Close filters'),
                                onPressed: () => Navigator.pop(context),
                              ),
                            ],
                          ),
                        ),
                        const Divider(height: 1),
                        Expanded(
                          child: SingleChildScrollView(
                            padding: MkFilterStyle.bodyPadding,
                            child: MkStack(
                              children: [
                                if (store != null && store.catalog) ...[
                                  _CategoryFilter(
                                    store,
                                    draft['category']!,
                                    (v) => change(() => draft['category'] = v),
                                  ),
                                  for (final e in productFilters.entries)
                                    choices(e.key, e.value.$1, e.value.$2),
                                  Text(
                                    _t(
                                      c,
                                      'Bulk actions apply to every matching product, including products below the loaded list.',
                                    ),
                                  ),
                                ] else if (store != null && store.promo) ...[
                                  choices('type', 'Type', {
                                    '': 'All types',
                                    'coupon': 'Coupon',
                                    'flash_sale': 'Flash sale',
                                  }),
                                  choices('status', 'Status', {
                                    for (final v in [
                                      'all',
                                      'active',
                                      'scheduled',
                                      'expired',
                                      'paused',
                                      'exhausted',
                                    ])
                                      v: prettyOrder(v),
                                  }),
                                  dates(),
                                  Text(
                                    _t(
                                      c,
                                      'Promotions available during this date range.',
                                    ),
                                  ),
                                  choices('sort', 'Sort by', {
                                    'newest': 'Newest',
                                    'oldest': 'Oldest',
                                    'name': 'Name',
                                  }),
                                ] else if (report != null) ...[
                                  dates(),
                                  if (invalid &&
                                      (from.isEmpty ||
                                          to.isEmpty ||
                                          from.compareTo(to) <= 0))
                                    MkNotice(
                                      message: _t(
                                        c,
                                        'Choose a range of 1 to 366 days.',
                                      ),
                                      tone: MkTone.danger,
                                    ),
                                  choices('currency', 'Currency', {
                                    for (final code in report.currencies)
                                      code: code,
                                  }),
                                  Text(
                                    '${_t(c, 'Timezone')} · ${report.report?['timezone'] ?? c.timezone}',
                                  ),
                                ] else if (defaults.containsKey('rating')) ...[
                                  choices('type', 'Shop / Product type', {
                                    '': 'All',
                                    'shop': 'Shop reviews',
                                    'product': 'Product reviews',
                                  }),
                                  choices('rating', 'Rating', {
                                    '': 'All',
                                    for (int i = 5; i > 0; i--)
                                      '$i': '${'★' * i}${'☆' * (5 - i)}',
                                  }),
                                  choices('reply_status', 'Reply status', {
                                    '': 'All',
                                    'unreplied': 'Awaiting reply',
                                    'replied': 'Replied',
                                  }),
                                  choices('content', 'Has comment', {
                                    '': 'All',
                                    'written': 'With comment',
                                    'rating_only': 'Without comment',
                                  }),
                                  dates(),
                                  choices('sort', 'Sort by', {
                                    'newest': 'Newest',
                                    'oldest': 'Oldest',
                                    'rating_high': 'Highest rating first',
                                    'rating_low': 'Lowest rating first',
                                  }),
                                  Text('${_t(c, 'Timezone')} · ${c.timezone}'),
                                ] else if (defaults.containsKey('filter'))
                                  choices('filter', 'Conversation filter', {
                                    'all': 'All',
                                    'unread': 'Unread',
                                  })
                                else if (directory) ...[
                                  choices('account', 'Type', {
                                    'all': 'All',
                                    'account': 'Registered',
                                    'guest': 'Guest',
                                  }),
                                  choices('block_status', 'Blocked state', {
                                    'all': 'All',
                                    'not_blocked': 'Not blocked',
                                    'blocked': 'Blocked',
                                  }),
                                  choices('sort', 'Sort', {
                                    'recent': 'Recent purchase',
                                    'name': 'Name: A to Z',
                                    'purchases': 'Most purchases',
                                  }),
                                ] else ...[
                                  choices('status', 'Order status', {
                                    '': 'All statuses',
                                    for (final s in orderStates)
                                      s: prettyOrder(s),
                                  }),
                                  if (results == null)
                                    choices(
                                      'payment_status',
                                      'Payment status',
                                      {
                                        '': 'All payments',
                                        for (final s in paymentStates)
                                          s: prettyOrder(s),
                                      },
                                    ),
                                  dates(),
                                  Text('${_t(c, 'Timezone')} · ${c.timezone}'),
                                  if (results == null) ...[
                                    SwitchListTile(
                                      dense: true,
                                      contentPadding: EdgeInsets.zero,
                                      title: Text(
                                        _t(c, 'Pending customer requests only'),
                                      ),
                                      subtitle: Text(
                                        _t(
                                          c,
                                          'Show orders with customer requests needing review.',
                                        ),
                                      ),
                                      value: draft['requests'] == '1',
                                      onChanged: (v) => change(
                                        () => draft['requests'] = v ? '1' : '0',
                                      ),
                                    ),
                                    choices('sort', 'Sort orders', {
                                      'newest': 'Newest first',
                                      'oldest': 'Oldest first',
                                    }),
                                  ],
                                ],
                              ],
                            ),
                          ),
                        ),
                        MkFormActions(
                          keepInline: true,
                          secondary: MkButton(
                            label: _t(c, 'Reset'),
                            variant: MkButtonVariant.cancel,
                            onPressed: () =>
                                Navigator.pop(context, Map.of(defaults)),
                          ),
                          primary: MkButton(
                            label: _t(c, 'Apply'),
                            onPressed: invalid
                                ? null
                                : () => Navigator.pop(context, draft),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
