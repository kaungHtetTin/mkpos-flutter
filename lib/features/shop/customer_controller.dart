import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/network/api_client.dart';
import '../../core/network/paged_controller.dart';
import 'order_controller.dart';

const buyerBase = '/shop-admin/customers';
const customerDefaults = {
  'account': 'all',
  'block_status': 'all',
  'sort': 'recent',
};
const historyDefaults = {
  'status': '',
  'date_from': '',
  'date_to': '',
  'preset': 'all',
};
String buyerPath(String key) => '/shop/customers/${Uri.encodeComponent(key)}';

class BuyerResults {
  final ShopOrdersController orders;
  final String path;
  final Map<String, String> defaults;
  final int maxRefreshPageSize;
  final Future<OrderData> Function(Map<String, String>)? fetchPage;
  BuyerResults(
    this.orders,
    this.path,
    this.defaults, {
    this.maxRefreshPageSize = 100,
    this.fetchPage,
  });
  late Map<String, String> filters = Map.of(defaults);
  String search = '';
  bool started = false;
  Map<String, String> get query => {'q': search, ...filters}..remove('preset');
  int get count => filters.entries
      .where((e) => e.key != 'preset' && defaults[e.key] != e.value)
      .length;
  late final list = PagedController(
    pageSize: 20,
    maxRefreshPageSize: maxRefreshPageSize,
    fetch:
        fetchPage ??
        (q) => orders.read('$path?${Uri(queryParameters: q).query}'),
  );
  Future<void> reload() {
    started = true;
    return list.reload(parameters: query);
  }

  Future<void> refresh() => started ? list.refreshLoaded() : reload();
  void reset() {
    started = false;
    filters = Map.of(defaults);
    search = '';
    list.reset();
  }
}

class ShopCustomersController extends ChangeNotifier {
  final ShopOrdersController orders;
  final VoidCallback contactChanged;
  late final directory = BuyerResults(orders, buyerBase, customerDefaults);
  final _profiles = <String, BuyerProfile>{};
  late int _epoch;
  ShopCustomersController(this.orders, this.contactChanged) {
    _epoch = orders.epoch;
    orders.addListener(_sync);
    orders.onOrderChanged = _orderChanged;
  }
  void _sync() {
    if (_epoch == orders.epoch) return;
    _epoch = orders.epoch;
    directory.reset();
    for (final profile in _profiles.values) {
      profile.dispose();
    }
    _profiles.clear();
    notifyListeners();
  }

  BuyerProfile? lookup(String? key) => _profiles[key];
  BuyerProfile attach(String key) {
    final profile = _profiles.putIfAbsent(key, () => BuyerProfile(this, key));
    profile.users++;
    return profile;
  }

  void detach(BuyerProfile p) {
    if (!identical(_profiles[p.key], p) || --p.users > 0) return;
    _profiles.remove(p.key);
    p.dispose();
  }

  void changed() => notifyListeners();
  void _orderChanged(OrderData row) {
    if (directory.started) unawaited(directory.refresh());
    final profile = _profiles[row['customer_key']];
    if (profile != null) unawaited(profile.refresh());
  }

  @override
  void dispose() {
    orders.removeListener(_sync);
    orders.onOrderChanged = null;
    for (final profile in _profiles.values) {
      profile.dispose();
    }
    directory.list.dispose();
    super.dispose();
  }
}

class BuyerProfile extends ChangeNotifier {
  final ShopCustomersController owner;
  final String key;
  final int epoch;
  int users = 0, _revision = 0;
  bool _disposed = false, loading = false, saving = false, openingChat = false;
  String? error;
  OrderData? customer, report;
  ShopOrdersController get orders => owner.orders;
  bool get active => !_disposed && epoch == orders.epoch && orders.enabled;
  bool get process => active && orders.can('ecommerce_process');
  bool get canChat => process && customer?['account_type'] == 'account';
  bool get credit =>
      active && orders.w.shopSubscribed && orders.can('customers');
  bool get canLink => credit && customer?['credit_customer_id'] == null;
  String get path => '$buyerBase/${Uri.encodeComponent(key)}';
  late final history = BuyerResults(orders, '$path/history', historyDefaults);
  BuyerProfile(this.owner, this.key) : epoch = owner.orders.epoch;
  void _notify() {
    if (active) {
      notifyListeners();
      owner.changed();
    }
  }

  Future<void> refresh() async {
    if (!active || saving) return;
    await Future.wait([load(), history.refresh()]);
  }

  Future<void> load() async {
    if (!active || saving) return;
    final revision = ++_revision;
    loading = true;
    error = null;
    _notify();
    try {
      final result = await orders.read(path);
      if (!active || revision != _revision) return;
      final row = result['customer'];
      if (row is! OrderData ||
          row['customer_key'] != null && row['customer_key'] != key) {
        throw const ApiException('Customer unavailable.');
      }
      customer = row;
      report = result['report'] as OrderData?;
    } catch (e) {
      if (active && revision == _revision) error = e.toString();
    } finally {
      if (active && revision == _revision) {
        loading = false;
        _notify();
      }
    }
  }

  Future<void> save({required bool block, required OrderData payload}) async {
    if (!active ||
        loading ||
        saving ||
        customer == null ||
        !(block ? process : canLink)) {
      throw const ApiException('This action is unavailable for your account.');
    }
    saving = true;
    _notify();
    try {
      final result = await orders.w.auth.api.request(
        '$path/${block ? 'block' : 'credit-contact'}',
        method: block ? 'PUT' : 'POST',
        body: payload,
      );
      orders.guard(epoch);
      if (block && owner.directory.started) {
        unawaited(owner.directory.refresh());
      }
      if (!block) owner.contactChanged();
      if (!active) return;
      if (result is! OrderData || result['customer'] is! OrderData) {
        throw const ApiException('Customer unavailable.');
      }
      customer = result['customer'];
      error = null;
    } finally {
      if (active) {
        saving = false;
        _notify();
      }
    }
  }

  Future<String?> chat() async {
    if (!canChat || openingChat || saving) return null;
    openingChat = true;
    _notify();
    try {
      final result = await orders.w.auth.api.request(
        '$path/chat',
        method: 'POST',
        body: {},
      );
      orders.guard(epoch);
      final uuid = result is OrderData ? (result['thread']?['uuid']) : null;
      if (uuid is! String || !RegExp(r'^[a-fA-F0-9-]{36}$').hasMatch(uuid)) {
        throw const ApiException('Chat is unavailable.');
      }
      return active ? uuid : null;
    } finally {
      if (active) {
        openingChat = false;
        _notify();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    history.list.dispose();
    super.dispose();
  }
}
