part of '../transactions/transactions.dart';

class ContactController extends TransactionController {
  ContactController(super.inventory, super.resource);
  bool get supplier => resource == 'suppliers';
  String get kind => supplier ? 'supplier' : 'customer';
  String get title => supplier ? 'Supplier' : 'Customer';
  String get trade => supplier ? 'purchases' : 'sales';
  bool payments(String action) =>
      enabled && inventory.can('${kind}_payments.$action');
  Map<String, String> get directions => supplier
      ? const {
          'shop_to_supplier': 'Pay supplier',
          'supplier_to_shop': 'Receive from supplier',
        }
      : const {
          'customer_to_shop': 'Receive from customer',
          'shop_to_customer': 'Pay customer',
        };
  String balanceLabel(num n) => n == 0
      ? 'Settled'
      : supplier
      ? n > 0
            ? 'Shop owes supplier'
            : 'Supplier owes shop'
      : n > 0
      ? 'Customer owes shop'
      : 'Shop owes customer';
  List<String> get methods {
    final configured = (settings['payment_methods'] ?? '')
        .toString()
        .split(',')
        .map((m) => m.trim())
        .where((m) => m.isNotEmpty && m.toLowerCase() != 'credit')
        .toSet();
    return configured.isEmpty
        ? [
            'Cash',
            if (supplier) ...['Banking Pay', 'Wallet Pay', 'KPay', 'Wave Pay'],
          ]
        : configured.toList();
  }

  VoidCallback? onPaymentChange;
  void onRelatedChange() {
    if (!enabled) return;
    if (started) unawaited(history.refreshLoaded());
    for (final account in accounts.values.toList()) {
      unawaited(account.reload());
    }
  }

  void profileChanged() {
    if (!disposed) notifyListeners();
  }

  final paymentDeleteActions = <(int, int), VoidCallback>{};
  final accounts = <int, ContactLedger>{};
  Future<TransactionRow> profile(int id) async {
    final response = await read(
      supplier ? '/suppliers/$id?limit=1' : '/customers/$id/detail',
    ) as Map;
    return profileFrom(response);
  }

  TransactionRow profileFrom(Map response) => {
    ...response[kind] as Map,
    ...?response['summary'] as Map?,
  };
  Future<TransactionRow?> write(
    BuildContext context, {
    required String method,
    int? id,
    bool payment = false,
    int? paymentId,
    TransactionRow body = const {},
  }) async {
    if (busy) return null;
    final ticket = epoch;
    final action = method == 'POST'
        ? 'create'
        : method == 'PUT'
        ? 'update'
        : 'delete';
    final path = payment
        ? paymentId == null
              ? '/$resource/$id/payments'
              : '/$kind-payments/$paymentId'
        : id == null
        ? '/$resource'
        : '/$resource/$id';
    busy = true;
    notifyListeners();
    try {
      final result = await inventoryAction(context, (pin) async {
        check(ticket);
        if (!(payment ? payments(action) : can(action))) {
          throw const ApiException('Permission denied.');
        }
        if (!inventory.sell.subscriptionValid) {
          throw const ApiException('An active subscription is required.');
        }
        return inventory.api.request(
          path,
          method: method,
          body: {
            ...body,
            if (pin != null) ...{'authorization_pin': pin, 'admin_pin': pin},
          },
        );
      });
      check(ticket);
      if (result == null) return null;
      if (payment) onPaymentChange?.call();
      if (started) unawaited(history.refreshLoaded());
      if (id != null && (payment || method != 'DELETE')) {
        final account = accounts[id];
        if (account != null) unawaited(account.reload());
      }
      if (!supplier &&
          !payment &&
          id != null &&
          inventory.sell.customer?['id'] == id) {
        inventory.sell.chooseCustomer(
          method == 'DELETE' ? null : {...inventory.sell.customer!, ...body},
        );
      }
      return Map<String, dynamic>.from(result as Map);
    } finally {
      if (!disposed && ticket == epoch) {
        busy = false;
        notifyListeners();
      }
    }
  }
}

class ContactLedger extends ChangeNotifier {
  ContactLedger(this.c, this.id) {
    trades = PagedController(fetch: (params) => fetch(false, params));
    movements = PagedController(fetch: (params) => fetch(true, params));
    c.accounts[id] = this;
  }
  final ContactController c;
  final int id;
  late final PagedController trades, movements;
  TransactionRow? profile;
  String? error;
  int generation = 0;
  num? totalCost, purchaseTotal;
  Object? lastPurchase;
  bool closed = false, paymentsStarted = false;
  int tradeRequest = 0;
  Map<String, String> filters = {}, paymentFilters = {};
  String search = '', paymentSearch = '';
  Map<String, String> params(bool payment) => payment
      ? c.supplier
            ? {
                'supplier_id': '$id',
                'status': 'completed',
                ...paymentFilters,
                if (paymentSearch.isNotEmpty) 'q': paymentSearch,
              }
            : {...filters}
      : {
          ...filters,
          if (!c.supplier) 'with_items': 'true',
          if (search.isNotEmpty) (c.supplier ? 'purchase_q' : 'q'): search,
        };
  Future<Object?> fetch(
    bool payment,
    Map<String, String> params, {
    bool exporting = false,
  }) async {
    final path = payment
        ? c.supplier
              ? '/supplier-payments'
              : '/customers/$id/payments'
        : c.supplier
        ? '/suppliers/$id'
        : '/customers/$id/sales';
    final first = !exporting && !payment && params["offset"] == "0";
    final ticket = first ? ++tradeRequest : tradeRequest;
    final result = await c.read('$path?${Uri(queryParameters: params).query}');
    if (c.supplier && !payment && result is Map) {
      if (first && !closed && ticket == tradeRequest) {
        profile = c.profileFrom(result);
        c.profileChanged();
        totalCost = saleNumber(result['filtered_stats']?['total_purchase']);
        if (!params.containsKey('purchase_q') &&
            !params.containsKey('date_from') &&
            !params.containsKey('date_to')) {
          purchaseTotal = totalCost;
          lastPurchase =
              (result['purchases'] as List).firstOrNull?['created_at'];
        }
        notifyListeners();
      }
      return {...result, 'items': result['purchases']};
    }
    return result;
  }

  Future<void> reload() async {
    final ticket = ++generation;
    error = null;
    if (!closed) notifyListeners();
    await Future.wait([
      if (!c.supplier)
        () async {
          try {
            final data = await c.profile(id);
            if (!closed && ticket == generation) {
              profile = data;
              c.profileChanged();
              error = null;
            }
          } catch (e) {
            if (!closed && ticket == generation) error = e.toString();
          }
          if (!closed && ticket == generation) notifyListeners();
        }(),
      trades.reload(parameters: params(false), preserveItems: true),
      if (c.payments('view') && paymentsStarted)
        movements.reload(parameters: params(true), preserveItems: true),
    ]);
  }

  @override
  void dispose() {
    closed = true;
    if (c.accounts[id] == this) c.accounts.remove(id);
    trades.dispose();
    movements.dispose();
    super.dispose();
  }
}
