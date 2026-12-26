part of 'shop_configuration.dart';

const _policies = {
  'delivery': 'Delivery policy',
  'payment': 'Payment policy',
  'cancellation': 'Cancellation policy',
  'returns': 'Return policy',
  'warranty': 'Warranty policy',
};
const _status = {
  'pending': 'Pending approval',
  'approved': 'Approved',
  'cancelled': 'Cancelled',
  'rejected': 'Rejected',
};

extension _SalesConfiguration on _ConfigurationState {
  String mmk(dynamic v) {
    final parts = saleNumber(v).abs().toStringAsFixed(6).split('.');
    final whole = parts.first.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => ',',
    );
    final fraction = parts.last.replaceFirst(RegExp(r'0+$'), '');
    return "${saleNumber(v) < 0 ? '-' : ''}$whole${fraction.isEmpty ? '' : '.$fraction'} MMK";
  }

  void initAi() {
    form.clear();
    if (sub == 'configure' || sub == 'telegram') {
      form.addAll(_map(data['settings']));
      form.addAll(_map(form['sales_policies']));
    } else if (sub.startsWith('telegram/groups/')) {
      form.addAll(
        sub.endsWith('/new')
            ? {
                'version': 0,
                'status': 'pending',
                'reply_mentions': true,
                'reply_to_bot': true,
                'daily_limit': 100,
                'per_user_limit': 20,
              }
            : _map(data['group']),
      );
    }
  }

  Future<_Row> fetchPage(int offset) {
    final q = Uri(
      queryParameters: {
        'limit': '20',
        'offset': '$offset',
        if (sub == 'telegram') 'q': search,
        if (sub == 'wallet') 'include_usage': offset == 0 ? '1' : '0',
      },
    ).query;
    return request("${sub == 'telegram' ? '$_telegram/groups' : endpoint}?$q");
  }

  void acceptPage(_Row result, {bool reset = false}) {
    if (reset) rows.clear();
    final page = _rows(result['items']);
    final ids = rows.map((r) => r['id']).toSet();
    rows.addAll(page.where((r) => ids.add(r['id'])));
    moreError = null;
    more =
        page.isNotEmpty &&
        (shopFlag(result['has_more']) ||
            rows.length < saleNumber(result['total']));
  }

  Future<void> nextPage({bool reset = false}) async {
    if (!active || loading || (!reset && (paging || !more))) return;
    final g = ++generation;
    update(() {
      paging = true;
      moreError = null;
    });
    try {
      final result = await fetchPage(reset ? 0 : rows.length);
      if (active && g == generation) acceptPage(result, reset: reset);
    } catch (e) {
      if (active && g == generation) moreError = e.toString();
    } finally {
      if (active && g == generation) {
        update(() {
          paging = false;
        });
      }
    }
  }

  Widget? aiFooter() => switch (sub) {
    'configure' => actions('Save changes', saveAi),
    _ when sub.startsWith('telegram/groups/') => actions(
      'Save group',
      saveGroup,
    ),
    _ => null,
  };
  List<Widget> salesAi() => switch (sub) {
    '' => overview(),
    'configure' => configureAi(),
    'wallet' || 'topups' => aiHistory(),

    _ when sub.startsWith('telegram/groups/') => groupEditor(),
    _ => topupDetail(),
  };
  List<Widget> overview() {
    final wallet = _map(data['wallet']),
        settings = _map(data['settings']),
        enabled = shopFlag(settings['enabled']);
    return [
      panel('Available credit', [
        Text(
          mmk(wallet['available']),
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [hint("${mmk(wallet['reserved'])} ${t('reserved')}")],
        ),
      ], icon: MkIcons.wallet),
      panel('', [
        const MkLabel(
          'Sales AI sends customer messages and relevant shop data to AI providers to generate replies.',
        ),
        SwitchListTile.adaptive(
          contentPadding: EdgeInsets.zero,
          title: heading(settings['name'] ?? 'Sales AI'),
          subtitle: hint(enabled ? 'Sales AI enabled' : 'Sales AI disabled'),
          value: enabled,
          onChanged: busy || loading
              ? null
              : (v) => run(() async {
                  data = await request(
                    _ai,
                    method: 'PUT',
                    body: {...settings, 'enabled': v},
                  );
                }),
        ),
      ]),
      panel('', [
        for (final (route, title, description, icon) in [
          (
            'configure',
            'Configuration',
            'Name, instructions and permissions',
            MkIcons.slidersHorizontal,
          ),
          (
            'telegram',
            'Telegram bot',
            'Shop bot, approved groups and guest checkout',
            MkIcons.send,
          ),
          (
            'wallet',
            'Balance book',
            'Credit usage and balance history',
            MkIcons.bookOpen,
          ),
          (
            'topups',
            'Top-up requests',
            'Payment requests and approval status',
            MkIcons.sales,
          ),
        ]) ...[
          if (route != 'configure') const Divider(height: 1),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: MkIcon(icon, color: Theme.of(context).colorScheme.primary),
            title: heading(title),
            subtitle: hint(description),
            trailing: const MkIcon(MkIcons.chevronRight),
            onTap: () => open('$path/$route'),
          ),
        ],
      ]),
    ];
  }

  List<Widget> configureAi() {
    final tools = List<String>.from(form['tool_permissions'] ?? []);
    return [
      panel('', [
        const MkLabel(
          'Sales AI sends customer messages and relevant shop data to AI providers to generate replies.',
        ),
        toggle('enabled', 'Enable Sales AI'),
        field('name', 'Representative name', max: 80, required: true),
        field(
          'instructions',
          'Agent instructions',
          max: 4000,
          lines: 5,
          required: true,
        ),
        field(
          'soul',
          'Soul / personality',
          max: 2000,
          lines: 3,
          required: true,
        ),
      ]),
      panel('Tool permissions', [
        for (final tool in _rows(data['tools']))
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: heading(tool['name'].toString().replaceAll('_', ' ')),
            subtitle: hint(tool['description'] ?? ''),
            value: tools.contains(tool['name']),
            onChanged: busy
                ? null
                : (v) {
                    if (v == true) {
                      tools.add(tool['name']);
                    } else {
                      tools.remove(tool['name']);
                    }
                    change('tool_permissions', tools);
                  },
          ),
      ]),
      panel('Published sales policies', [
        hint(
          'Customers confirm carts, orders and requests. The shop still verifies funds and approves refunds and exceptions.',
        ),
        hint('Empty policies require human clarification.'),
        for (final e in _policies.entries)
          field(e.key, e.value, lines: 3, max: 2000),
      ]),
    ];
  }

  Future<void> saveAi() => run(() async {
    final payload = {
      for (final k in [
        'version',
        'enabled',
        'name',
        'instructions',
        'soul',
        'tool_permissions',
      ])
        k: form[k],
      'sales_policies': {for (final k in _policies.keys) k: value(k)},
    };
    final result = await request(_ai, method: 'PUT', body: payload);
    back(result);
  });
  Widget historyFooter() {
    if (rows.isEmpty) {
      if (paging) return const MkLoadingState();
      if (moreError != null) {
        return MkEmptyState.failure(
          message: moreError!,
          onRetry: () => nextPage(reset: true),
          retryLabel: t('Retry'),
          title: t('Unable to load results'),
        );
      }
      if (sub == 'telegram' && search.isNotEmpty) {
        return MkEmptyState.filtered(
          title: t('No matching groups'),
          message: t('Try a different group name or ID.'),
          icon: MkIcons.usersThree,
          clearLabel: t('Clear search'),
          onClear: () {
            query.clear();
            groupSearch('');
          },
        );
      }
      return MkEmptyState(
        title: t(
          sub == 'telegram'
              ? 'No Telegram groups yet.'
              : sub == 'wallet'
              ? 'No records yet.'
              : 'No top-up requests yet',
        ),
        message: t(
          sub == 'telegram'
              ? 'Add your bot to a group to discover it here, then approve that group.'
              : sub == 'wallet'
              ? 'Balance transactions will appear here.'
              : 'Credit history will appear here.',
        ),
        icon: sub == 'telegram' ? MkIcons.usersThree : MkIcons.wallet,
      );
    }
    if (paging) return const MkLoadingMore();
    if (moreError != null) {
      return MkStack(
        children: [
          MkNotice(message: moreError!, tone: MkTone.danger),
          button('Retry', () => nextPage(reset: rows.isEmpty)),
        ],
      );
    }
    return more
        ? button('Load more', nextPage)
        : Center(child: hint('You’re all caught up'));
  }

  Widget usageChart(String title, _Row series) {
    final items = _rows(series['items']);
    final max = items.fold<double>(
      0,
      (v, r) => math.max(v, saleNumber(r['cost'])),
    );
    return panel(title, [
      heading(mmk(series['total'])),
      if (max == 0)
        hint('No AI usage in this period.')
      else ...[
        SizedBox(
          height: 88,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final r in items)
                Expanded(
                  child: Tooltip(
                    message: "${r['label']} · ${mmk(r['cost'])}",
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 1),
                      height: math.max(1, 88 * saleNumber(r['cost']) / max),
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ),
            ],
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [hint(items.first['label']), hint(items.last['label'])],
        ),
      ],
      if (items.isNotEmpty)
        ExpansionTile(
          key: PageStorageKey('usage-values-$title'),
          tilePadding: EdgeInsets.zero,
          title: heading("${t('View values')} · ${t(title)}"),
          children: [
            for (final r in items)
              Row(
                children: [
                  Expanded(child: hint(r['label'])),
                  Flexible(child: Text(mmk(r['cost']))),
                ],
              ),
          ],
        ),
    ]);
  }

  Widget status(_Row r) => MkBadge(
    t(_status[r['status']] ?? r['status'] ?? ''),
    tone: mkStatusTone(r['status']),
  );
  List<Widget> aiHistory() {
    final wallet = sub == 'wallet', usage = _map(data['usage']);
    return [
      if (wallet) ...[
        if (usage.isNotEmpty) ...[
          heading(
            "${t('AI usage cost')} · MMK · ${usage['timezone'] ?? c.timezone}",
          ),
          usageChart('Daily usage', _map(usage['daily'])),
          usageChart('Monthly usage', _map(usage['monthly'])),
        ] else
          hint('Usage charts are unavailable.'),
        heading('Balance transactions'),
      ],
      for (final r in rows)
        if (wallet)
          panel(r['description'] ?? r['type'] ?? '', [
            heading(
              "${saleNumber(r['amount']) > 0 ? '+' : ''}${mmk(r['amount'])}",
            ),
            hint(c.date(r['created_at'])),
            hint("${t('Balance')} · ${mmk(r['balance_after'])}"),
          ])
        else
          MkPanel(
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              title: heading(mmk(r['amount'])),
              subtitle: MkStack(
                gap: MkSpace.labelGap,
                children: [
                  hint("#${r['id']} · ${c.date(r['created_at'])}"),
                  if (r['payment_account']?['bank'] != null)
                    hint(r['payment_account']['bank']),
                  Align(alignment: Alignment.centerLeft, child: status(r)),
                ],
              ),
              trailing: const MkIcon(MkIcons.chevronRight),
              onTap: () => open("$path/${r['id']}"),
            ),
          ),
      historyFooter(),
      if (!wallet) const SizedBox(height: 72),
    ];
  }

  Future<void> cancelTopup(_Row r) async {
    if (!await confirm(
          'Cancel request',
          'This pending request will not be credited.',
          'Cancel request',
        ) ||
        !active) {
      return;
    }
    await run(() async {
      data = await request(
        '$endpoint/cancel',
        method: 'POST',
        body: {'version': r['version']},
      );
      widget.onTopup?.call(_map(data['request']));
    });
  }

  List<Widget> topupDetail() {
    final r = _map(data['request']), account = _map(r['payment_account']);
    return [
      panel('Top-up amount', [
        heading(mmk(r['amount'])),
        Align(alignment: Alignment.centerLeft, child: status(r)),
        if (r['status'] == 'pending')
          hint('Your payment proof is awaiting approval.'),
      ]),
      panel('Payment details', [
        for (final (k, v) in [
          ('Payment method', account['bank']),

          (
            'Transaction reference',
            r['transaction_reference'] ?? t('No reference'),
          ),
          ('Requested', c.date(r['created_at'])),
          ('Note', r['message']),
          ('Review note', r['review_note']),
        ])
          if (v != null && v != '') ...[hint(k), SelectableText(v.toString())],
      ]),
      panel('Payment screenshot', [
        if (proof != null)
          Image.memory(
            proof!,
            cacheWidth: 720,
            errorBuilder: (_, _, _) => hint('Payment proof unavailable.'),
          )
        else
          button(
            'View payment screenshot',
            () => run(() async {
              proof = await api.request(
                '$endpoint/screenshot',
                image: true,
              ) as Uint8List;
            }),
          ),
      ]),
      if (r['status'] == 'pending')
        MkButton(
          label: t('Cancel request'),
          variant: MkButtonVariant.dangerGhost,
          onPressed: busy ? null : () => cancelTopup(r),
        ),
    ];
  }
}
