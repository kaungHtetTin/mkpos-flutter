part of 'assistant.dart';

class AssistantPurchaseDraft {
  final String id;
  const AssistantPurchaseDraft(this.id);
}

String _label(Object? key) {
  final s = (key ?? '').toString().replaceAll('_', ' ');
  return s.isEmpty ? '' : s[0].toUpperCase() + s.substring(1);
}

String _value(dynamic value, [String? key]) {
  if (value == null || value == '') return '—';
  if (key == 'is_manual') {
    return [true, 1, '1'].contains(value) ? 'Manual' : 'Automatic';
  }
  if (value is List) return value.map((v) => _value(v)).join('\n');
  if (value is Map) {
    return value.entries
        .map((e) => '${_label(e.key)}: ${_value(e.value, e.key)}')
        .join('\n');
  }
  return value.toString();
}

class AssistantReview extends StatefulWidget {
  final AssistantController c;
  final String kind, id;
  const AssistantReview(this.c, this.kind, this.id, {super.key});
  @override
  State<AssistantReview> createState() => _AssistantReviewState();
}

class _AssistantReviewState extends State<AssistantReview> {
  AssistantController get c => widget.c;
  bool get action => widget.kind == 'actions';
  bool get report => widget.kind == 'error-report-requests';
  late final identity = c.w.identity;
  late final conversation = c.id;
  late String id = widget.id;
  String get base => report
      ? '/ai-assistant/error-report-requests/$id'
      : '$conversations/$conversation/${widget.kind}/$id';
  bool get current =>
      mounted &&
      (action || report) &&
      c.owner &&
      identity == c.w.identity &&
      conversation == c.id;
  AiRow row = {}, values = {};
  final pin = TextEditingController(), contact = TextEditingController();
  final editors = <String, TextEditingController>{};
  bool busy = false, consent = false, payment = false, goods = false;
  String? error, channel;
  bool uncertain = false;
  Timer? expiry;
  bool get expired =>
      !(DateTime.tryParse('${row['expires_at']}')?.isAfter(DateTime.now()) ??
          false);
  AiRow get preview => row['preview'] ?? {};
  List<AiRow> get items => rows(preview['items']);
  AiRow get settings =>
      row['operation'] == 'manage_app_settings' &&
          items.isNotEmpty &&
          items.first['editable'] == true
      ? items.first
      : {};
  bool get dirty => values.entries.any(
    (e) =>
        '${e.value}' !=
        '${(action ? (settings['after'] ?? {})[e.key] : row[e.key]) ?? ''}',
  );
  bool get verified =>
      !busy &&
      !uncertain &&
      !dirty &&
      !expired &&
      row['preview_hash'] != null &&
      action &&
      row['status'] == 'pending' &&
      items.isNotEmpty &&
      items.length == preview['total'] &&
      preview['has_more'] == false &&
      (row['requires_pin'] != true || pin.text.isNotEmpty) &&
      (row['requires_payment_verification'] != true || payment) &&
      (row['requires_goods_verification'] != true || goods);
  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    expiry?.cancel();
    for (final editor in [pin, contact, ...editors.values]) {
      editor.dispose();
    }
    super.dispose();
  }

  void _accept(AiRow next) {
    row = next;
    consent = payment = goods = uncertain = false;
    pin.clear();
    values = {};
    for (final field in rows(settings['fields'])) {
      final key = field['key'];
      (editors[key] ??= TextEditingController()).text =
          (settings['after']?[key] ?? '').toString();
    }
    expiry?.cancel();
    final end = DateTime.tryParse('${row['expires_at']}');
    if (end != null && end.isAfter(DateTime.now())) {
      expiry = Timer(end.difference(DateTime.now()), () {
        if (mounted) setState(() => consent = false);
      });
    }
  }

  Future<void> load({bool more = false}) async {
    if (busy) return;
    if (!current || !report && !validUuid.hasMatch(conversation ?? '')) {
      setState(() => error = 'Open the conversation to review this request.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await c.get(
        action
            ? '$base?limit=100&offset=${more ? preview['next_offset'] : 0}'
            : base,
      );
      if (!current) return;
      if (more) {
        if (result['preview_hash'] != row['preview_hash'] ||
            result['preview']['offset'] != items.length) {
          await _reloadChanged();
          return;
        }
        result['preview']['items'] = [
          ...items,
          ...rows(result['preview']['items']),
        ];
      }
      if (action && uncertain && result['status'] == 'completed') {
        c.onApplied(result['result'] ?? {});
      }
      if (!report) {
        c.updateReview(widget.kind, id, result);
      }
      _accept(result);
    } catch (e) {
      if (current) error = e.toString();
    } finally {
      if (current) setState(() => busy = false);
    }
  }

  Future<void> _reloadChanged() async {
    final fresh = await c.get('$base?limit=100&offset=0');
    if (!current) return;
    _accept(fresh);
    error = 'The preview changed. Review it again.';
  }

  Future<void> post(String command, AiRow body) async {
    if (busy || !current) return;
    if (!report &&
        ['confirm', 'submit'].contains(command) &&
        (!verified || !consent)) {
      return;
    }
    setState(() {
      busy = true;
      error = null;
      consent = false;
      pin.clear();
    });
    try {
      final result = await c.api.request(
        '$base/$command',
        method: 'POST',
        body: body,
        requestTimeout: const Duration(seconds: 190),
      ) as AiRow;
      if (identity != c.w.identity || !c.owner || conversation != c.id) return;
      if (result['status'] == 'completed' && action) {
        c.onApplied(result['result'] ?? {});
      }
      c.updateReview(widget.kind, id, result);
      if (!current) return;
      if (report) {
        _accept({
          ...row,
          'report_id': result['id'],
          'reference': result['reference'],
        });
      } else {
        if (command == 'revise') id = result['id'];
        _accept(result);
      }
    } catch (e) {
      if (!current) return;
      error = e.toString();
      uncertain =
          e is! ApiException ||
          e.status == null ||
          e.status! >= 500 ||
          e.status == 409;
    } finally {
      if (current) setState(() => busy = false);
    }
  }

  void edit(String key, String value) => setState(() {
    values[key] = value;
    consent = false;
  });
  Widget check(
    String text,
    bool selected,
    ValueChanged<bool> onChanged, {
    bool enabled = true,
  }) => CheckboxListTile(
    contentPadding: EdgeInsets.zero,
    dense: true,
    controlAffinity: ListTileControlAffinity.leading,
    title: MkLabel(text),
    value: selected,
    onChanged: busy || !enabled
        ? null
        : (v) => setState(() => onChanged(v == true)),
  );
  Widget pair(String label, String value) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        flex: 2,
        child: MkLabel(
          label,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontSize: 12,
          ),
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        flex: 3,
        child: Text(value, style: const TextStyle(fontWeight: FontWeight.w500)),
      ),
    ],
  );
  Widget record(AiRow item) {
    final AiRow before = item['before'] ?? {}, after = item['after'] ?? {};
    final suffix = item['record_id'] != null
        ? ' · #${item['record_id']}'
        : item['row_number'] != null
        ? ' · Row ${item['row_number']}'
        : '';
    return MkPanel(
      child: MkStack(
        gap: MkSpace.fieldGap,
        children: [
          Text(
            '${item['name'] ?? 'Record'}$suffix',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          if (item['notice'] != null) Text(item['notice']),
          for (final key in {...before.keys, ...after.keys})
            if (key != 'items')
              pair(
                _label(key),
                '${before.containsKey(key) ? '${_value(before[key], key)} → ' : ''}${after.containsKey(key)
                    ? _value(after[key], key)
                    : after['deleted'] == true
                    ? 'Removed'
                    : 'Unchanged'}',
              ),
          for (final (title, lines) in [
            ('Current line items', before['items']),
            ('Proposed line items', after['items']),
          ])
            if (lines is List && lines.isNotEmpty) ...[
              MkLabel(
                title,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              for (final line in lines) Text(_value(line)),
            ],
        ],
      ),
    );
  }

  Widget settingsField(AiRow field) {
    final String key = field['key'], label = field['label'];
    if (field['type'] == 'select') {
      return MkSelect<String>(
        stackedLabel: true,
        label: label,
        value: '${values[key] ?? settings['after'][key]}',
        options: {
          for (final opt in field['options'])
            '$opt': switch ('$opt') {
              '1' => 'Yes',
              '0' => 'No',
              _ => '$opt',
            },
        },
        onChanged: busy ? null : (v) => edit(key, v ?? ''),
      );
    }
    return MkTextField(
      stackedLabel: true,
      label: label,
      enabled: !busy,
      controller: editors[key],
      keyboardType: field['type'] == 'number' ? TextInputType.number : null,
      inputFormatters: [
        if (field['maxLength'] is int)
          LengthLimitingTextInputFormatter(field['maxLength']),
      ],
      maxLines: field['type'] == 'textarea' ? 3 : 1,
      onChanged: (v) => edit(key, v),
    );
  }

  List<Widget> business() {
    final pending = row['status'] == 'pending',
        draft = row['result']?['purchase_draft_id'];
    return [
      MkLabel(
        titles[row['operation']] ?? _label(row['operation']),
        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
      ),
      if (row['import_summary'] != null) Text(_value(row['import_summary'])),
      if (row['currency'] != null)
        Text(
          [
            row['currency'],
            row['business_timezone'],
          ].whereType<String>().join(' · '),
        ),
      if (settings.isNotEmpty && pending)
        MkPanel(
          child: MkStack(
            children: [
              MkAdaptiveGrid(
                minItemWidth: 300,
                children: [
                  for (final field in rows(settings['fields']))
                    settingsField(field),
                ],
              ),
              MkButton(
                label: 'Refresh review',
                onPressed: busy || !dirty || uncertain
                    ? null
                    : () => post('revise', {
                        'preview_hash': row['preview_hash'],
                        'values': {...settings['after'], ...values},
                      }),
              ),
              if (dirty)
                const MkLabel(
                  'Unsaved edits. Refresh review to validate these values.',
                ),
            ],
          ),
        ),
      for (final item in items) record(item),
      if (preview['has_more'] == true)
        MkButton(
          label: 'Load more changes (${items.length} of ${preview['total']})',
          variant: MkButtonVariant.secondary,
          onPressed: busy ? null : () => load(more: true),
        ),
      if (pending) ...[
        MkLabel(
          expired
              ? 'Proposal expired. Ask for a new proposal.'
              : 'Expires ${_date(row['expires_at'])}. If the records change, prepare a new proposal.',
        ),
        if (row['requires_pin'] == true)
          MkTextField(
            label: 'Admin PIN',
            controller: pin,
            obscureText: true,
            enabled: !busy,
            stackedLabel: true,
            autocorrect: false,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(64),
            ],
            help: 'Enter your PIN only here. It is never sent to the AI or saved in chat.',
            onChanged: (_) => setState(() => consent = false),
          ),
        if (row['requires_payment_verification'] == true)
          check(
            'I verified the actual payment or refund. A screenshot alone does not confirm funds.',
            payment,
            (v) {
              payment = v;
              consent = false;
            },
          ),
        if (row['requires_goods_verification'] == true)
          check('I confirmed the goods have physically returned.', goods, (v) {
            goods = v;
            consent = false;
          }),
        check(
          'I reviewed ${preview['total'] == 1 ? 'this change' : 'all ${preview['total']} changes'} and want to save ${preview['total'] == 1 ? 'it' : 'them'}.',
          consent,
          (v) => consent = v,
          enabled: verified,
        ),
      ],
      if (row['status'] == 'completed')
        MkNotice(
          tone: MkTone.success,
          message: draft != null
              ? 'Purchase draft saved. Stock and payments are unchanged.'
              : 'Changes saved.${row['result']?['record_id'] == null ? '' : ' Record #${row['result']['record_id']}.'}',
        ),
      if (draft is String &&
          validUuid.hasMatch(draft) &&
          c.w.allowed('/purchases/new') &&
          c.can('purchases.create'))
        MkButton(
          label: 'Open purchase draft',
          onPressed: () => context.go(
            '/purchases/new',
            extra: AssistantPurchaseDraft(draft),
          ),
        ),
    ];
  }

  bool get terminal =>
      report ? row['report_id'] != null : row['status'] != 'pending';
  List<Widget> support() => [
    MkPanel(
      child: MkStack(
        children: [
          Text(
            row['title'] ?? '',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          Text(row['description'] ?? ''),
        ],
      ),
    ),
    if (terminal)
      MkNotice(
        message:
            "${row['reference']} · Report submitted. Awaiting admin review.",
        tone: MkTone.success,
      )
    else ...[
      const MkLabel(
        'Choose how support can reach you. You can also submit without contact details.',
      ),
      MkSelect<String>(
        stackedLabel: true,
        label: 'Contact channel',
        value: channel,
        options: const {
          'facebook': 'Facebook',
          'telegram': 'Telegram',
          'viber': 'Viber',
          'phone': 'Phone',
          'skip': 'Submit without contact details',
        },
        onChanged: busy
            ? null
            : (v) => setState(() {
                channel = v;
                contact.clear();
              }),
      ),
      if (channel != null && channel != 'skip')
        MkTextField(
          label: switch (channel) {
            'facebook' => 'Facebook / Messenger link',
            'telegram' => 'Telegram username, link or phone',
            _ => 'Phone number',
          },
          stackedLabel: true,
          enabled: !busy,
          controller: contact,
          onChanged: (_) => setState(() {}),
        ),
    ],
  ];
  void submit() {
    if (report) {
      final skip = channel == 'skip';
      post('submit', {
        'contact_choice': skip ? 'skip' : 'provided',
        'contact_channel': skip ? null : channel,
        'contact_value': skip ? null : contact.text.trim(),
      });
    } else if (action) {
      post('confirm', {
        'preview_hash': row['preview_hash'],
        'reviewed_count': preview['total'],
        if (row['requires_pin'] == true) 'admin_pin': pin.text,
        if (row['requires_payment_verification'] == true)
          'verified_payment': payment,
        if (row['requires_goods_verification'] == true)
          'verified_goods_return': goods,
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final allowed =
        !uncertain &&
        !busy &&
        (report
            ? channel != null &&
                  (channel == 'skip' || contact.text.trim().isNotEmpty)
            : verified && consent);
    return Column(
      children: [
        Expanded(
          child: MkPageBody(
            refreshApp: c.w.refresh,
            onRefresh: load,
            child: MkStack(
              children: [
                if (row.isEmpty && busy) const MkLoadingState(),
                if (row.isNotEmpty) ...[
                  if (!report)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: MkBadge(_label(row['status'])),
                    ),
                  ...report ? support() : business(),
                ],
                if (error != null) ...[
                  MkNotice(message: error!, tone: MkTone.danger),
                  MkButton(
                    label: 'Check status',
                    variant: MkButtonVariant.secondary,
                    onPressed: busy ? null : load,
                  ),
                ],
              ],
            ),
          ),
        ),
        if (row.isNotEmpty)
          MkFormActions(
            primary: terminal
                ? MkButton(
                    label: 'Done',
                    onPressed: busy ? null : () => context.pop(),
                  )
                : MkButton(
                    label: report ? 'Submit report' : 'Confirm changes',
                    busy: busy,
                    onPressed: allowed ? submit : null,
                  ),
            secondary: terminal
                ? null
                : MkButton(
                    label: report ? 'Cancel' : 'Cancel proposal',
                    variant: MkButtonVariant.cancel,
                    onPressed: busy || uncertain
                        ? null
                        : () => report ? context.pop() : post('cancel', {}),
                  ),
          ),
      ],
    );
  }
}
