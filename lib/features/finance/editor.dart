part of '../transactions/transactions.dart';

Future<bool> _financeDelete(
  BuildContext context,
  FinanceController c,
  FinanceView v,
  TransactionRow row,
) async {
  if (!await showMkConfirmation(
        context,
        title: 'Delete ${v.noun}?',
        message: v.payment
            ? 'Remove ${c.money(row['amount'])} and recalculate the account balance?'
            : 'Permanently remove ${row['title']} from history and reports?',
        confirmLabel: 'Delete',
        danger: true,
      ) ||
      !context.mounted) {
    return false;
  }
  try {
    final ok = await c.save(context, v, row['id'], {}, delete: true);
    if (ok && context.mounted) {
      showMkSnackBar(
        context,
        v.payment ? 'Payment deleted.' : 'Expense deleted.',
        tone: MkTone.success,
      );
    }
    return ok;
  } catch (e) {
    if (context.mounted) {
      showMkSnackBar(context, e.toString(), tone: MkTone.danger);
    }
    return false;
  }
}

class FinanceEditor extends StatefulWidget {
  final FinanceController c;
  final FinanceView v;
  final int? id;
  const FinanceEditor(this.c, this.v, this.id, {super.key});
  @override
  State<FinanceEditor> createState() => _FinanceEditorState();
}

class _FinanceEditorState extends State<FinanceEditor> {
  FinanceController get c => widget.c;
  FinanceView get v => widget.v;
  int? get id => widget.id;
  final fields = {
    for (final k in ['title', 'category', 'amount', 'note'])
      k: TextEditingController(),
  };
  FormSession? session;
  String? operationId;
  final errors = <String, String>{};
  final scroll = ScrollController();
  String date = _date(DateTime.now()), method = 'Cash', direction = '';
  String? failure, error;
  bool loading = false, busy = false, uncertain = false;
  TransactionRow row = {};
  bool get allowed => c.allowed(v, id == null ? 'create' : 'update');
  @override
  void initState() {
    super.initState();
    if (allowed) load();
  }

  Future<void> load() async {
    setState(() {
      failure = null;
      loading = true;
    });
    try {
      await c.configure(v);
      if (!mounted) return;
      if (id != null) {
        row = await c.read(v, '/${v.path}/$id') as TransactionRow;
        if (!mounted) return;
        if (row['id'] != id) throw const ApiException('Invalid record.');
        for (final f in fields.entries) {
          f.value.text = (row[f.key] ?? '').toString();
        }
        date = _day(row['expense_date']);
        direction = row['direction'] ?? '';
        if (c.allowed(v, 'delete')) {
          c.deleteActions[(v, id!)] = remove;
          c.changed();
        }
      }
      method = row['payment_method'] ?? c.methods.first;
    } catch (e) {
      failure = e.toString();
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  void dispose() {
    session?.dispose();
    if (id != null && c.deleteActions[(v, id!)] == remove) {
      c.deleteActions.remove((v, id!));
    }
    for (final f in fields.values) {
      f.dispose();
    }
    scroll.dispose();
    super.dispose();
  }

  Future<void> remove() async {
    if (busy || !mounted) return;
    if (await _financeDelete(context, c, v, row) &&
        mounted &&
        ModalRoute.of(context)!.isCurrent) {
      context.pop();
    }
  }

  Future<void> choose() async {
    final next = await showMkSheet<TransactionRow>(
      context,
      title: 'Choose ${v.party}',
      layout: MkSheetLayout.picker,
      child: _PaymentPicker(c, v),
    );
    if (mounted && next != null) {
      setState(() {
        row = {
          ...row,
          '${v.party}_id': next['id'],
          '${v.party}_name': next['name'],
          'balance': next['balance'],
        };
      });
    }
  }

  Future<void> save() async {
    if (busy || uncertain) return;
    FocusScope.of(context).unfocus();
    String text(String key) => fields[key]!.text.trim();
    final amount = int.tryParse(text('amount'));
    errors.clear();
    error = null;
    if (amount == null || amount < 1) {
      errors['amount'] = 'Enter a positive whole amount.';
    }
    if (!v.payment) {
      if (text('title').isEmpty) errors['title'] = 'Enter a title.';
      if (date.isEmpty) error = 'Choose an expense date.';
    } else if (row['${v.party}_id'] == null ||
        !_directions(v).containsKey(direction)) {
      error = 'Choose the account and payment direction.';
    }
    setState(() => busy = errors.isEmpty && error == null);
    if (!busy) {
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
      final ok = await c.save(context, v, id, {
        'operation_uuid': operationId,
        'amount': amount,
        'payment_method': method,
        'note': text('note'),
        if (v.payment) ...{
          '${v.party}_id': row['${v.party}_id'],
          'direction': direction,
        } else ...{
          'title': text('title'),
          'category': text('category'),
          'expense_date': date,
        },
      });
      if (ok && mounted && ModalRoute.of(context)!.isCurrent) {
        context.pop();
        showMkSnackBar(
          context,
          v.payment ? 'Payment updated.' : 'Expense saved.',
          tone: MkTone.success,
        );
      }
    } catch (e) {
      if (!mounted) return;
      final validation = e is ApiException ? (e.payload?['errors']) : null;
      if (validation is Map) {
        for (final k in fields.keys) {
          if (validation[k] is List) errors[k] = validation[k].first.toString();
        }
      }
      uncertain =
          (e is! ApiException ||
          e.status == null ||
          e.status! >= 500 ||
          e.payload?['code'] == 'operation_exists');
      error = uncertain
          ? 'Save unconfirmed. Check history before retrying.'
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
      if (mounted) setState(() => busy = false);
    }
  }

  Widget field(String key, String label) => MkTextField(
    key: ValueKey('finance-$key'),
    label: label,
    controller: fields[key],
    textInputAction: key == 'note' || key == 'address'
        ? null
        : TextInputAction.next,
    stackedLabel: true,
    enabled: !busy,
    error: errors[key],
    maxLines: key == 'note' ? 3 : 1,
    hint: switch (key) {
      'title' => 'e.g. Delivery fuel',
      'category' => 'e.g. Transport',
      'amount' when !v.payment => 'Enter amount',
      'note' => 'Optional reference or note',
      _ => null,
    },
    keyboardType: key == 'amount' ? TextInputType.number : null,
  );
  @override
  Widget build(BuildContext context) {
    if (!allowed) {
      return const MkNotice(message: 'Permission denied.', tone: MkTone.danger);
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
    final account = (row['${v.party}_name'] ?? 'Account').toString(),
        balance = saleNumber(row['balance']);
    final inputs = MkStack(
      children: [
        if (v.payment) ...[
          MkLabel(
            'Payment direction',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          _financeTabs(
            context,
            {for (final e in _directions(v).entries) e.value: e.key},
            direction,
            (d) => setState(() => direction = d),
          ),
        ],
        field('amount', 'Amount (${c.inventory.sell.currency})'),
        MkSelect<String>(
          label: 'Payment method',
          stackedLabel: !v.payment,
          value: method,
          options: {
            for (final m in {...c.methods, method}) m: context.paymentLabel(m),
          },
          onChanged: busy ? null : (m) => setState(() => method = m!),
        ),
        field('note', 'Note (optional)'),
        if (v.payment)
          MkNotice(
            message:
                "${_directions(v)[direction]}\nThe ${v.party} balance will be recalculated when saved.",
          ),
      ],
    );
    session ??= FormSession(
      context,
      c.workspace.formExits,
      () => {
        for (final e in fields.entries) e.key: e.value.text,
        'date': date,
        'method': method,
        'direction': direction,
        'row': row,
      },
      () => busy,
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
                        c.refreshRelated(v);
                        if (v.payment) {
                          c.contacts['${v.party}s']?.onRelatedChange();
                        }
                        context.pop();
                      }),
                    MkResponsiveColumns.form(
                      primary: v.payment
                          ? MkPanel(
                              child: MkStack(
                                gap: MkSpace.labelGap,
                                children: [
                                  _identity(
                                    context,
                                    account,
                                    leading: _avatar(context, account),
                                    lines: [
                                      v == FinanceView.suppliers
                                          ? 'Supplier'
                                          : 'Customer',
                                    ],
                                    trailing: Flexible(
                                      child: _amount(
                                        context,
                                        'Current balance',
                                        c.money(balance.abs()),
                                        due: balance != 0,
                                        hint: c.contacts['${v.party}s']!
                                            .balanceLabel(balance),
                                      ),
                                    ),
                                  ),
                                  Align(
                                    alignment: Alignment.centerLeft,
                                    child: MkButton(
                                      label: 'Change account',
                                      variant: MkButtonVariant.ghost,
                                      onPressed: busy ? null : choose,
                                    ),
                                  ),
                                ],
                              ),
                            )
                          : MkPanel(
                              title: 'Expense details',
                              child: MkStack(
                                children: [
                                  _DateField(
                                    'Date',
                                    date,
                                    (value) => setState(() => date = value),
                                    compact: true,
                                  ),
                                  field('title', 'Title'),
                                  field('category', 'Category (optional)'),
                                ],
                              ),
                            ),
                      secondary: MkPanel(
                        title: v.payment ? null : 'Payment',
                        child: inputs,
                      ),
                    ),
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
            onPressed: busy
                ? null
                : () async {
                    if (await session!.leave() && context.mounted) {
                      context.pop();
                    }
                  },
          ),
          primary: MkButton(
            label: id == null ? 'Save expense' : 'Save changes',
            busy: busy,
            onPressed: busy || uncertain ? null : save,
          ),
        ),
      ],
    );
  }
}

class _PaymentPicker extends StatefulWidget {
  final FinanceController c;
  final FinanceView v;
  const _PaymentPicker(this.c, this.v);
  @override
  State<_PaymentPicker> createState() => _PaymentPickerState();
}

class _PaymentPickerState extends State<_PaymentPicker> {
  late final list = PagedController(
    fetch: (q) => widget.c.read(
      widget.v,
      '/${widget.v.party}s?${Uri(queryParameters: q).query}',
    ),
  );
  final search = TextEditingController(), scroll = ScrollController();
  Timer? timer;
  @override
  void initState() {
    super.initState();
    list.reload();
    scroll.addListener(() {
      if (scroll.position.extentAfter < 250 && list.error == null) {
        list.loadMore();
      }
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    search.dispose();
    scroll.dispose();
    list.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: list,
    builder: (_, _) => MkSearchList.builder(
      search: MkSearchField(
        label: 'Search name or phone',
        controller: search,
        onChanged: (value) {
          timer?.cancel();
          timer = Timer(
            const Duration(milliseconds: 300),
            () => list.reload(parameters: {'q': value.trim()}),
          );
        },
      ),
      localShortcut: true,
      controller: scroll,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      itemCount: list.items.length + 1,
      itemBuilder: (_, i) {
        if (i == list.items.length) {
          final noun = '${widget.v.party}s';
          return InventoryListFooter(
            list: list,
            empty: (list.query['q'] ?? '').isNotEmpty
                ? MkEmptyState.filtered(
                    title: 'No matching $noun',
                    icon: MkIcons.customers,
                    clearLabel: 'Clear search',
                    message: 'Try a different name or phone number.',
                    onClear: () {
                      timer?.cancel();
                      search.clear();
                      list.reload(parameters: {});
                    },
                  )
                : MkEmptyState(
                    title: 'No $noun yet',
                    message: 'Available $noun will appear here.',
                    icon: MkIcons.customers,
                  ),
          );
        }
        final r = list.items[i];
        return MkSheetAction<TransactionRow>(
          value: r,
          label: r['name'],
          literal: true,
          subtitle: r['phone'],
          icon: MkIcons.customer,
        );
      },
    ),
  );
}
