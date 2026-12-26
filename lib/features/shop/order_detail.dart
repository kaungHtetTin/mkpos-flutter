part of 'orders.dart';

Widget _pair(String name, String value, {bool bold = false}) => Row(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    Expanded(child: Text(name, style: bold ? _strong : null)),
    const SizedBox(width: 8),
    Expanded(
      child: Text(
        value,
        textAlign: TextAlign.right,
        style: bold ? _strong : const TextStyle(fontWeight: FontWeight.w600),
      ),
    ),
  ],
);

Widget _panel(String title, List<Widget> content, {IconData? icon}) => MkPanel(
  child: MkStack(
    children: [
      Row(
        children: [
          if (icon != null) ...[
            MkIcon(icon, size: 18),
            const SizedBox(width: 7),
          ],
          Expanded(child: Text(title, style: _strong)),
        ],
      ),
      ...content,
    ],
  ),
);

List<Widget> _account(ShopOrdersController c, Map r) => [
  for (final (key, title) in [
    ('name', 'Payment method'),
    ('bank', 'Bank / wallet'),
    ('account_name', 'Account name'),
    ('account_no', 'Account number'),
  ])
    if ((r['payment_method']?[key] ?? '').toString().isNotEmpty)
      _pair(_t(c, title), r['payment_method'][key].toString()),
];
String _requestTitle(Map r) => switch (r['type']) {
  'change' => 'Order change request',
  'return' => 'Return/refund request',
  _ => 'Cancellation request',
};

Widget _line(ShopOrdersController c, OrderData row, OrderData item) => Row(
  children: [
    _ItemPhoto(c, row, item),
    const SizedBox(width: 10),
    Expanded(
      flex: 3,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            item['name'] ?? '#${item['product_id']}',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          Text(
            '${quantityLabel(saleNumber(item['quantity']))} ${item['unit_name'] ?? ''} × ${orderMoney(row, item['unit_price'] ?? 0)}',
            style: const TextStyle(fontSize: 11),
          ),
        ],
      ),
    ),
    const SizedBox(width: 6),
    Flexible(
      flex: 2,
      child: Align(
        alignment: Alignment.centerRight,
        child: Text(
          orderMoney(row, item['line_total'] ?? 0),
          textAlign: TextAlign.end,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
    ),
  ],
);

class OrderDetailPage extends StatefulWidget {
  final ShopOrdersController c;
  final int id;
  const OrderDetailPage(this.c, this.id, {super.key});
  @override
  State<OrderDetailPage> createState() => _OrderDetailPageState();
}

class _OrderDetailPageState extends State<OrderDetailPage> {
  ShopOrdersController get c => widget.c;
  bool history = true;
  int? selectedProof, photo;
  String t(String text) => _t(c, text);
  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(OrderDetailPage old) {
    super.didUpdateWidget(old);
    if (old.id != widget.id) {
      selectedProof = photo = null;
      history = true;
      _load();
    }
  }

  void _load() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) c.load(widget.id, force: true);
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([c, c.w, c.w.auth]),
    builder: (context, _) {
      final row = c.id == widget.id ? c.detail : null;
      return MkPageBody(
        scrollKey: PageStorageKey('shop-order-${widget.id}'),
        refreshApp: c.w.refresh,
        onRefresh: () => c.load(widget.id, force: true),
        child: MkStack(
          gap: MkSpace.sectionGap,
          children: [
            if (c.error != null && c.id == widget.id) ...[
              MkNotice(message: c.error!, tone: MkTone.danger),
              MkButton(
                label: 'Retry order',
                onPressed: c.loading ? null : _load,
              ),
            ],
            if (row == null &&
                (c.loading || c.id != widget.id || c.error == null))
              const MkLoadingState(),
            if (row != null)
              MkSectionGrid(minWidth: 420, children: _content(row)),
          ],
        ),
      );
    },
  );
  List<Widget> _content(OrderData r) {
    final items = orderRows(r['items']),
        requests = orderRows(r['customer_requests']),
        events = orderRows(r['events']);
    final actions = availableActions(r, c.can);
    final delivery = r['fulfillment'] == 'delivery';
    final units = items.fold<double>(
      0,
      (sum, item) => sum + saleNumber(item['quantity']),
    );
    final primary = actions
        .where(
          (a) => ![
            'cancelled',
            'return_pending',
            'confirm',
            'reject',
            'refund',
            'reopen',
          ].contains(a),
        )
        .firstOrNull;
    final total = items.fold<double>(
      0,
      (sum, item) => sum + saleNumber(item['line_total']),
    );
    final path = '/shop/orders/${widget.id}';
    final sale = r['sale_id'];
    return [
      MkPanel(
        child: MkStack(
          gap: 12,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 3,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _small(context, c.date(r['created_at'])),
                      Text(
                        orderMoney(r),
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 23,
                          height: 1.5,
                        ),
                      ),
                      _small(
                        context,
                        '${quantityLabel(units)} ${t(units == 1 ? 'unit' : 'units')} · ${items.length} ${t(items.length == 1 ? 'item' : 'items')}',
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Flexible(
                  flex: 2,
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        _Status(c, r['status'], icon: true),
                        const SizedBox(height: 6),
                        _Status(c, r['payment_status']),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const Divider(height: 1),
            _Roadmap(c, r),
          ],
        ),
      ),
      if (actions.isNotEmpty)
        LayoutBuilder(
          builder: (context, box) {
            final cols = actions.length.clamp(
              1,
              MediaQuery.textScalerOf(context).scale(12) > 17 ||
                      box.maxWidth < 300
                  ? 2
                  : 3,
            );
            return MkStack(
              gap: MkSpace.sm,
              children: [
                for (int offset = 0; offset < actions.length; offset += cols)
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (int i = offset; i < offset + cols; i++) ...[
                          if (i > offset) const SizedBox(width: 8),
                          Expanded(
                            child: i < actions.length
                                ? _actionButton(
                                    r,
                                    actions[i],
                                    primary == actions[i],
                                  )
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      if (r['status'] != 'completed' && r['payment_status'] != 'paid')
        _small(
          context,
          t('Full payment is required before completing this order.'),
        ),
      MkAdaptiveGrid(
        minItemWidth: MediaQuery.textScalerOf(context).scale(156),
        children: [
          _panel(t('Customer'), [
            if (_canChatOrder(c, r))
              TextButton.icon(
                onPressed: () => _orderChat(context, c, r),
                icon: const MkIcon(MkIcons.chat),
                label: const MkLabel('Chat with customer'),
              ),
            _contextRow(
              'View customer',
              _avatar(context, r, 13.5),
              orderBuyer(r),
              [r['phone'], r['email']],
              (r['customer_key'] ?? '').toString().isEmpty
                  ? null
                  : () => context.push(buyerPath(r['customer_key'])),
            ),
          ]),
          _panel(t(prettyOrder(r['fulfillment'])), [
            _contextRow(
              'View fulfillment details',
              CircleAvatar(
                radius: 13.5,
                child: MkReferenceIcon(delivery ? 'truck' : 'store', size: 18),
              ),
              r['address'] ?? prettyOrder(r['fulfillment']),
              [r['fulfillment_instructions']],
              () => showMkSheet<void>(
                context,
                title: t('Fulfillment details'),
                child: MkStack(
                  children: [
                    Text(t(prettyOrder(r['fulfillment']))),
                    for (final key in ['address', 'fulfillment_instructions'])
                      if (r[key] != null) Text(r[key]),
                    if ((r['notes'] ?? '') != '') ...[
                      Text(t('Customer note'), style: _strong),
                      Text(r['notes']),
                    ],
                  ],
                ),
              ),
            ),
          ]),
        ],
      ),
      if (requests.isNotEmpty)
        _panel(t('Customer requests'), [
          for (final (i, req) in requests.indexed) ...[
            if (i > 0) const Divider(),
            Row(
              children: [
                Expanded(
                  child: Text(
                    t(_requestTitle(req)),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                Flexible(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: _Status(c, req['status']),
                  ),
                ),
              ],
            ),
            Text(req['reason'] ?? ''),
            if (req['staff_note'] != null)
              Text('${t('Shop response')}: ${req['staff_note']}'),
            if (req['has_photo'] == true)
              MkButton(
                label: t(
                  photo == req['id']
                      ? 'Close return photo'
                      : 'View return photo',
                ),
                variant: MkButtonVariant.secondary,
                onPressed: () => setState(
                  () => photo = photo == req['id'] ? null : req['id'],
                ),
              ),
            if (photo == req['id'])
              _OrderImage(
                c,
                '$orderBase/${widget.id}/requests/$photo/photo',
                'Customer return evidence',
              ),
            if (c.can('ecommerce_process') && reviewable(req))
              MkButton(
                label: '${t('Review request')} #${req['id']}',
                onPressed: c.loading || c.saving
                    ? null
                    : () => context.push('$path/requests/${req['id']}/review'),
              ),
          ],
        ], icon: MkIcons.chat),
      _panel('${t('Items')} (${items.length})', [
        for (final item in items) _line(c, r, item),
        const Divider(height: 1),
        _pair(
          '${t('Subtotal')} (${items.length} ${t(items.length == 1 ? 'item' : 'items')})',
          orderMoney(r, r['subtotal'] ?? total),
        ),
        _pair(t('Delivery fee'), orderMoney(r, r['delivery_fee'] ?? 0)),
        if (saleNumber(r['discount']) > 0)
          _pair(t('Coupon discount'), orderMoney(r, r['discount'])),
        _pair(t('Total'), orderMoney(r), bold: true),
        if (r['delivery_fee_recipient'] == 'delivery_service')
          _small(
            context,
            t(
              'Customer pays delivery service directly; excluded from shop total.',
            ),
          ),
        if (orderRows(r['promotions']).isNotEmpty)
          _small(
            context,
            '${t('Promotions')}: ${orderRows(r['promotions']).map((p) => p['code'] ?? p['name']).join(', ')}',
          ),
      ], icon: MkIcons.product),
      if (sale != null)
        _panel(t('Linked POS sale'), [
          Text(
            "${t('Sale')} #$sale${saleReversed(r) ? ' · ${t('Voided')}' : ''}",
          ),
          if (c.w.allowed('/sales/$sale'))
            MkButton(
              label: t('View POS sale'),
              variant: MkButtonVariant.secondary,
              onPressed: () => context.go('/sales/$sale'),
            ),
        ], icon: MkIcons.sales),
      if (c.can('ecommerce_payments') || c.can('ecommerce_refunds'))
        _payment(r),
      MkPanel(
        child: MkStack(
          children: [
            InkWell(
              onTap: () => setState(() => history = !history),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Row(
                  children: [
                    const MkIcon(MkIcons.history, size: 19),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        t(history ? 'Hide order history' : 'Order history'),
                        style: _strong,
                      ),
                    ),
                    MkDisclosureIcon(history),
                  ],
                ),
              ),
            ),
            if (history) ...[
              if (events.isEmpty)
                _shopEmpty(
                  t,
                  MkIcons.history,
                  'No order history yet.',
                  'Order status changes will appear here.',
                ),
              for (final event in events)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 6, 12, 0),
                      child: MkIcon(
                        MkIcons.dot,
                        color: Theme.of(context).colorScheme.primary,
                        size: 8,
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            t(prettyOrder(event['event'])),
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          _small(context, c.date(event['created_at'])),
                          if (event['reason'] != null) Text(event['reason']),
                        ],
                      ),
                    ),
                  ],
                ),
            ],
          ],
        ),
      ),
    ];
  }

  Widget _contextRow(
    String label,
    Widget icon,
    String title,
    List<dynamic> lines,
    VoidCallback? tap,
  ) => Semantics(
    button: tap != null,
    label: t(label),
    child: InkWell(
      onTap: tap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: [
            icon,
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  for (final line in lines)
                    if (line != null && line != '')
                      _small(context, line.toString()),
                ],
              ),
            ),
            if (tap != null) const MkIcon(MkIcons.chevronRight, size: 14),
          ],
        ),
      ),
    ),
  );
  Widget _actionButton(OrderData r, String key, bool primary) {
    final colors = Theme.of(context).colorScheme;
    final enabled =
        !c.loading && !c.saving && c.error == null && c.canAct(r, key);
    final icon = switch (key) {
      'accepted' => MkIcons.checkCircle,
      'packing' => MkIcons.product,
      'ready_for_pickup' => MkIcons.shop,
      'dispatched' => MkIcons.truck,
      'completed' => MkIcons.checkCircle,
      'confirm' => MkIcons.payment,
      'refund' => MkIcons.currencyCircleDollar,
      'return_pending' => MkIcons.arrowUUpLeft,
      'reopen' => MkIcons.refresh,
      _ => MkIcons.xCircle,
    };
    return OutlinedButton(
      key: ValueKey('order-$key'),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 72),
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 9),
        backgroundColor: primary ? colors.primaryContainer : colors.surface,
        side: BorderSide(
          color: primary ? colors.primary : colors.outlineVariant,
        ),
      ),
      onPressed: enabled
          ? () => context.push('/shop/orders/${widget.id}/action/$key')
          : null,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          MkIcon(icon, size: 23),
          const SizedBox(height: 6),
          Text(
            t(actionLabel(r, key)),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }

  Widget _payment(OrderData r) {
    final payments = orderRows(r['payments']),
        proofs = payments.where((p) => p['type'] == 'proof').toList();
    final proof = proofs.any((p) => p['id'] == selectedProof)
        ? selectedProof
        : proofs.lastOrNull?['id'];
    final path = '$orderBase/${widget.id}/proofs/$proof';
    return _panel(t('Payment'), [
      Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _small(context, t('Order total')),
                Text(orderMoney(r), style: _strong),
              ],
            ),
          ),
          Flexible(
            child: Align(
              alignment: Alignment.centerRight,
              child: _Status(c, r['payment_status']),
            ),
          ),
        ],
      ),
      ..._account(c, r),
      if (r['payment_method']?['instructions'] != null)
        Text(r['payment_method']['instructions']),
      MkNotice(
        message: t(
          'Check the receiving account or cash receipt for the full amount before approval.',
        ),
      ),
      if (c.can('ecommerce_payments') && proof != null) ...[
        Wrap(
          spacing: MkSpace.sm,
          children: [
            for (final p in proofs)
              ChoiceChip(
                label: Text(
                  "${t('Proof')} #${p['id']} / ${t(prettyOrder(p['status']))}",
                ),
                selected: proof == p['id'],
                onSelected: (_) => setState(() => selectedProof = p['id']),
              ),
          ],
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 210),
          child: _OrderImage(c, path, 'Customer payment proof'),
        ),
        MkButton(
          label: t('Open proof'),
          variant: MkButtonVariant.secondary,
          onPressed: () => showMkSheet<void>(
            context,
            title: t('Payment proof'),
            child: SizedBox(
              height: MediaQuery.sizeOf(context).height * .65,
              child: InteractiveViewer(
                maxScale: 5,
                child: _OrderImage(c, path, 'Full payment proof'),
              ),
            ),
          ),
        ),
      ],
      for (final p in payments.where((p) => p['type'] != 'proof')) ...[
        const Divider(height: 1),
        _pair(
          t(prettyOrder(p['type'])),
          orderMoney(r, p['amount'] ?? 0),
          bold: true,
        ),
        if (p['reference'] != null) Text(p['reference']),
        _small(
          context,
          [
            if (p['actor_id'] != null) "${t('Staff')} #${p['actor_id']}",
            c.date(p['created_at']),
          ].join(' · '),
        ),
        if (p['reason'] != null) Text(p['reason']),
      ],
    ], icon: MkIcons.creditCard);
  }
}

class _Roadmap extends StatelessWidget {
  final ShopOrdersController c;
  final OrderData row;
  const _Roadmap(this.c, this.row);
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final path = [
      'pending',
      'accepted',
      'packing',
      row['fulfillment'] == 'pickup' ? 'ready_for_pickup' : 'dispatched',
      'completed',
    ];
    final status = row['status'] as String? ?? 'unknown';
    if (!path.contains(status)) {
      final events = orderRows(row['events']).map((e) => e['event']).toList();
      final reached = events.skip(events.lastIndexOf('reopened') + 1);
      final last = status == 'return_pending'
          ? 3
          : path.lastIndexWhere(reached.contains).clamp(0, 4);
      path.length = last + 1;
      if (status != 'return_pending' && reached.contains('return_pending')) {
        path.add('return_pending');
      }
      path.add(status);
    } else if (status != 'pending') {
      path.removeAt(0);
    }
    final current = path.indexOf(status);
    Widget step(int i) {
      final key = path[i];
      final color = i > current
          ? colors.outlineVariant
          : key == 'return_pending'
          ? Colors.orange.shade800
          : ['expired', 'cancelled'].contains(key)
          ? colors.error
          : key == 'completed'
          ? Colors.green.shade700
          : colors.primary;
      return Expanded(
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Divider(color: i == 0 ? Colors.transparent : color),
                ),
                CircleAvatar(
                  radius: 11,
                  backgroundColor: color,
                  foregroundColor: i > current
                      ? colors.onSurface
                      : Colors.white,
                  child: i < current
                      ? const MkIcon(MkIcons.check, size: 14)
                      : Text('${i + 1}', style: const TextStyle(fontSize: 11)),
                ),
                Expanded(
                  child: Divider(
                    color: i == path.length - 1
                        ? Colors.transparent
                        : i < current
                        ? colors.primary
                        : colors.outlineVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 5),
            Text(
              _t(c, key == 'pending' ? 'Order placed' : prettyOrder(key)),
              textAlign: TextAlign.center,
              style: MkTypography.caption.copyWith(
                fontWeight: i == current ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ],
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, b) {
        final min = MediaQuery.textScalerOf(context).scale(57) * path.length;
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: min > b.maxWidth ? min : b.maxWidth,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: List.generate(path.length, step),
            ),
          ),
        );
      },
    );
  }
}

class OrderCustomerPage extends StatelessWidget {
  final ShopOrdersController c;
  final int id;
  final ShopCustomersController buyers;
  const OrderCustomerPage(this.c, this.id, this.buyers, {super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: c,
    builder: (context, _) {
      final key = c.id == id ? (c.detail?['customer_key'] as String?) : null;
      if (key == null || key.isEmpty) {
        return MkPageBody(
          refreshApp: c.w.refresh,
          onRefresh: () => c.load(id, force: true),
          child: c.loading || c.id != id
              ? const MkLoadingState()
              : MkNotice(message: c.error ?? _t(c, 'Customer unavailable.')),
        );
      }
      return ShopBuyerPage(buyers, key, key: ValueKey((c.epoch, key)));
    },
  );
}
