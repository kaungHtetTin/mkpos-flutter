part of 'orders.dart';

class OrderFormPage extends StatelessWidget {
  final ShopOrdersController c;
  final int id;
  final String? command;
  final int? requestId;
  const OrderFormPage(
    this.c,
    this.id, {
    this.command,
    this.requestId,
    super.key,
  });
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([c, c.w, c.w.auth]),
    builder: (context, _) {
      final order = c.id == id ? c.detail : null;
      final request = orderRows(order?['customer_requests'])
          .where((e) => e['id'] == requestId)
          .firstOrNull;
      final allowed =
          order != null &&
          (requestId == null
              ? c.canAct(order, command ?? '')
              : request != null &&
                    c.can('ecommerce_process') &&
                    reviewable(request));
      if (!allowed) {
        return MkPageBody(
          refreshApp: c.w.refresh,
          onRefresh: () => c.load(id, force: true),
          child: order == null && (c.loading || c.id != id)
              ? const MkLoadingState()
              : MkStack(
                  children: [
                    MkNotice(
                      message:
                          c.error ??
                          _t(c, 'This action is no longer available.'),
                    ),
                    MkButton(
                      label: _t(c, 'Back to order'),
                      onPressed: () => context.pop(),
                    ),
                  ],
                ),
        );
      }
      return _OrderForm(
        c,
        order,
        command,
        requestId == null ? null : request,
        key: ObjectKey(order),
      );
    },
  );
}

class _OrderForm extends StatefulWidget {
  final ShopOrdersController c;
  final OrderData order;
  final String? command;
  final OrderData? request;
  const _OrderForm(this.c, this.order, this.command, this.request, {super.key});
  @override
  State<_OrderForm> createState() => _OrderFormState();
}

class _OrderFormState extends State<_OrderForm> {
  ShopOrdersController get c => widget.c;
  OrderData get r => widget.order;
  OrderData? get req => widget.request;
  String? get action => widget.command;
  String t(String v) => _t(c, v);
  final note = TextEditingController(), reference = TextEditingController();
  bool returned = false, verified = false;
  late String decision = req?['type'] == 'change' || resolve
      ? 'resolved'
      : 'approved';
  bool get resolve => req?['type'] == 'return' && req?['status'] == 'approved';
  bool get ready =>
      !resolve || saleReversed(r) && r['payment_status'] == 'refunded';
  bool get payment => action == 'confirm' || action == 'refund';
  bool get reason => ['cancelled', 'return_pending', 'reject'].contains(action);
  bool get needsGoods =>
      action == 'cancelled' && r['status'] == 'return_pending' ||
      req?['type'] == 'cancellation' &&
          decision == 'approved' &&
          ['dispatched', 'return_pending'].contains(r['status']);
  bool get enabled =>
      ready &&
      !c.saving &&
      !c.loading &&
      c.error == null &&
      (!payment || verified) &&
      (!needsGoods || returned);
  String? error;
  Map<String, String> errors = {};
  @override
  void dispose() {
    note.dispose();
    reference.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (!enabled) return;
    FocusScope.of(context).unfocus();
    final message = note.text.trim();
    if (req != null && message.runes.length < 5 || reason && message.isEmpty) {
      setState(
        () => errors = req != null
            ? {'staff_note': t('Enter at least five characters.')}
            : {'reason': t('Enter a reason.')},
      );
      return;
    }
    final (String command, OrderData payload) = switch (action) {
      null => (
        'requests/${req!['id']}',
        {
          'status': decision,
          'staff_note': message,
          'return_confirmed': needsGoods && returned,
        },
      ),
      'reopen' => ('reopen', <String, dynamic>{}),
      'reject' => ('payments/reject', {'reason': message}),
      'confirm' || 'refund' => (
        'payments/$action',
        {
          'amount': saleNumber(r['total']),
          'reference': reference.text.trim(),
          'verified': verified,
          'review_note': message,
        },
      ),
      _ => (
        'transition',
        {
          'status': action,
          'reason': reason ? message : '',
          'return_confirmed': returned,
        },
      ),
    };
    setState(() {
      error = null;
      errors = {};
    });
    final route = ModalRoute.of(context);
    final router = GoRouter.of(context);
    final epoch = c.epoch;
    final controller = c;
    try {
      await controller.submit(r, command, payload);
      if (controller.epoch == epoch &&
          route?.isCurrent == true &&
          router.canPop()) {
        router.pop();
      }
    } catch (e) {
      if (!mounted) return;
      final fields = e is ApiException ? (e.payload?['errors']) : null;
      setState(() {
        error = e.toString();
        if (fields is Map) {
          errors = {
            for (final entry in fields.entries)
              entry.key.toString(): entry.value is List
                  ? '${(entry.value as List).firstOrNull ?? ''}'
                  : entry.value.toString(),
          };
        }
      });
      if (errors.isEmpty) showMkSnackBar(context, error!);
    }
  }

  String get label => switch (action) {
    null => resolve ? 'Resolve request' : 'Save decision',
    'cancelled' => 'Confirm cancellation',
    'confirm' => 'Confirm paid',
    'refund' => 'Confirm refund',
    'dispatched' => 'Confirm dispatch',
    _ => actionLabel(r, action!),
  };
  Widget check(String label, bool value, ValueChanged<bool> change) =>
      CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        dense: true,
        controlAffinity: ListTileControlAffinity.leading,
        title: Text(t(label)),
        value: value,
        onChanged: c.saving ? null : (v) => setState(() => change(v == true)),
      );
  Widget field(String name, String label, {bool required = false}) =>
      MkTextField(
        label: t(label),
        stackedLabel: true,
        required: required,
        controller: name == 'reference' ? reference : note,
        maxLines: name == 'reference' ? 1 : 4,
        error: errors[name],
        enabled: !c.saving,
        inputFormatters: [
          LengthLimitingTextInputFormatter(name == 'reference' ? 255 : 2000),
        ],
        onChanged: (_) => setState(() {
          errors.remove(name);
          error = null;
        }),
      );
  @override
  Widget build(BuildContext context) {
    final proof = orderRows(r['payments'])
        .where((p) => p['type'] == 'proof')
        .lastOrNull;
    return PopScope(
      canPop: !c.saving,
      child: Column(
        children: [
          Expanded(
            child: MkPageBody(
              refreshApp: c.w.refresh,
              onRefresh: () async {
                if (!c.saving) await c.load(r['id'], force: true);
              },
              child: MkStack(
                children: [
                  MkResponsiveColumns.form(
                    primary: _panel(orderRef(r), [
                      _pair(t('Customer'), orderBuyer(r)),
                      _pair(t('Order status'), t(prettyOrder(r['status']))),
                      _pair(
                        t('Payment status'),
                        t(prettyOrder(r['payment_status'])),
                      ),
                      _pair(t('Total'), orderMoney(r), bold: true),
                    ]),
                    secondary: MkStack(
                      children: [
                        if (req != null) ...review(req!),
                        if (action == 'cancelled')
                          MkNotice(
                            message: t(
                              'Cancellation releases stock reservations and preserves order history.',
                            ),
                          ),
                        if (action == 'cancelled' &&
                            r['payment_status'] == 'paid')
                          MkNotice(
                            message: t(
                              'You must refund this payment separately.',
                            ),
                          ),
                        if (action == 'return_pending')
                          MkNotice(
                            message: t(
                              'Keep stock reserved until the goods have physically returned.',
                            ),
                          ),
                        if (action == 'dispatched')
                          MkNotice(
                            message: t(
                              'Confirm that this order has been handed over to the courier for delivery.',
                            ),
                          ),
                        if (action == 'reopen')
                          MkNotice(
                            message: t(
                              'Reopen this expired order to review the submitted payment.',
                            ),
                          ),
                        if (action == 'completed')
                          MkNotice(
                            message: t(
                              'Confirm that the customer received the order.',
                            ),
                          ),
                        if (action == 'refund')
                          _panel(t('Items'), [
                            for (final item in orderRows(r['items']))
                              _line(c, r, item),
                          ]),
                        if (payment) ...[
                          if (action == 'refund' &&
                              r['sale_id'] != null &&
                              !saleReversed(r))
                            MkNotice(
                              message: t(
                                'Reverse the linked sale through the PIN-protected Sales workflow before recording the refund.',
                              ),
                            ),
                          if (action == 'confirm' && closedOrder(r))
                            MkNotice(
                              message: t(
                                'This order stays closed. Record the payment for a separate refund.',
                              ),
                            ),
                          _panel(
                            t(
                              action == 'refund'
                                  ? 'Refund amount (full amount)'
                                  : 'Order amount (full amount)',
                            ),
                            [
                              Text(
                                orderMoney(r),
                                style: const TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              ..._account(c, r),
                              if (action == 'confirm' && proof != null) ...[
                                Text(t('Payment proof'), style: _strong),
                                _OrderImage(
                                  c,
                                  '$orderBase/${r['id']}/proofs/${proof['id']}',
                                  'Customer payment proof',
                                ),
                                _small(
                                  context,
                                  t(
                                    'Verify the receiving account. A screenshot alone is not proof of payment.',
                                  ),
                                ),
                              ],
                              field('reference', 'Reference'),
                              field('review_note', 'Review note'),
                              check(
                                action == 'refund'
                                    ? 'I have sent the full refund.'
                                    : 'I have verified receipt of the full amount.',
                                verified,
                                (v) => verified = v,
                              ),
                            ],
                          ),
                        ],
                        if (reason)
                          MkPanel(
                            child: MkStack(
                              children: [
                                field(
                                  'reason',
                                  action == 'reject'
                                      ? 'Reason for rejection'
                                      : 'Reason',
                                  required: true,
                                ),
                                _small(
                                  context,
                                  "${note.text.characters.length} / 2000",
                                ),
                                if (action == 'reject')
                                  _small(
                                    context,
                                    t('The customer can see this reason.'),
                                  ),
                              ],
                            ),
                          ),
                        if (needsGoods)
                          check(
                            'Goods have physically returned',
                            returned,
                            (v) => returned = v,
                          ),
                        if (error != null || c.error != null)
                          MkNotice(
                            message: error ?? c.error!,
                            tone: MkTone.danger,
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          MkFormActions(
            secondary: MkButton(
              label: t('Cancel'),
              variant: MkButtonVariant.cancel,
              onPressed: c.saving ? null : () => context.pop(),
            ),
            primary: MkButton(
              label: t(label),
              busy: c.saving,
              variant: ['cancelled', 'reject'].contains(action)
                  ? MkButtonVariant.danger
                  : MkButtonVariant.primary,
              onPressed: enabled ? save : null,
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> review(OrderData request) {
    final changes = request['requested_changes'];
    final items = orderRows(r['items']);
    final type = request['type'];
    return [
      _panel(t(_requestTitle(request)), [
        _pair(
          "${t('Request')} #${request['id']}",
          c.date(request['created_at']),
        ),
        Text(request['reason'] ?? ''),
        if (changes is OrderData) ...[
          MkNotice(
            message: t(
              'Arrange changes with the customer. Resolving this request does not edit the original order.',
            ),
          ),
          for (final e in changes.entries)
            if (e.key != 'items')
              _pair(t(prettyOrder(e.key)), '${e.value ?? ''}'),
          for (final item in orderRows(changes['items']))
            _pair(
              items
                      .where((i) => i['product_id'] == item['product_id'])
                      .firstOrNull?['name'] ??
                  "#${item['product_id']}",
              "× ${item['quantity']}",
            ),
        ],
        if (request['has_photo'] == true)
          _OrderImage(
            c,
            "$orderBase/${r['id']}/requests/${request['id']}/photo",
            'Customer return evidence',
          ),
      ]),
      MkPanel(
        child: MkStack(
          children: [
            if (resolve)
              MkNotice(
                message: t(
                  'Confirm physical return, void the linked POS sale and record the full refund before resolving this request.',
                ),
              )
            else
              MkFilterChoices(
                label: t('Decision'),
                value: decision,
                enabled: !c.saving,
                options: {
                  if (type == 'change')
                    'resolved': t('Mark resolved')
                  else
                    'approved': t(
                      type == 'return' ? 'Accept return' : 'Approve request',
                    ),
                  'rejected': t(
                    type == 'return' ? 'Reject return' : 'Decline request',
                  ),
                },
                onChanged: (v) => setState(() {
                  decision = v;
                  returned = false;
                }),
              ),
            field('staff_note', 'Review note', required: true),
            _small(context, '${note.text.characters.length} / 2000'),
          ],
        ),
      ),
    ];
  }
}
