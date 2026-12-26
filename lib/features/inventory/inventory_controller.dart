import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/network/api_client.dart';
import '../../core/network/paged_controller.dart';
import '../workspace/workspace_controller.dart';
import '../sell/sell_controller.dart';

class InventoryController extends ChangeNotifier {
  final WorkspaceController workspace;
  final SellController sell;
  ApiClient get api => workspace.auth.api;
  late final PagedController list;
  final records = <int, Map<String, dynamic>>{};
  Map<String, dynamic> summary = {}, settings = {}, rules = {};
  List<String> categories = [], priceTypes = ['Retail', 'Wholesale', 'Credit'];
  List<Map<String, dynamic>> marketplace = [];
  String search = '', category = '', stock = 'all', sort = 'name_asc';
  String? error, notice;
  bool ready = false, loading = false, mutating = false;
  String _identity = '';
  int _generation = 0;
  bool _disposed = false;
  Future<void>? _load;
  InventoryController(this.workspace, this.sell) {
    list = PagedController(
      fetch: (q) => api.request('/products?${Uri(queryParameters: q).query}'),
    );
    list.addListener(_emit);
    workspace.addListener(_sync);
    _sync();
  }
  bool get enabled =>
      workspace.ready &&
      workspace.allowed('/products') &&
      workspace.auth.session != null;
  String get currency =>
      (settings['currency'] ??
              workspace.auth.session?.business['currency'] ??
              'Ks')
          .toString();
  bool can(String action) => sell.can(action);
  void _emit() {
    if (!_disposed) notifyListeners();
  }

  void _sync() {
    if (_identity == workspace.identity && (enabled || !ready)) return;
    _identity = workspace.identity;
    ++_generation;
    _load = null;
    ready = loading = mutating = false;
    list.reset();
    records.clear();
    priceTypes = ['Retail', 'Wholesale', 'Credit'];
    categories = [];
    marketplace = [];
    rules = {};
    settings = {};
    summary = {};
    search = category = '';
    stock = 'all';
    sort = 'name_asc';
    error = notice = null;
    _emit();
  }

  bool active(int generation) =>
      !_disposed && generation == _generation && enabled;
  Map<String, String> get query => {
    if (search.trim().isNotEmpty) 'q': search.trim(),
    if (category.isNotEmpty) 'category': category,
    'stock_status': stock,
    'sort': sort,
  };
  Future<void> ensureLoaded() async {
    if (!enabled || ready) return;
    _load ??= _initial();
    await _load;
  }

  Future<void> _initial() async {
    final g = _generation;
    loading = true;
    error = null;
    _emit();
    try {
      await Future.wait([metadata(), list.reload(parameters: query)]);
      if (active(g)) ready = true;
    } catch (e) {
      if (active(g)) error = e.toString();
    } finally {
      if (active(g)) {
        loading = false;
        _load = null;
        _emit();
      }
    }
  }

  Future<void> metadata() async {
    final g = _generation;
    final data = await Future.wait([
      api.request('/categories'),
      api.request('/products/summary'),
      api.request('/price-types'),
      api.request('/settings'),
    ]);
    if (!active(g)) return;
    categories = (data[0] is List ? data[0] as List : [])
        .map((e) => e.toString())
        .toList();
    summary = data[1] is Map ? Map<String, dynamic>.from(data[1] as Map) : {};
    final prices = data[2];
    applyPrices(prices);
    settings = data[3] is Map ? Map<String, dynamic>.from(data[3] as Map) : {};
    _emit();
  }

  void applyPrices(Object? prices) {
    if (prices is Map) {
      priceTypes =
          (prices['items'] is List
                  ? prices['items'] as List
                  : ['Retail', 'Wholesale', 'Credit'])
              .map((e) => e.toString())
              .toList();
      if (priceTypes.isEmpty) priceTypes = ['Retail', 'Wholesale', 'Credit'];
      rules = {
        for (final r in prices['rules'] is List ? prices['rules'] : [])
          if (r is Map)
            r['name'].toString().toLowerCase(): Map<String, dynamic>.from(r),
      };
    }
  }

  Future<void> refresh() async {
    await workspace.refresh();
    if (!enabled) return;
    try {
      await Future.wait([metadata(), list.refreshLoaded()]);
      ready = true;
      error = null;
    } catch (e) {
      error = e.toString();
    }
    _emit();
  }

  Future<void> filters({
    String? text,
    String? category,
    String? stock,
    String? sort,
  }) async {
    search = text ?? search;
    this.category = category ?? this.category;
    this.stock = stock ?? this.stock;
    this.sort = sort ?? this.sort;
    await list.reload(parameters: query);
  }

  Future<Map<String, dynamic>> product(int id, {bool reload = false}) async {
    if (!reload && records.containsKey(id)) return records[id]!;
    final g = _generation;
    final row = await api.request('/products/$id');
    if (!active(g)) throw const ApiException('Your account changed.');
    if (row is! Map) throw const ApiException('Invalid product response.');
    return records[id] = Map<String, dynamic>.from(row);
  }

  Future<List<Map<String, dynamic>>> marketplaceCategories() async {
    if (marketplace.isNotEmpty) return marketplace;
    final g = _generation;
    final data = await api.request('/products/marketplace-categories');
    if (!active(g)) throw const ApiException('Your account changed.');
    marketplace =
        (data is Map && data['items'] is List ? data['items'] as List : [])
            .whereType<Map>()
            .map((r) => Map<String, dynamic>.from(r))
            .toList();
    return marketplace;
  }

  Future<Object?> mutation(
    String path,
    String method,
    Map<String, dynamic> body, {
    String? pin,
  }) async {
    if (mutating || !enabled) {
      throw const ApiException('An operation is already running.');
    }
    final subscription = workspace.auth.session?.data['subscription'];
    if (subscription is Map && subscription['is_valid'] == false) {
      throw const ApiException(
        'An active subscription is required.',
        status: 402,
      );
    }
    final g = _generation;
    mutating = true;
    _emit();
    try {
      final result = await api.request(
        path,
        method: method,
        body: {...body, 'authorization_pin': ?pin},
      );
      if (!active(g)) throw const ApiException('Your account changed.');
      sell.local?.invalidate();
      if (result is Map && result['id'] is num) {
        final row = Map<String, dynamic>.from(result);
        records[(row['id'] as num).toInt()] = row;
        sell.products.replaceItems(
          sell.products.items
              .map((r) => r['id'] == row['id'] ? row : r)
              .toList(),
        );
      }
      return result;
    } finally {
      if (active(g)) {
        mutating = false;
        _emit();
      }
    }
  }

  Future<void> reconcile() async {
    if (!enabled) return;
    await Future.wait([metadata(), if (ready) list.refreshLoaded()]);
  }

  Future<void> deleted(List<int> ids) async {
    sell.local?.invalidate();
    for (final id in ids) {
      records.remove(id);
    }
    sell.products.replaceItems(
      sell.products.items.where((r) => !ids.contains(r['id'])).toList(),
    );
    await reconcile();
  }

  @override
  void dispose() {
    _disposed = true;
    ++_generation;
    workspace.removeListener(_sync);
    list.dispose();
    super.dispose();
  }
}
