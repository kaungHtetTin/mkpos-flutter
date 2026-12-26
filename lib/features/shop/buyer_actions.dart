part of 'orders.dart';

class BuyerActionPage extends StatelessWidget {
  final ShopCustomersController buyers;
  final String customerKey, kind;
  const BuyerActionPage(this.buyers, this.customerKey, this.kind, {super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      buyers,
      buyers.orders.w,
      buyers.orders.w.auth,
    ]),
    builder: (context, _) {
      final p = buyers.lookup(customerKey);
      if (p == null) return const MkLoadingState();
      if (p.customer == null) return _buyerLoading(p);
      final block = kind == 'block';
      if (!(block ? p.process : kind == 'credit' && p.canLink)) {
        return MkPageBody(
          refreshApp: p.orders.w.refresh,
          onRefresh: p.load,
          child: MkNotice(
            message: _t(
              p.orders,
              'This action is unavailable for your account.',
            ),
          ),
        );
      }
      return _BuyerForm(
        p,
        block,
        key: ValueKey((p, kind, p.customer!['blocked'])),
      );
    },
  );
}

class _BuyerForm extends StatefulWidget {
  final BuyerProfile p;
  final bool block;
  const _BuyerForm(this.p, this.block, {super.key});
  @override
  State<_BuyerForm> createState() => _BuyerFormState();
}

class _BuyerFormState extends State<_BuyerForm> {
  BuyerProfile get p => widget.p;
  ShopOrdersController get c => p.orders;
  bool get blocked => p.customer?['blocked'] == true;
  String t(String v) => _t(c, v);
  final reason = TextEditingController();
  OrderData? choice;
  bool create = false;
  String? error;
  late Future<OrderData> options = matches();
  Future<OrderData> matches() => c.read('${p.path}/credit-options');
  @override
  void dispose() {
    reason.dispose();
    super.dispose();
  }

  Future<void> refresh() async {
    if (p.saving) return;
    await p.load();
    if (mounted && !widget.block && p.canLink) {
      setState(() => options = matches());
    }
  }

  Future<void> choose() async {
    final contact = await showMkSheet<OrderData>(
      context,
      title: t('Choose credit contact'),
      layout: MkSheetLayout.picker,
      child: _CreditPicker(p),
    );
    if (mounted && p.canLink && contact != null) select(contact);
  }

  void select(OrderData? row) => setState(() {
    create = row == null;
    choice = row;
    error = null;
  });
  Future<void> save() async {
    if (p.saving || !widget.block && choice == null && !create) return;
    final route = ModalRoute.of(context),
        router = GoRouter.of(context),
        profile = p;
    FocusScope.of(context).unfocus();
    setState(() => error = null);
    final text = reason.text.trim();
    try {
      await profile.save(
        block: widget.block,
        payload: widget.block
            ? {
                'blocked': !blocked,
                'reason': blocked || text.isEmpty ? null : text,
              }
            : create
            ? {'create_new': true}
            : {'contact_id': choice!['id']},
      );
      if (profile.active && route?.isCurrent == true && router.canPop()) {
        router.pop();
      }
    } catch (e) {
      if (mounted) {
        setState(() => error = e.toString());
        showMkSnackBar(context, error!);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = p.customer!;
    final enabled =
        !p.loading &&
        !p.saving &&
        p.error == null &&
        (widget.block || choice != null || create);
    return PopScope(
      canPop: !p.saving,
      child: Column(
        children: [
          Expanded(
            child: MkPageBody(
              refreshApp: c.w.refresh,
              onRefresh: refresh,
              child: MkStack(
                children: [
                  MkResponsiveColumns.form(
                    primary: MkPanel(
                      child: Row(
                        children: [
                          _buyerAvatar(context, p),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _small(context, t('Buyer')),
                                Text(orderBuyer(r), style: _strong),
                                for (final key in ['phone', 'email'])
                                  if ((r[key] ?? '') != '')
                                    _small(context, r[key]),
                                if (!widget.block)
                                  _small(
                                    context,
                                    t('No credit contact linked'),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    secondary: MkStack(
                      children: [
                        if (widget.block) ...[
                          MkNotice(
                            message: t(
                              blocked
                                  ? 'Allow this customer to place new orders at your shop.'
                                  : 'This customer will no longer be able to place new orders at your shop. Existing orders and history will remain available.',
                            ),
                            tone: blocked ? MkTone.info : MkTone.warning,
                          ),
                          if (!blocked)
                            MkPanel(
                              child: MkStack(
                                children: [
                                  MkTextField(
                                    label: t('Reason (optional)'),
                                    hint: t(
                                      'Enter a reason for blocking this customer',
                                    ),
                                    controller: reason,
                                    stackedLabel: true,
                                    maxLines: 4,
                                    enabled: !p.saving,
                                    inputFormatters: [
                                      LengthLimitingTextInputFormatter(200),
                                    ],
                                    onChanged: (_) => setState(() {}),
                                  ),
                                  _small(
                                    context,
                                    '${reason.text.characters.length}/200',
                                  ),
                                ],
                              ),
                            )
                          else if ((r['block_reason'] ?? '') != '')
                            _panel(t('Reason'), [Text(r['block_reason'])]),
                        ] else ...[
                          _panel(t('Link to an existing credit contact'), [
                            _small(
                              context,
                              t(
                                "Choose a credit contact to use for this customer's credit account.",
                              ),
                            ),
                            FutureBuilder<OrderData>(
                              future: options,
                              builder: (context, s) {
                                final rows = orderRows(s.data?['matches']);
                                return MkStack(
                                  children: [
                                    if (s.connectionState !=
                                        ConnectionState.done)
                                      const MkLoadingState(),
                                    if (s.hasError) ...[
                                      MkNotice(
                                        message: s.error.toString(),
                                        tone: MkTone.danger,
                                      ),
                                      MkButton(
                                        label: t('Retry'),
                                        onPressed: () =>
                                            setState(() => options = matches()),
                                      ),
                                    ],
                                    for (final a in rows)
                                      option(a, recommended: true),
                                    if (choice != null &&
                                        !rows.any(
                                          (a) => a['id'] == choice!['id'],
                                        ))
                                      option(choice),
                                  ],
                                );
                              },
                            ),
                            MkButton(
                              label: t(
                                'Choose another existing credit contact',
                              ),
                              icon: MkIcons.search,
                              variant: MkButtonVariant.secondary,
                              onPressed: p.saving ? null : choose,
                            ),
                          ]),
                          _panel(t('Or create a new credit contact'), [
                            _small(
                              context,
                              t(
                                "Create a separate credit contact using this customer's details.",
                              ),
                            ),
                            option(null),
                          ]),
                          MkNotice(
                            message: t(
                              'Linking does not merge records or create a credit balance. Shop order history remains unchanged.',
                            ),
                          ),
                        ],
                        if (error != null || p.error != null)
                          MkNotice(
                            message: error ?? p.error!,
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
              onPressed: p.saving ? null : () => context.pop(),
            ),
            primary: MkButton(
              label: t(
                widget.block
                    ? (blocked ? 'Unblock customer' : 'Block customer')
                    : 'Link contact',
              ),
              busy: p.saving,
              variant: widget.block && !blocked
                  ? MkButtonVariant.danger
                  : MkButtonVariant.primary,
              onPressed: enabled ? save : null,
            ),
          ),
        ],
      ),
    );
  }

  Widget option(OrderData? a, {bool recommended = false}) {
    final selected = a == null ? create : choice?['id'] == a['id'];
    return Semantics(
      checked: selected,
      inMutuallyExclusiveGroup: true,
      child: InkWell(
        onTap: p.saving ? null : () => select(a),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              MkIcon(
                selected ? MkIcons.radioButton : MkIcons.circle,
                size: 19,
                color: selected ? Theme.of(context).colorScheme.primary : null,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      a == null ? t('Create new credit contact') : a['name'],
                      style: _strong,
                    ),
                    if (a == null)
                      _small(context, orderBuyer(p.customer!))
                    else ...[
                      _small(
                        context,
                        "${t('Contact')} #${a['id']}${recommended ? ' · ${t('Recommended match')}' : ''}",
                      ),
                      for (final k in ['phone', 'email'])
                        if ((a[k] ?? '') != '') _small(context, a[k]),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CreditPicker extends StatefulWidget {
  final BuyerProfile p;
  const _CreditPicker(this.p);
  @override
  State<_CreditPicker> createState() => _CreditPickerState();
}

class _CreditPickerState extends State<_CreditPicker> {
  final input = TextEditingController();
  Timer? debounce;
  late final list = PagedController(
    fetch: (q) =>
        widget.p.orders.read('/customers?${Uri(queryParameters: q).query}'),
  );
  @override
  void initState() {
    super.initState();
    list.reload();
  }

  @override
  void dispose() {
    debounce?.cancel();
    input.dispose();
    list.dispose();
    super.dispose();
  }

  void search(String value) {
    debounce?.cancel();
    debounce = Timer(
      const Duration(milliseconds: 300),
      () => list.reload(parameters: {'q': value.trim()}),
    );
  }

  @override
  Widget build(BuildContext context) {
    String t(String v) => _t(widget.p.orders, v);
    return ListenableBuilder(
      listenable: Listenable.merge([list, widget.p.orders.w]),
      builder: (context, _) {
        if (!widget.p.canLink) return const SizedBox.shrink();
        return MkSearchList.builder(
          search: MkSearchField(
            label: t('Search name, phone or email'),
            controller: input,
            onChanged: search,
            onClear: () => search(''),
          ),
          localShortcut: true,
          padding: const EdgeInsets.fromLTRB(
            MkSpace.pageEdge,
            4,
            MkSpace.pageEdge,
            12,
          ),
          itemCount: list.items.length + 1,
          itemBuilder: (context, i) {
            if (i < list.items.length) {
              final a = list.items[i];
              return MkSheetAction(
                value: a,
                label: a['name'],
                literal: true,
                icon: MkIcons.customer,
                subtitle: [
                  a['phone'],
                  a['email'],
                ].where((v) => v != null && v != '').join(' · '),
              );
            }
            final filtered = (list.query['q'] ?? '').isNotEmpty;
            return _shopListFooter(
              context,
              list,
              t,
              filtered
                  ? MkEmptyState.filtered(
                      title: t('No matching credit contacts.'),
                      icon: MkIcons.customers,
                      message: t('Try a different name or phone number.'),
                      clearLabel: t('Clear search'),
                      onClear: () {
                        debounce?.cancel();
                        input.clear();
                        list.reload(parameters: {});
                      },
                    )
                  : _shopEmpty(
                      t,
                      MkIcons.customers,
                      'No credit contacts yet',
                      'Saved customers will appear here.',
                    ),
              'Retry',
            );
          },
        );
      },
    );
  }
}
