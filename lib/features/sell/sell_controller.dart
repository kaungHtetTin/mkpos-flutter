import '../offline/offline_pos.dart';
import '../offline/offline_store.dart' show connectionFailure;

import 'dart:async';

import '../../core/network/request_id.dart';

import 'package:flutter/foundation.dart';

import '../../core/network/api_client.dart';
import '../../core/network/paged_controller.dart';
import '../workspace/workspace_controller.dart';
import 'sale_models.dart';
import '../../core/work_store.dart';
import '../../core/ui/haptics.dart';
part 'held_sales.dart';

class SellController extends ChangeNotifier {
  final WorkspaceController workspace;
  late final PagedController products;
  OfflinePos? local;
  bool get offline => workspace.auth.offline;
  bool _wasOffline = false;
  void _localChanged() {
    if (_disposed) return;
    if (offline && local?.ready == true) {
      settings = local!.settings;
      categories = local!.categories;
      if (!paymentMethods.contains(paymentMethod)) {
        paymentMethod = paymentMethods.first;
      }
      metaError = null;
    }
    _emit();
  }

  Future<Object?> _page(Map<String, String> query) async {
    final pos = local;
    if (pos != null && offline) {
      await pos.initialized;
      return pos.page(query);
    }
    try {
      return await api.request(
        '/products?${Uri(queryParameters: query).query}',
      );
    } catch (e) {
      if (connectionFailure(e)) pos?.disconnect();
      if (pos != null && offline && pos.current) return pos.page(query);
      rethrow;
    }
  }

  void _posted() {
    postedSales++;
    onSalePosted?.call();
  }

  final held = <Map<String, dynamic>>[];
  bool holding = false;
  String? operationId;
  Object? _lastDraft;
  final shortcuts = <String, Map<String, dynamic>>{};
  bool _storageWarning = false;

  Object? scannedId;
  List<SaleLine> cart = [];
  List<String> categories = [];
  Map<String, dynamic> settings = {}, fieldErrors = {};
  Map<String, dynamic>? customer, receipt;
  String priceType = 'Retail',
      search = '',
      category = '',
      sort = 'name_asc',
      paymentMethod = 'Cash';
  String discount = '0', paidAmount = '';
  String? notice, metaError;
  VoidCallback? onCustomerChange;
  VoidCallback? onSalePosted;
  int postedSales = 0;
  bool priceBusy = false,
      saving = false,
      uncertain = false,
      initialised = false,
      metaLoading = false;
  String? _identity;
  int _generation = 0;
  bool _disposed = false;
  Future<void>? _initialLoad, _metaRequest;
  ApiClient get api => workspace.auth.api;

  // A screenful of thumbnails can share the same pending secure-storage read.
  // Do not retain completed credentials across requests or account switches.
  Future<Map<String, String>>? _photoRequest;
  Future<Map<String, String>> photoHeaders() {
    final pending = _photoRequest;
    if (pending != null) return pending;
    final request = api.tokens.read().then(
      (token) => <String, String>{
        if (token != null) 'Authorization': 'Bearer $token',
        'X-MKPOS-Auth': 'token',
        'X-MKPOS-Client': api.platform,
      },
    );
    _photoRequest = request;
    return request.whenComplete(() {
      if (identical(request, _photoRequest)) _photoRequest = null;
    });
  }

  SellController(this.workspace) {
    products = PagedController(fetch: _page);
    products.addListener(_emit);
    workspace.addListener(_sync);
    workspace.auth.addListener(_sync);
    _sync();
  }
  String get currency =>
      (settings['currency'] ??
              workspace.auth.session?.business['currency'] ??
              'Ks')
          .toString();
  SaleTotals get totals => SaleTotals(
    cart,
    discount,
    offline ? SaleTotals(cart, discount, 0).total : paidAmount,
  );
  String get displayedPaid => offline ? totals.total.toString() : paidAmount;
  double get soldUnits => cart.fold(0, (sum, line) => sum + line.quantity);
  bool get focOnly =>
      cart.isNotEmpty &&
      cart.every((line) => line.quantity == 0) &&
      cart.any((line) => line.free > 0);
  bool get completed => receipt != null && cart.isEmpty;
  bool get enabled =>
      workspace.ready &&
      workspace.allowed('/sell') &&
      workspace.auth.session != null;
  bool get subscriptionValid =>
      workspace.auth.session?.data['subscription'] is! Map ||
      workspace.auth.session!.data['subscription']['is_valid'] != false;
  List<String> get priceTypes => typesFrom(settings);
  static List<String> typesFrom(Map settings) {
    final raw = settings['price_types'];
    final values = raw is List ? raw : (raw ?? '').toString().split(',');
    final unique = <String, String>{};
    for (final value in values) {
      final name = value.toString().trim();
      if (name.isNotEmpty) unique.putIfAbsent(name.toLowerCase(), () => name);
    }
    return unique.isEmpty
        ? ['Retail', 'Wholesale', 'Credit']
        : unique.values.toList();
  }

  List<String> get paymentMethods =>
      offline &&
          (settings['payment_methods'] ?? '')
              .toString()
              .split(',')
              .every(
                (m) => m.trim().isEmpty || m.trim().toLowerCase() == 'credit',
              )
      ? ['Cash']
      : methodsFrom(settings);
  static List<String> methodsFrom(Map settings) {
    final rows = (settings['payment_methods'] ?? '')
        .toString()
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty && s.toLowerCase() != 'credit')
        .toSet()
        .toList();
    return rows.isEmpty ? ['Cash', 'Banking Pay', 'KPay', 'Wave Pay'] : rows;
  }

  bool can(String action) {
    if (workspace.auth.session?.user['role'] == 'owner') return true;
    final raw =
        workspace.config['action_permissions'] ??
        workspace.auth.session?.data['action_permissions'];
    return raw is List && raw.contains(action);
  }

  // Only the cart and invoice badges and checkout completion affect navigation.
  final navigation = ValueNotifier<(double, int, bool)>((0, 0, false));
  void _emit() {
    if (_disposed) return;
    _persistCart();
    navigation.value = (soldUnits, local?.waiting ?? 0, completed);
    notifyListeners();
  }

  void _sync() {
    final next = workspace.identity;
    if (next != _identity || !enabled) {
      local?.dispose();
      local = null;
    }
    if (enabled && local == null && workspace.auth.offlineStore != null) {
      local = OfflinePos(
        workspace,
        workspace.auth.offlineStore!,
        _localChanged,
        () {
          _posted();
          if (initialised && enabled && !offline) {
            unawaited(products.refreshLoaded());
          }
        },
        () async {
          final first = _initialLoad;
          if (first == null || offline) return null;
          await first;
          if (!enabled || offline || metaError != null || metaLoading) {
            return null;
          }
          return (settings: settings, categories: categories);
        },
      )..start();
    }
    if (_wasOffline != offline) {
      _wasOffline = offline;
      if (initialised && enabled && next == _identity) {
        _localChanged();
        unawaited(loadMeta());
        unawaited(products.reload(parameters: _query, preserveItems: true));
      }
    }
    if (next == _identity && (!initialised || enabled)) return;
    _identity = next;
    _photoRequest = null;
    _metaRequest = null;
    held.clear();
    shortcuts.clear();
    operationId = null;
    _lastDraft = null;
    _storageWarning = false;
    holding = false;
    scannedId = null;
    ++_generation;
    initialised = false;
    _initialLoad = null;
    cart = [];
    customer = null;
    receipt = null;
    settings = {};
    categories = [];
    priceType = 'Retail';
    search = '';
    category = '';
    sort = 'name_asc';
    discount = '0';
    paidAmount = '';
    paymentMethod = 'Cash';
    fieldErrors = {};
    notice = null;
    metaError = null;
    saving = false;
    priceBusy = false;
    uncertain = false;
    products.reset();
    _emit();
  }

  Future<void> ensureLoaded() {
    if (_initialLoad != null) return _initialLoad!;
    if (initialised || !enabled || _disposed) return Future.value();
    initialised = true;
    unawaited(loadHeld());
    return _initialLoad = Future.wait([
      loadMeta(),
      products.reload(parameters: _query),
    ]).then((_) {});
  }

  Map<String, String> get _query => {
    'sort': sort,
    if (search.trim().isNotEmpty) 'q': search.trim(),
    if (category.isNotEmpty) 'category': category,
  };
  void applySettings(Map<String, dynamic> values) {
    local?.invalidate();
    settings = {...settings, ...values};
    if (!paymentMethods.contains(paymentMethod)) {
      paymentMethod = paymentMethods.first;
    }
    if (cart.isEmpty && !priceTypes.contains(priceType)) {
      priceType = priceTypes.first;
    }
    _emit();
  }

  Future<void> loadMeta() {
    final pending = _metaRequest;
    if (pending != null) return pending;
    final request = _loadMeta();
    _metaRequest = request;
    return request.whenComplete(() {
      if (identical(_metaRequest, request)) _metaRequest = null;
    });
  }

  Future<void> _loadMeta() async {
    final generation = _generation;
    metaLoading = true;
    _emit();
    try {
      if (offline && local != null) {
        await local!.initialized;
        if (_active(generation)) _localChanged();
        return;
      }
      final values = await Future.wait([
        api.request('/categories'),
        api.request('/settings'),
      ]);
      if (!_active(generation)) return;
      if (offline) return;
      categories = values[0] is List
          ? (values[0] as List).map((s) => s.toString()).toList()
          : [];
      if (values[1] is! Map) {
        throw const ApiException('The server returned invalid sale settings.');
      }
      settings = Map<String, dynamic>.from(values[1] as Map);
      metaError = null;
      if (!paymentMethods.contains(paymentMethod)) {
        paymentMethod = paymentMethods.first;
      }
    } catch (failure) {
      if (_active(generation)) {
        if (connectionFailure(failure)) local?.disconnect();
        if (!offline) metaError = _message(failure);
      }
    } finally {
      if (_active(generation)) {
        metaLoading = false;
        _emit();
      }
    }
  }

  bool _active(int generation) =>
      !_disposed && generation == _generation && enabled;
  Future<void> refresh({bool catalog = true}) async {
    if (!enabled) return;
    final pos = local;
    if (pos != null) {
      final before = pos.settings;
      final wasOffline = offline;
      await pos.reconnect(force: true);
      if (!enabled || !identical(pos, local) || !pos.current) return;
      final downloaded = !offline && !identical(before, pos.settings);
      if (downloaded) {
        settings = Map.of(pos.settings);
        categories = List.of(pos.categories);
        if (!paymentMethods.contains(paymentMethod)) {
          paymentMethod = paymentMethods.first;
        }
        metaError = null;
        _emit();
      }
      // A connection transition already reloaded the retained catalog in _sync.
      if (wasOffline != offline) return;
      await Future.wait([
        if (!downloaded) loadMeta(),
        if (catalog) products.reload(parameters: _query, preserveItems: true),
      ]);
      return;
    }
    await Future.wait([
      workspace.refresh(),
      loadMeta(),
      if (catalog) products.reload(parameters: _query, preserveItems: true),
    ]);
  }

  // Search and category affect the results. Keep the cart's pricing and sort.
  Future<void> clearProductSearch() async {
    search = '';
    category = '';
    await products.reload(parameters: _query);
  }

  Future<void> setSearch(String value) async {
    if (value == search) return;
    search = value;
    await products.reload(parameters: _query);
  }

  Future<bool> setFilters({
    required String category,
    required String type,
    required String sort,
  }) async {
    if (!await reprice(type)) return false;
    this.category = category;
    this.sort = sort;
    await products.reload(parameters: _query);
    _emit();
    return true;
  }

  Future<bool> reprice(String type) async {
    if (saving || holding || uncertain || priceBusy || !enabled) return false;
    if (type == priceType) return true;
    priceBusy = true;
    notice = null;
    _emit();
    final generation = _generation;
    try {
      final missing = cart
          .where((line) => productPrice(line.product, type) <= 0)
          .map((line) => line.name)
          .toSet();
      if (missing.isNotEmpty) {
        notice =
            'Cannot use $type: no price is set for ${missing.join(', ')}. Current cart prices are unchanged.';
        return false;
      }
      if (!_active(generation)) return false;
      cart = cart
          .map(
            (line) => line.copyWith(
              type: type,
              price: productPrice(line.product, type),
            ),
          )
          .toList();
      priceType = type;
      return true;
    } finally {
      if (_active(generation)) {
        priceBusy = false;
        _emit();
      }
    }
  }

  void add(Map<String, dynamic> product) {
    if (!enabled || saving || holding || priceBusy || uncertain) return;
    final price = productPrice(product, priceType);
    if (price <= 0) {
      notice = '${product['name']} has no usable $priceType price.';
      _emit();
      return;
    }
    receipt = null;
    notice = null;
    fieldErrors = {};
    final index = cart.indexWhere(
      (line) => line.id == product['id'] && line.priceType == priceType,
    );
    if (index < 0) {
      cart = [
        ...cart,
        SaleLine(product: product, priceType: priceType, unitPrice: price),
      ];
    } else {
      cart = [...cart]
        ..[index] = cart[index].copyWith(
          quantity: ((cart[index].quantity + 1) * 1000).round() / 1000,
        );
    }
    MkHaptics.added();
    _emit();
  }

  Future<bool> barcode(String code) async {
    final generation = _generation;
    if (code.trim().isEmpty || !editable) return false;
    try {
      final payload = offline
          ? local!.barcode(code.trim())
          : await api.request(
              '/products/barcode/${Uri.encodeComponent(code.trim())}',
            );
      if (!_active(generation)) return false;
      if (payload is! Map) throw const ApiException('Product not found');
      if (!editable) return false;
      scannedId = payload['id'];
      add(Map<String, dynamic>.from(payload));
      return notice == null;
    } catch (failure) {
      if (_active(generation)) {
        if (!offline && connectionFailure(failure)) {
          local?.disconnect();
          if (offline) return barcode(code);
        }
        notice = _message(failure);
        _emit();
      }
      return false;
    }
  }

  void quantity(int index, double value, {bool free = false}) {
    if (saving ||
        holding ||
        uncertain ||
        index < 0 ||
        index >= cart.length ||
        !value.isFinite ||
        value < 0) {
      return;
    }
    final next = (value * 1000).round() / 1000;
    cart = [...cart]
      ..[index] = free
          ? cart[index].copyWith(free: next)
          : cart[index].copyWith(quantity: next);
    fieldErrors = {};
    _emit();
  }

  void remove(int index) {
    if (!editable || index < 0 || index >= cart.length) return;
    cart = [...cart]..removeAt(index);
    fieldErrors = {};
    _emit();
  }

  void payment({String? discount, String? paid, String? method}) {
    if (saving || holding || uncertain) return;
    this.discount = discount ?? this.discount;
    paidAmount = paid ?? paidAmount;
    paymentMethod = method ?? paymentMethod;
    fieldErrors = {};
    _emit();
  }

  void chooseCustomer(Map<String, dynamic>? value) {
    if (saving || holding || uncertain) return;
    customer = value;
    fieldErrors = {};
    _emit();
  }

  void dismissNotice() {
    notice = null;
    _emit();
  }

  Map<String, dynamic> get payload => {
    'items': cart.map((line) => line.toPayload()).toList(),
    'discount': totals.discount,
    'payment_type': totals.unpaid > 0 ? 'credit' : 'cash',
    'payment_method': focOnly
        ? 'FOC'
        : totals.unpaid > 0 && totals.paid == 0
        ? 'Credit'
        : paymentMethod,
    'paid_amount': totals.paid,
    'customer_id': focOnly ? null : customer?['id'],
  };
  Future<bool> submit({String? pin}) async {
    if (enabled && !subscriptionValid) {
      fieldErrors = {
        'general': 'An active subscription is required.',
        'subscription_blocked': true,
      };
      _emit();
      return false;
    }
    if (saving || holding || uncertain || !enabled || !can('sales.create')) {
      return false;
    }
    fieldErrors = {};
    notice = null;
    if (cart.isEmpty) {
      fieldErrors = {'items': 'Add products before checkout.'};
      _emit();
      return false;
    }
    if (cart.any((line) => line.quantity + line.free <= 0)) {
      fieldErrors = {
        'items': 'Every item needs a paid quantity or FOC quantity greater than zero.',
      };
      _emit();
      return false;
    }
    if (offline && customer != null) {
      fieldErrors = {'customer_id': 'Choose Walk-in customer to save offline.'};
      _emit();
      return false;
    }
    if (totals.unpaid > 0 && customer == null) {
      fieldErrors = {
        'customer_id': 'Select a customer for the unpaid balance.',
      };
      _emit();
      return false;
    }
    saving = true;
    _emit();
    final generation = _generation,
        submitted = [...cart],
        paidTotals = totals,
        body = payload;
    final wasOffline = offline;
    try {
      if (!wasOffline && local != null && !await local!.checkBeforePayment()) {
        if (_active(generation)) {
          fieldErrors = {
            'general': offline
                ? 'Connection lost. Review the fully paid walk-in sale, then confirm again.'
                : 'Unable to reach the server. No sale was submitted.',
          };
        }
        return false;
      }
      if (!_active(generation)) return false;
      if (!wasOffline) {
        operationId = newRequestId();
        await _persistCart(force: true);
        if (!_active(generation)) return false;
      }
      final localReceipt = wasOffline
          ? await local!.save(submitted, paidTotals, paymentMethod)
          : null;
      final result =
          localReceipt?['sale'] ??
          await api.request(
            '/sales',
            method: 'POST',
            body: {
              ...body,
              'operation_uuid': operationId,
              'authorization_pin': ?pin,
            },
          );
      if (!_active(generation)) return false;
      if (result is! Map || (localReceipt == null && result['id'] == null)) {
        throw const ApiException(
          'Sale status is unconfirmed. Check Sales before submitting again.',
        );
      }
      final saved = Map<String, dynamic>.from(result);
      operationId = null;
      _recordSales(submitted);
      MkHaptics.completed();
      if (localReceipt == null) {
        _posted();
        local?.invalidate();
      }
      if (customer != null) onCustomerChange?.call();
      // Commit success before loading or printing the receipt. Never POST again
      // just because the read-only receipt request failed.
      receipt =
          localReceipt ??
          {
            'sale': {
              ...saved,
              'subtotal': paidTotals.subtotal,
              'total': saved['total'] ?? paidTotals.total,
              'paid_amount': saved['paid_amount'] ?? paidTotals.paid,
              'credit_amount': saved['credit_amount'] ?? paidTotals.unpaid,
              'payment_method':
                  saved['payment_method'] ?? body['payment_method'],
              'change': paidTotals.change,
              'customer_name':
                  saved['customer_name'] ??
                  customer?['name'] ??
                  'Walk-in customer',
              'customer_phone':
                  saved['customer_phone'] ?? customer?['phone'] ?? '',
            },
            'receipt_pending': true,
          };
      cart = [];
      customer = null;
      discount = '0';
      paidAmount = '';
      priceType = 'Retail';
      paymentMethod = paymentMethods.first;
      final consumed = <Object, double>{};
      for (final line in submitted) {
        consumed.update(
          line.id,
          (n) => n + line.quantity + line.free,
          ifAbsent: () => line.quantity + line.free,
        );
      }
      products.replaceItems(
        products.items
            .map(
              (product) => consumed.containsKey(product['id'])
                  ? {
                      ...product,
                      'stock':
                          saleNumber(product['stock']) -
                          consumed[product['id']]!,
                    }
                  : product,
            )
            .toList(),
      );
      if (localReceipt != null) return true;
      try {
        await loadReceipt();
      } catch (_) {
        if (_active(generation)) notice = 'Sale saved. The receipt is unavailable. Use Print receipt to retry without saving again.';
      }
      return true;
    } catch (failure) {
      if (!_active(generation)) return false;
      if (failure is ApiException &&
          failure.payload?['code'] == 'admin_pin_required') {
        fieldErrors = {
          'authorization_pin': failure.message,
          'admin_pin_required': true,
        };
      } else {
        final errors = failure is ApiException
            ? (failure.payload?['errors'])
            : null;
        fieldErrors = errors is Map
            ? errors.map(
                (key, value) => MapEntry(
                  key.toString(),
                  value is List && value.isNotEmpty
                      ? value.first.toString()
                      : value.toString(),
                ),
              )
            : {'general': _message(failure)};
        if (failure is ApiException && failure.status == 402) {
          fieldErrors['subscription_blocked'] = true;
        }
        if (!wasOffline &&
            (failure is! ApiException ||
                failure.status == null ||
                failure.status! >= 500 ||
                failure.payload?['code'] == 'operation_exists')) {
          uncertain = true;
          local?.disconnect();
          notice = 'Sale status is unconfirmed. Check status before starting another sale.';
        }
      }
      return false;
    } finally {
      if (_active(generation)) {
        saving = false;
        if (!uncertain) operationId = null;
        _emit();
      }
    }
  }

  Future<bool> checkSale() async {
    final id = operationId, g = _generation;
    if (id == null || !uncertain || saving) return false;
    saving = true;
    _emit();
    try {
      final result = await confirmedRecord(api, id);
      if (!_active(g) || result == null || operationId != id) return false;
      _recordSales(cart);
      receipt = {
        'sale': {'id': result, 'total': totals.total, 'change': totals.change},
        'receipt_pending': true,
      };
      cart = [];
      customer = null;
      discount = '0';
      paidAmount = '';
      operationId = null;
      uncertain = false;
      notice = null;
      fieldErrors = {};
      _posted();
      local?.invalidate();
      onCustomerChange?.call();
      if (!offline) {
        unawaited(products.refreshLoaded());
        if (can('sales.receipt')) {
          try {
            await loadReceipt();
          } catch (_) {}
        }
      }
      return true;
    } finally {
      if (_active(g)) {
        saving = false;
        _emit();
      }
    }
  }

  Future<Map<String, dynamic>> loadReceipt({bool last = false}) async {
    final generation = _generation;
    if (!last && receipt?['offline'] == true) return receipt!;
    if (offline && local != null) {
      await local!.initialized;
      if (!_active(generation) || local!.sales.isEmpty) {
        throw const ApiException('No offline invoices.');
      }
      return local!.receipt(local!.sales.last);
    }
    final id = receipt?['sale']?['id'];
    final result = await api.request(
      last || id == null ? '/sales/last/receipt' : '/sales/$id/receipt',
    );
    if (!_active(generation)) throw const ApiException('Your account changed.');
    if (result is! Map) throw const ApiException('The receipt is unavailable.');
    final loaded = Map<String, dynamic>.from(result);
    if (!last) {
      receipt = {
        ...loaded,
        'sale': {...?(receipt?['sale'] as Map?), ...?(loaded['sale'] as Map?)},
      };
      _emit();
    }
    return last ? loaded : receipt!;
  }

  void newSale() {
    if (saving || holding) return;
    operationId = null;
    cart = [];
    receipt = null;
    customer = null;
    discount = '0';
    paidAmount = '';
    priceType = 'Retail';
    uncertain = false;
    fieldErrors = {};
    notice = null;
    _emit();
  }

  String _message(Object failure) => failure is ApiException
      ? failure.message
      : 'Unable to complete this request. Please try again.';
  @override
  void dispose() {
    local?.dispose();
    _disposed = true;
    ++_generation;
    workspace.removeListener(_sync);
    workspace.auth.removeListener(_sync);
    products.removeListener(_emit);
    navigation.dispose();
    products.dispose();
    super.dispose();
  }
}
