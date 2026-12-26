part of 'admin.dart';

String _money(Map row) => saleMoney(
  saleNumber(row['amount'] ?? row['price']),
  row['currency'] ?? 'MMK',
);
String _billNumber(Map r) => "BILL-${r['id'].toString().padLeft(5, '0')}";
String _activity(Map r) =>
    r['type'] == 'renewal' ? 'Renewal' : 'New assignment';
String _dateLabel(BuildContext context, Object? raw) {
  final d = DateTime.tryParse(raw?.toString() ?? '');
  return d == null
      ? 'No end date'
      : MaterialLocalizations.of(context).formatShortDate(d.toLocal());
}

class BillingData extends ChangeNotifier {
  BillingData(this.c);
  final AdminController c;
  late final history = PagedController(
    fetch: (q) => c.read(
      '/subscription/billing-history?${Uri(queryParameters: q).query}',
      billing: true,
    ),
  );
  AdminRow? status;
  AdminRow? get pending => status?['pending_request'];
  List<AdminRow> plans = [], methods = [];
  int? planId, methodId;
  bool closed = false, loading = false, saving = false;
  String? error;

  AdminRow? plan(int? id) => plans.where((e) => e['id'] == id).firstOrNull;
  AdminRow? get method => methods.where((e) => e['id'] == methodId).firstOrNull;
  bool waiting(int? id) => id != null && pending?['subscription_plan_id'] == id;
  void change() {
    if (!closed) notifyListeners();
  }

  Future<void> load({bool refresh = false}) async {
    if (loading || saving || closed) return;
    loading = true;
    error = null;
    change();

    try {
      if (refresh) await c.w.refresh();
      if (closed) return;
      final result = await Future.wait([
        for (final suffix in ['', '/plans', '/payment-methods'])
          c.read('/subscription$suffix', billing: true),
        history.refreshLoaded().then((_) => <String, dynamic>{}),
      ]);
      if (closed) return;
      status = result.first;
      plans = _rows(result[1]['items']);
      methods = _rows(result[2]['items']);
      if (plan(planId) == null) {
        planId =
            plan(status?['subscription']?['subscription_plan_id'])?['id'] ??
            plans.firstOrNull?['id'];
      }
      if (method == null) methodId = methods.firstOrNull?['id'];
    } catch (e) {
      if (!closed) error = _error(e);
    } finally {
      if (!closed) {
        loading = false;
        change();
      }
    }
  }

  @override
  void dispose() {
    closed = true;
    history.dispose();
    super.dispose();
  }
}

class BillingScreen extends StatefulWidget {
  const BillingScreen(this.data, {super.key, this.planId});
  final BillingData data;
  final int? planId;
  @override
  State<BillingScreen> createState() => _BillingScreenState();
}

class _BillingScreenState extends State<BillingScreen> {
  BillingData get b => widget.data;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && b.status == null && !b.loading) b.load();
    });
  }

  void history() => showMkSheet<void>(
    context,
    title: 'Billing history',
    layout: MkSheetLayout.picker,
    child: _PagedRows(
      b.history,
      (r) => MkPanel(
        child: Row(
          children: [
            Expanded(
              child: MkStack(
                gap: MkSpace.labelGap,
                children: [
                  _small(context, _dateLabel(context, r['paid_at'])),
                  Text(
                    r['plan_name'],
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  _small(
                    context,
                    "${_activity(r)} · ${r['duration_days']} days",
                  ),
                ],
              ),
            ),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  _name(context, _money(r)),
                  _small(context, _billNumber(r)),
                ],
              ),
            ),
          ],
        ),
      ),
      empty: const MkEmptyState(
        title: 'No payments yet',
        message: 'Subscription payments will appear here.',
        icon: MkIcons.sales,
      ),
      refresh: b.history.refreshLoaded,
    ),
  );
  void help() => showMkSheet<void>(
    context,
    title: 'Need billing help?',
    child: _Support(b.c),
  );
  Widget link(
    IconData icon,
    String title,
    String detail,
    VoidCallback action, {
    String? extra,
  }) => Card(
    child: InkWell(
      onTap: action,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            _mark(context, icon),
            const SizedBox(width: 10),
            Expanded(
              child: MkStack(
                gap: MkSpace.labelGap,
                children: [
                  if (icon == MkIcons.sales) ...[
                    _small(context, title),
                    MkLabel(
                      detail,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ] else ...[
                    _name(context, title),
                    _small(context, detail),
                  ],
                  if (extra != null) _small(context, extra),
                ],
              ),
            ),
            const MkIcon(MkIcons.chevronRight),
          ],
        ),
      ),
    ),
  );
  Widget overview() {
    final status = b.status!,
        current = status['subscription'] as Map? ?? {},
        pending = b.pending,
        latest = b.history.items.firstOrNull;
    final state = status['reason'] == 'cancelled'
        ? 'Suspended'
        : status['is_valid'] == true
        ? 'Active'
        : 'Expired';
    final features = b.plan(b.planId)?['features'];
    final theme = Theme.of(context);
    return MkSectionGrid(
      minWidth: 380,
      children: [
        Card(
          color: theme.colorScheme.primaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  backgroundColor: theme.colorScheme.primary,
                  child: MkIcon(
                    MkIcons.medal,
                    color: theme.colorScheme.onPrimary,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: MkStack(
                    gap: MkSpace.labelGap,
                    children: [
                      _small(context, 'Current plan'),
                      Wrap(
                        spacing: 8,
                        children: [
                          MkLabel(
                            status['access_type'] == 'trial'
                                ? 'Free trial'
                                : current['plan_name'] ?? 'No active package',
                            literal:
                                status['access_type'] != 'trial' &&
                                current['plan_name'] != null,
                            style: theme.textTheme.titleLarge,
                          ),
                          MkBadge(state, tone: mkStatusTone(state)),
                        ],
                      ),
                      _small(
                        context,
                        current['ends_at'] == null
                            ? 'No end date'
                            : "Valid through ${_dateLabel(context, current['ends_at'])}",
                      ),
                      if ((current['plan_description'] ?? '') != '')
                        Text(
                          current['plan_description'],
                          style: theme.textTheme.bodySmall,
                        ),
                      if (state == 'Active' && status['days_remaining'] != null)
                        _small(
                          context,
                          "${status['days_remaining']} days remaining",
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        if (state != 'Active' && status['lifecycle_notice']?['message'] != null)
          MkNotice(
            message: status['lifecycle_notice']['message'],
            tone: MkTone.warning,
          ),
        link(
          MkIcons.sales,
          'Latest payment',
          latest == null ? b.history.error ?? 'No payments' : _money(latest),
          history,
          extra: latest == null
              ? null
              : "${_dateLabel(context, latest['paid_at'])} · Paid",
        ),
        if (pending != null)
          link(
            MkIcons.clock,
            'Payment request pending',
            pending['plan_name'] ?? 'View request',
            () => context.push(
              "/billing/request/${pending['subscription_plan_id']}",
            ),
          ),
        MkPanel(
          child: MkStack(
            children: [
              _heading(
                context,
                MkIcons.reports,
                'Available plans',
                'Choose a plan and request payment.',
              ),
              if (b.plans.isEmpty)
                const MkEmptyState(
                  title: 'No plans available',
                  message: 'Check back later for subscription options.',
                  icon: MkIcons.medal,
                ),
              RadioGroup<int>(
                groupValue: b.planId,
                onChanged: (id) {
                  b.planId = id;
                  b.change();
                },
                child: MkStack(
                  children: [
                    for (final plan in b.plans)
                      _planRow(
                        context,
                        plan,
                        selected: b.planId == plan['id'],
                        choose: () {
                          b.planId = plan['id'];
                          b.change();
                        },
                      ),
                  ],
                ),
              ),
              if (features is List && features.isNotEmpty) ...[
                _name(context, 'Plan features'),
                for (final feature in features) _small(context, '• $feature'),
              ],
              MkButton(
                label: b.waiting(b.planId)
                    ? 'View pending request'
                    : 'Request payment',
                icon: MkIcons.creditCard,
                onPressed: b.planId == null
                    ? null
                    : () => context.push('/billing/request/${b.planId}'),
              ),
            ],
          ),
        ),
        _bankPanel(context, b),
        link(
          MkIcons.history,
          'Billing history',
          'View and download your past payments.',
          history,
        ),
        link(
          MkIcons.headset,
          'Need help?',
          'Contact our support team for billing questions.',
          help,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([b, b.history]),
    builder: (_, _) {
      if (b.status != null && widget.planId != null) {
        return PaymentRequest(b, widget.planId!);
      }
      return MkRefreshIndicator(
        onRefresh: () => b.load(refresh: true),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: MkSpace.pagePadding,
          child: MkStack(
            children: [
              if (b.error != null) ...[
                MkNotice(message: b.error!, tone: MkTone.danger),
                MkButton(label: 'Try again', onPressed: b.load),
              ],
              if (b.status != null)
                overview()
              else if (b.error == null)
                const MkLoadingState(),
            ],
          ),
        ),
      );
    },
  );
}

Widget _heading(
  BuildContext context,
  IconData icon,
  String title,
  String subtitle,
) => Row(
  children: [
    _mark(context, icon),
    const SizedBox(width: 10),
    Expanded(
      child: MkStack(
        gap: MkSpace.labelGap,
        children: [_name(context, title), _small(context, subtitle)],
      ),
    ),
  ],
);
Widget _planRow(
  BuildContext context,
  AdminRow p, {
  bool selected = true,
  VoidCallback? choose,
}) {
  final colors = Theme.of(context).colorScheme;
  return Material(
    color: selected ? colors.primaryContainer : colors.surface,
    shape: RoundedRectangleBorder(
      side: BorderSide(
        color: selected ? colors.primary : colors.outlineVariant,
      ),
      borderRadius: BorderRadius.circular(8),
    ),
    child: InkWell(
      onTap: choose,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
        child: Row(
          children: [
            if (choose != null)
              Radio<int>(value: p['id'])
            else
              _mark(context, MkIcons.medal),
            const SizedBox(width: 4),
            Expanded(
              flex: 3,
              child: MkStack(
                gap: MkSpace.labelGap,
                children: [
                  if (choose == null) _small(context, 'Selected plan'),
                  Text(
                    p['name'],
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  _small(
                    context,
                    p['description'] ?? 'MKPOS business access package.',
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            Flexible(
              flex: 2,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  _name(context, _money(p)),
                  _small(context, "${p['duration_days']} days access"),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

Widget _bankPanel(
  BuildContext context,
  BillingData b, {
  String? price,
}) => MkPanel(
  child: MkStack(
    children: [
      _heading(
        context,
        MkIcons.bank,
        price == null ? 'Payment account' : 'Payment account (Bank transfer)',
        'Transfer to the following account.',
      ),
      if (b.methods.length > 1)
        RadioGroup<int>(
          groupValue: b.methodId,
          onChanged: (id) {
            b.methodId = id;
            b.change();
          },
          child: Wrap(
            children: [
              for (final m in b.methods)
                InkWell(
                  onTap: () {
                    b.methodId = m['id'];
                    b.change();
                  },
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Radio<int>(value: m['id']),
                      Flexible(child: Text(m['bank'])),
                    ],
                  ),
                ),
            ],
          ),
        ),
      if (b.method == null)
        const MkEmptyState(
          title: 'No payment accounts available',
          message: 'Contact support for payment options.',
          icon: MkIcons.bank,
        )
      else ...[
        for (final e in {
          'Bank name': 'bank',
          'Account number': 'account_no',
          'Account name': 'account_name',
        }.entries)
          Row(
            children: [
              Expanded(child: _small(context, e.key)),
              Expanded(flex: 2, child: Text(b.method![e.value].toString())),
              IconButton(
                tooltip: context.tr('Copy ${e.key.toLowerCase()}'),
                icon: const MkIcon(MkIcons.copy, size: 18),
                onPressed: () async {
                  await Clipboard.setData(
                    ClipboardData(text: b.method![e.value].toString()),
                  );
                  if (context.mounted) {
                    showMkSnackBar(
                      context,
                      '${e.key} copied.',
                      tone: MkTone.success,
                    );
                  }
                },
              ),
            ],
          ),
        if (price != null)
          MkNotice(
            message:
                'Transfer the full amount ($price) to the account above, then upload your payment proof below.',
          ),
      ],
    ],
  ),
);

class _Support extends StatefulWidget {
  final AdminController c;
  const _Support(this.c);
  @override
  State<_Support> createState() => _SupportState();
}

class _SupportState extends State<_Support> {
  static const fallback = {
    'phone_numbers': ['09688683805', '09682537158', '09792104209'],
    'viber_numbers': ['09682537158', '09688683805', '09792104209'],
    'telegram_url': 'https://t.me/moekaungdev',
  };
  late final contacts = widget.c.read('/contact-settings', billing: true);
  Widget link(String label, String value, Uri uri) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: MkLabel(label),
    subtitle: Text(value),
    trailing: const MkIcon(MkIcons.arrowSquareOut, size: 18),
    onTap: () async {
      try {
        if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
      } catch (_) {}
      if (mounted) {
        showMkSnackBar(
          context,
          'Could not open $label on this device.',
          tone: MkTone.danger,
        );
      }
    },
  );
  @override
  Widget build(BuildContext context) => FutureBuilder<AdminRow>(
    future: contacts,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const MkLoadingState();
      }
      final data = {...fallback, ...?snapshot.data};
      return MkStack(
        children: [
          _heading(
            context,
            MkIcons.chat,
            'Need billing help?',
            'Contact the MKPOS team',
          ),
          for (final phone in data['phone_numbers'] as List? ?? [])
            link(
              'Phone',
              phone,
              Uri(
                scheme: 'tel',
                path: phone.replaceAll(RegExp(r'[^+0-9]'), ''),
              ),
            ),
          for (final phone in data['viber_numbers'] as List? ?? [])
            link(
              'Viber',
              phone,
              Uri(
                scheme: 'viber',
                host: 'chat',
                queryParameters: {
                  'number': phone.replaceFirst(RegExp('^0'), '+95'),
                },
              ),
            ),
          if ((data['email'] ?? '') != '')
            link(
              'Email',
              data['email'],
              Uri(scheme: 'mailto', path: data['email']),
            ),
          for (final key in ['telegram_url', 'community_url'])
            if (Uri.tryParse(data[key] ?? '')?.scheme == 'https')
              link(
                key == 'telegram_url'
                    ? 'Telegram'
                    : data['community_label'] ?? 'Community',
                data[key],
                Uri.parse(data[key]),
              ),
        ],
      );
    },
  );
}
