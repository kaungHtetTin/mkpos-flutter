part of '../transactions/transactions.dart';

class ContactForm extends StatefulWidget {
  final ContactController c;
  final int? id, paymentId;
  final bool payment;
  const ContactForm(
    this.c, {
    super.key,
    this.id,
    this.payment = false,
    this.paymentId,
  });
  @override
  State<ContactForm> createState() => _ContactFormState();
}

class _ContactFormState extends State<ContactForm> {
  ContactController get c => widget.c;
  bool get payment => widget.payment;
  bool get editing => payment ? widget.paymentId != null : widget.id != null;
  late final labels = payment
      ? {'amount': 'Amount', 'note': 'Note'}
      : c.supplier
      ? _supplierLabels
      : const {
          'name': 'Customer name',
          'phone': 'Phone',
          'email': 'Email',
          'address': 'Address',
          'note': 'Note',
        };
  late final fields = {
    for (final key in labels.keys) key: TextEditingController(),
  };
  FormSession? session;
  String? operationId;
  final errors = <String, String>{};
  final scroll = ScrollController();
  TransactionRow movement = {};
  late String direction = c.directions.keys.first, method = c.methods.first;
  TransactionRow? account;
  bool loading = false, saving = false, uncertain = false;
  String? failure, error;
  bool get allowed => payment
      ? c.payments(editing ? 'update' : 'create')
      : c.can(editing ? 'update' : 'create');
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ScaffoldMessenger.of(context).removeCurrentSnackBar();
    });
    if (allowed && widget.id != null) load();
  }

  Future<void> load() async {
    setState(() {
      failure = null;
      loading = true;
    });
    try {
      final id = widget.id!;
      final profile = c.accounts[id]?.profile ?? await c.profile(id);
      if (!mounted) return;
      account = profile;
      TransactionRow data = profile;
      if (payment) {
        if (c.settings.isEmpty) {
          try {
            await c.configure();
          } on ApiException {
            /* Use the default payment methods when settings are unavailable. */
          }
        }
        if (!mounted) return;
        method = c.methods.first;
        data = {};
        if (editing) {
          data = await c.read(
            '/${c.kind}-payments/${widget.paymentId}',
          ) as TransactionRow;
          if (data['${c.kind}_id'] != id) {
            throw const ApiException(
              'This payment belongs to another account.',
            );
          }
          movement = data;
          if (c.supplier && mounted && c.payments('delete')) {
            c.paymentDeleteActions[(id, widget.paymentId!)] = deletePayment;
            c.profileChanged();
          }
          direction = data['direction'];
          method = data['payment_method'] ?? method;
        }
      }
      if (!mounted) return;
      for (final entry in fields.entries) {
        entry.value.text = (data[entry.key] ?? '').toString();
      }
    } catch (e) {
      failure = e.toString();
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> deletePayment() async {
    if (!mounted || saving || c.busy) return;
    if (await _removeContact(context, c, movement, owner: widget.id) &&
        mounted &&
        ModalRoute.of(context)!.isCurrent) {
      context.pop();
    }
  }

  @override
  void dispose() {
    session?.dispose();
    if (widget.paymentId != null && widget.id != null) {
      final key = (widget.id!, widget.paymentId!);
      if (c.paymentDeleteActions[key] == deletePayment) {
        c.paymentDeleteActions.remove(key);
      }
    }
    scroll.dispose();
    for (final field in fields.values) {
      field.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    if (saving || uncertain || !allowed) return;
    FocusScope.of(context).unfocus();
    final data = <String, dynamic>{
      for (final e in fields.entries) e.key: e.value.text.trim(),
    };
    errors.clear();
    error = null;
    if (payment) {
      final amount = int.tryParse(data['amount']);
      if (amount == null || amount < 1) {
        errors['amount'] = 'Enter a positive whole amount.';
      }
      data.addAll({
        'amount': amount,
        'direction': direction,
        'payment_method': method,
        if (editing || c.supplier) '${c.kind}_id': widget.id,
      });
    } else {
      if (data['name'] == '') errors['name'] = 'Enter a ${c.kind} name.';
      if (!c.supplier) {
        data['email'] = data['email'].toLowerCase();
        if (data['email'] != '' &&
            !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(data['email'])) {
          errors['email'] = 'Enter a valid email address.';
        }
      }
    }
    setState(() => saving = errors.isEmpty);
    if (!saving) {
      if (scroll.hasClients) scroll.jumpTo(0);
      focusFormError(
        context,
        fields.entries
            .where((e) => errors.containsKey(e.key))
            .firstOrNull
            ?.value,
      );
      return;
    }
    try {
      operationId = newRequestId();
      final result = await c.write(
        context,
        method: editing ? 'PUT' : 'POST',
        id: widget.id,
        payment: payment,
        paymentId: widget.paymentId,
        body: {...data, 'operation_uuid': operationId},
      );
      if (!mounted || result == null) return;
      final id = widget.id ?? result['id'];
      if (id == null) {
        throw const ApiException(
          'Missing account ID. Check the directory before retrying.',
        );
      }
      showMkSnackBar(
        context,
        payment ? 'Payment saved.' : '${c.title} saved.',
        tone: MkTone.success,
      );
      if ((!payment && !editing) || (payment && c.accounts[id] == null)) {
        context.pushReplacement('/${c.resource}/$id');
      } else {
        context.pop();
      }
    } catch (e) {
      if (!mounted) return;
      final validation = e is ApiException ? (e.payload?['errors']) : null;
      if (validation is Map) {
        for (final key in labels.keys) {
          if (validation[key] is List) {
            errors[key] = validation[key].first.toString();
          }
        }
      }
      uncertain =
          e is! ApiException ||
          e.status == null ||
          e.status! >= 500 ||
          e.payload?['code'] == 'operation_exists';
      error = uncertain
          ? 'Save could not be confirmed. Check the account before trying again.'
          : e.toString();
      if (scroll.hasClients) scroll.jumpTo(0);
      focusFormError(
        context,
        fields.entries
            .where((e) => errors.containsKey(e.key))
            .firstOrNull
            ?.value,
      );
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Widget paymentFields(Widget child) =>
      editing ? MkPanel(title: 'Payment details', child: child) : child;
  Widget field(String key) {
    final multiline = key == 'note' || key == 'address';
    final hint = switch (key) {
      'amount' => '0',
      'name' => 'Enter customer name',
      'phone' => 'Enter phone number',
      'email' => 'Enter email address',
      'address' => 'Enter address',
      _ => payment ? 'Add a note' : 'Add a note about this customer',
    };
    return MkStack(
      gap: MkSpace.labelGap,
      children: [
        MkTextField(
          key: ValueKey('contact-$key'),
          prefix: key == 'amount' && !editing
              ? SizedBox(
                  width: 52,
                  child: Center(child: Text(c.inventory.sell.currency)),
                )
              : null,
          label: !payment && !c.supplier && editing
              ? const {
                  'name': 'Full name',
                  'phone': 'Phone number',
                  'email': 'Email address',
                  'address': 'Address',
                  'note': 'Note (optional)',
                }[key]!
              : key == 'amount' && !editing
              ? 'Amount'
              : key == 'amount'
              ? 'Amount (${c.inventory.sell.currency})'
              : key == 'name' && !c.supplier
              ? 'Name'
              : !c.supplier && ['email', 'address', 'note'].contains(key)
              ? '${labels[key]} (optional)'
              : labels[key]!,
          controller: fields[key],
          textInputAction: key == 'note' || key == 'address'
              ? null
              : TextInputAction.next,
          hint: hint,
          stackedLabel: true,
          enabled: !saving,
          required: key == 'name' || key == 'amount',
          error: errors[key],
          keyboardType: switch (key) {
            'amount' => TextInputType.number,
            'phone' => TextInputType.phone,
            'email' => TextInputType.emailAddress,
            _ => null,
          },
          maxLines: multiline ? 3 : 1,
        ),
        if (multiline)
          ValueListenableBuilder(
            valueListenable: fields[key]!,
            builder: (context, v, _) => _caption(
              context,
              '${v.text.characters.length} characters',
              end: true,
            ),
          ),
      ],
    );
  }

  Map<String, String> get directions => c.supplier
      ? const {
          'shop_to_supplier': 'Shop pays supplier',
          'supplier_to_shop': 'Supplier refunds shop',
        }
      : const {
          'customer_to_shop': 'Customer pays shop',
          'shop_to_customer': 'Shop pays customer',
        };
  Widget directionChoice(String key) {
    final first = key == directions.keys.first, selected = key == direction;
    final color = Theme.of(context).colorScheme;
    final hint = c.supplier
        ? first
              ? 'Reduce amount we owe this supplier'
              : 'Record money returned by the supplier'
        : first
        ? 'Reduce customer balance'
        : 'Increase customer balance';
    return Semantics(
      checked: selected,
      inMutuallyExclusiveGroup: true,
      child: Card(
        color: selected ? color.primaryContainer : null,
        child: InkWell(
          onTap: saving ? null : () => setState(() => direction = key),
          borderRadius: BorderRadius.circular(MkSurfaceStyle.cardRadius),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: MkStack(
              gap: MkSpace.labelGap,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    CircleAvatar(
                      radius: 14,
                      backgroundColor: selected
                          ? color.primary
                          : color.surfaceContainerHighest,
                      child: MkIcon(
                        first ? MkIcons.arrowDown : MkIcons.arrowUp,
                        size: 18,
                        color: selected
                            ? color.onPrimary
                            : color.onSurfaceVariant,
                      ),
                    ),
                    MkIcon(
                      selected ? MkIcons.radioButton : MkIcons.circle,
                      size: 19,
                      color: selected ? color.primary : color.outline,
                    ),
                  ],
                ),
                MkLabel(
                  directions[key]!,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                _caption(context, hint),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!allowed) {
      return const Padding(
        padding: MkSpace.pagePadding,
        child: MkNotice(message: 'Permission denied.', tone: MkTone.danger),
      );
    }
    if (loading) {
      return const Padding(
        padding: MkSpace.pagePadding,
        child: MkLoadingState(),
      );
    }
    if (failure != null) {
      return ListView(
        padding: MkSpace.pagePadding,
        children: [
          MkNotice(message: failure!, tone: MkTone.danger),
          MkButton(label: 'Try again', onPressed: load),
        ],
      );
    }
    final balance = saleNumber(account?['balance']);
    session ??= FormSession(
      context,
      c.workspace.formExits,
      () => {
        for (final e in fields.entries) e.key: e.value.text,
        'method': method,
        'direction': direction,
      },
      () => saving,
    );
    return Column(
      children: [
        Expanded(
          child: MkRefreshIndicator(
            onRefresh: c.workspace.refresh,
            child: ListView(
              controller: scroll,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: MkSpace.pagePadding,
              children: [
                MkStack(
                  gap: MkSpace.sectionGap,
                  children: [
                    if (error != null)
                      MkNotice(message: error!, tone: MkTone.danger),
                    if (uncertain && operationId != null)
                      _CheckOperation(c.inventory.api, operationId!, (id) {
                        session?.finish();
                        showMkSnackBar(
                          context,
                          'Record confirmed',
                          tone: MkTone.success,
                        );
                        c.onPaymentChange?.call();
                        if (c.started) unawaited(c.history.refreshLoaded());
                        if (widget.id != null) c.accounts[widget.id]?.reload();
                        if (!editing && !payment) {
                          context.pushReplacement('/${c.resource}/$id');
                        } else {
                          context.pop();
                        }
                      }),
                    if (payment) ...[
                      MkResponsiveColumns.form(
                        primary: MkStack(
                          children: [
                            MkPanel(
                              child: MkStack(
                                children: [
                                  _identity(
                                    context,
                                    account!['name'],
                                    leading: _avatar(
                                      context,
                                      account!['name'],
                                      size: editing ? 42 : 50,
                                      muted: true,
                                    ),
                                    lines: [
                                      '${c.title} · #${widget.id}',
                                      if (c.supplier &&
                                          (account!['phone'] ?? '') != '')
                                        account!['phone'],
                                    ],
                                    trailing: editing
                                        ? Flexible(
                                            child: Container(
                                              padding: const EdgeInsets.all(6),
                                              decoration: BoxDecoration(
                                                color: MkTokens.of(context)
                                                    .tone(
                                                      context,
                                                      balance > 0
                                                          ? MkTone.danger
                                                          : balance < 0
                                                          ? MkTone.info
                                                          : MkTone.success,
                                                    )
                                                    .background,
                                                borderRadius:
                                                    BorderRadius.circular(
                                                      MkRadius.small,
                                                    ),
                                              ),
                                              child: _amount(
                                                context,
                                                c.balanceLabel(balance),
                                                c.money(balance.abs()),
                                              ),
                                            ),
                                          )
                                        : null,
                                  ),
                                  if (!editing)
                                    _balanceRow(
                                      context,
                                      c,
                                      balance,
                                      label: 'Outstanding balance',
                                    ),
                                ],
                              ),
                            ),
                            if (!editing) ...[
                              MkLabel(
                                'Payment direction',
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                              IntrinsicHeight(
                                child: Row(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Expanded(
                                      child: directionChoice(
                                        directions.keys.first,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: directionChoice(
                                        directions.keys.last,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                        secondary: MkStack(
                          children: [
                            paymentFields(
                              MkStack(
                                children: [
                                  if (editing) ...[
                                    MkStack(
                                      gap: MkSpace.xs,
                                      children: [
                                        _fieldLabel(context, 'Date'),
                                        InputDecorator(
                                          decoration: const InputDecoration(
                                            enabled: false,
                                          ),
                                          child: MkLabel(
                                            _displayDate(
                                              movement['created_at'],
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    MkSelect<String>(
                                      label: 'Direction',
                                      value: direction,
                                      options: directions,
                                      translateOptions: true,
                                      onChanged: saving
                                          ? null
                                          : (v) =>
                                                setState(() => direction = v!),
                                    ),
                                  ],
                                  field('amount'),
                                  MkSelect<String>(
                                    label: 'Payment method',
                                    value: method,
                                    options: {
                                      for (final m in {...c.methods, method})
                                        m: context.paymentLabel(m),
                                    },
                                    onChanged: saving
                                        ? null
                                        : (v) => setState(() => method = v!),
                                  ),
                                  field('note'),
                                ],
                              ),
                            ),
                            if (editing && !c.supplier)
                              MkPanel(
                                title: 'Record information',
                                child: MkStack(
                                  children: [
                                    MkKeyValue(
                                      'Reference',
                                      '#${widget.paymentId}',
                                    ),
                                    MkKeyValue(
                                      'Created on',
                                      movement['created_at'] ?? '—',
                                    ),
                                    if (movement['created_by_name'] != null)
                                      MkKeyValue(
                                        'Created by',
                                        movement['created_by_name'],
                                      ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ] else if (c.supplier)
                      _SupplierFields(
                        fields: fields,
                        errors: errors,
                        saving: saving,
                      )
                    else ...[
                      MkResponsiveColumns.form(
                        primary: MkPanel(
                          title: editing
                              ? 'Customer information'
                              : 'Contact information',
                          child: MkStack(
                            children: [
                              field('name'),
                              field('phone'),
                              field('email'),
                            ],
                          ),
                        ),
                        secondary: MkPanel(
                          title: editing ? 'Address' : 'Additional details',
                          child: MkStack(
                            children: [
                              field('address'),
                              if (!editing) field('note'),
                            ],
                          ),
                        ),
                      ),
                      if (editing)
                        MkPanel(
                          title: 'Additional information',
                          child: field('note'),
                        ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
        MkFormActions(
          secondary: MkButton(
            label: 'Cancel',
            variant: MkButtonVariant.cancel,
            onPressed: saving
                ? null
                : () async {
                    if (await session!.leave() && context.mounted) {
                      context.pop();
                    }
                  },
          ),
          primary: MkButton(
            label: editing
                ? 'Save changes'
                : payment
                ? 'Record payment'
                : 'Save ${c.kind}',
            busy: saving,
            onPressed: saving || uncertain ? null : save,
          ),
        ),
      ],
    );
  }
}

const _supplierLabels = {
  'name': 'Supplier name',
  'phone': 'Phone',
  'contact_person': 'Contact person (optional)',
  'address': 'Address (optional)',
  'note': 'Note (optional)',
};

class _SupplierFields extends StatelessWidget {
  const _SupplierFields({
    required this.fields,
    required this.errors,
    required this.saving,
  });
  final Map<String, TextEditingController> fields;
  final Map<String, String> errors;
  final bool saving;

  Widget field(String key) => MkTextField(
    key: ValueKey('contact-$key'),
    label: _supplierLabels[key]!,
    stackedLabel: true,
    controller: fields[key],
    textInputAction: key == 'note' || key == 'address'
        ? null
        : TextInputAction.next,
    enabled: !saving,
    required: key == 'name',
    error: errors[key],
    keyboardType: key == 'phone' ? TextInputType.phone : null,
    maxLines: key == 'address' || key == 'note' ? 3 : 1,
    hint: switch (key) {
      'name' => 'e.g. Golden Rice Co., Ltd.',
      'phone' => 'e.g. 09 123 4567',
      'contact_person' => 'e.g. Mr. Aung Kyaw',
      'address' => 'Supplier address',
      _ => 'Payment terms, delivery days or other notes',
    },
  );

  @override
  Widget build(BuildContext context) => MkResponsiveColumns.form(
    primary: MkPanel(
      title: 'Supplier details',
      child: MkStack(
        children: [field('name'), field('phone'), field('contact_person')],
      ),
    ),
    secondary: MkPanel(
      title: 'Additional details',
      child: MkStack(children: [field('address'), field('note')]),
    ),
  );
}
