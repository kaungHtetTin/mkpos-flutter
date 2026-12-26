part of '../transactions/transactions.dart';

String _financeCount(Object? count, String unit) =>
    "${count ?? 0} $unit${count == 1 ? '' : 's'}";

enum FinanceView {
  expenses('expenses', 'expenses'),
  customers('transactions', 'customer-payments'),
  suppliers('transactions', 'supplier-payments'),
  reports('reports', 'reports/summary'),
  products('reports', 'reports/products');

  final String module, path;
  const FinanceView(this.module, this.path);
  bool get payment => module == 'transactions';
  bool get report => module == 'reports';
  String get party => this == suppliers ? 'supplier' : 'customer';
  String get noun => payment ? 'payment' : 'expense';
}

String _financePeriod(Map<String, String> f) {
  if (f['preset'] == 'all') return 'All time';
  final start = _displayDate(f['start']), end = _displayDate(f['end']);
  return start == end ? start : '$start – $end';
}

class FinanceController extends ChangeNotifier {
  FinanceController(this.inventory, this.contacts) {
    workspace.addListener(sync);
    sync();
  }
  final InventoryController inventory;
  final Map<String, ContactController> contacts;
  WorkspaceController get workspace => inventory.workspace;
  bool Function(String)? prepareReport;
  String identity = '';
  int epoch = 0;
  bool disposed = false, busy = false;
  FinanceView tab = FinanceView.customers;
  final feeds = <FinanceView, FinanceFeed>{};
  final deleteActions = <(FinanceView, int), VoidCallback>{};
  List<String> methods = const [
    'Cash',
    'Wallet Pay',
    'Banking Pay',
    'KPay',
    'Wave Pay',
  ];
  bool configured = false;
  bool allowed(FinanceView view, String action) =>
      !disposed &&
      workspace.allowed('/${view.module}') &&
      inventory.can(
        '${view.payment ? '${view.party}_payments' : view.module}.$action',
      );
  void sync() {
    if (disposed) return;
    if (identity != workspace.identity) {
      epoch++;
      identity = workspace.identity;
      busy = false;
      configured = false;
      methods = const ['Cash', 'Wallet Pay', 'Banking Pay', 'KPay', 'Wave Pay'];
      for (final f in feeds.values) {
        f.dispose();
      }
      feeds.clear();
      deleteActions.clear();
      tab = FinanceView.customers;
    }
    if (!allowed(tab, 'view')) {
      tab = allowed(FinanceView.suppliers, 'view')
          ? FinanceView.suppliers
          : FinanceView.customers;
    }
    notifyListeners();
  }

  void changed() {
    if (!disposed) notifyListeners();
  }

  String money(Object? n) => saleMoney(saleNumber(n), inventory.sell.currency);
  FinanceFeed feed(FinanceView view) =>
      feeds.putIfAbsent(view, () => FinanceFeed(this, view));
  Future<Object?> read(FinanceView v, String path, {bool csv = false}) async {
    final ticket = epoch;
    if (!allowed(v, 'view')) throw const ApiException('Permission denied.');
    final result = await inventory.api.request(path, csv: csv);
    if (ticket != epoch || !allowed(v, 'view')) {
      throw const ApiException('Account or access changed.');
    }
    return result;
  }

  void applySettings(Map data) {
    if (data['payment_methods'] == null) return;
    const excluded = 'credit';
    final values = data['payment_methods']
        .toString()
        .split(',')
        .map((m) => m.trim())
        .where((m) => m.isNotEmpty && m.toLowerCase() != excluded)
        .toSet();
    if (values.isNotEmpty) methods = values.toList();
    configured = true;
    changed();
  }

  Future<void> configure(FinanceView v) async {
    if (configured || v.report) return;
    try {
      final data = await read(v, '/settings') as Map;
      applySettings(data);
    } on ApiException {
      return;
    }
  }

  Future<bool> save(
    BuildContext context,
    FinanceView v,
    int? id,
    TransactionRow body, {
    bool delete = false,
  }) async {
    if (busy) return false;
    final ticket = epoch;
    busy = true;
    changed();
    try {
      final response = await inventoryAction(context, (pin) async {
        if (ticket != epoch ||
            !allowed(
              v,
              delete
                  ? 'delete'
                  : id == null
                  ? 'create'
                  : 'update',
            )) {
          throw const ApiException('Permission denied.');
        }
        if (!inventory.sell.subscriptionValid) {
          throw const ApiException('An active subscription is required.');
        }
        return inventory.api.request(
          '/${v.path}${id == null ? '' : '/$id'}',
          method: delete
              ? 'DELETE'
              : id == null
              ? 'POST'
              : 'PUT',
          body: {
            ...body,
            if (pin != null) ...{'admin_pin': pin, 'authorization_pin': pin},
          },
        );
      });
      if (ticket != epoch || response == null) return false;
      if (response is! Map ||
          response['id'] == null ||
          (id != null && response['id'] != id)) {
        throw const ApiException('Check history before trying again.');
      }
      refreshRelated(v);
      if (v.payment) contacts['${v.party}s']?.onRelatedChange();
      return true;
    } finally {
      if (ticket == epoch) {
        busy = false;
        changed();
      }
    }
  }

  void refreshRelated(FinanceView v) {
    for (final f in feeds.values.toList()) {
      if (f.started && (f.v == v || f.v.report)) unawaited(f.refresh());
    }
  }

  @override
  void dispose() {
    disposed = true;
    epoch++;
    workspace.removeListener(sync);
    for (final f in feeds.values) {
      f.dispose();
    }
    super.dispose();
  }
}

class FinanceFeed {
  FinanceFeed(this.c, this.v) {
    defaults = _range(v.payment ? 'all' : 'today');
    filters = Map.of(defaults);
    list = PagedController(fetch: fetch);
  }
  final FinanceController c;
  final FinanceView v;
  late final PagedController list;
  late Map<String, String> defaults, filters;
  String search = '';
  bool started = false, closed = false;
  int generation = 0;
  TransactionRow summary = {};
  final categories = <String>{};
  Map<String, String> get query => {
    if (!v.report) 'status': 'completed',
    if (v.report && filters['preset'] == 'all') 'all_time': 'true',
    if (search.trim().isNotEmpty) 'q': search.trim(),
    for (final e in filters.entries)
      if (e.key != 'preset' && e.value.isNotEmpty)
        (v == FinanceView.expenses
                ? switch (e.key) {
                    'start' => 'date_from',
                    'end' => 'date_to',
                    _ => e.key,
                  }
                : e.key):
            e.value,
  };
  Future<Object?> fetch(Map<String, String> q) async {
    final first = q['offset'] == '0',
        ticket = first ? ++generation : generation;
    final path = '/${v.path}';
    if (v == FinanceView.reports) {
      final data =
          await c.read(v, '$path?${Uri(queryParameters: query).query}') as Map;
      if (!closed && ticket == generation) summary = Map.from(data);
      return {'items': [], 'total': 0};
    }
    final results = await Future.wait([
      c.read(v, '$path?${Uri(queryParameters: q).query}'),
      if (v == FinanceView.expenses && first)
        c.read(v, '/expenses/summary?${Uri(queryParameters: query).query}'),
    ]);
    final page = results.first;
    if (!closed && ticket == generation && page is Map) {
      if (first) {
        summary = Map.from(
          v == FinanceView.expenses
              ? results.last as Map
              : page['summary'] ?? {},
        );
        if (v.report) categories.clear();
      }
      for (final item in (page['categories'] ?? page['items'] ?? []) as List) {
        final name = item is Map ? item['category'] : item;
        if (name is String && name.isNotEmpty) categories.add(name);
      }
    }
    return page;
  }

  Future<void> reload() {
    started = true;
    summary = {};
    return list.reload(parameters: query);
  }

  Future<void> refresh() => list.refreshLoaded();
  void dispose() {
    closed = true;
    generation++;
    list.dispose();
  }
}
