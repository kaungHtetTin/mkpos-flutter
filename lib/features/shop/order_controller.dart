import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:timezone/data/latest.dart' as zones;
import 'package:timezone/timezone.dart' as tz;

import '../../core/network/api_client.dart';
import '../../core/network/paged_controller.dart';
import '../sell/sale_models.dart';
import '../workspace/workspace_controller.dart';

typedef OrderData = Map<String, dynamic>;
const reviewBase = '/shop-admin/reviews';
const orderBase = '/shop-admin/orders';
const orderDefaults = {
  'status': '',
  'payment_status': '',
  'date_from': '',
  'date_to': '',
  'requests': '0',
  'sort': 'newest',
  'preset': 'all',
};
const orderStates = [
  'pending',
  'accepted',
  'packing',
  'ready_for_pickup',
  'dispatched',
  'return_pending',
  'completed',
  'cancelled',
  'expired',
];
const paymentStates = [
  'unpaid',
  'proof_submitted',
  'paid',
  'refund_pending',
  'refunded',
];
const orderActions = {
  'accepted': 'Accept order',
  'packing': 'Start packing',
  'ready_for_pickup': 'Ready for pickup',
  'dispatched': 'Dispatch order',
  'completed': 'Complete order',
  'cancelled': 'Cancel order',
  'return_pending': 'Record failed delivery',
  'reopen': 'Reopen for payment review',
  'confirm': 'Approve full payment',
  'reject': 'Reject proof',
  'refund': 'Record full refund',
};
const _transitions = {
  'pending': ['accepted', 'cancelled'],
  'accepted': ['packing', 'cancelled'],
  'packing': ['ready_for_pickup', 'dispatched', 'cancelled'],
  'ready_for_pickup': ['completed', 'cancelled'],
  'dispatched': ['completed', 'return_pending'],
  'return_pending': ['cancelled'],
};
List<OrderData> orderRows(dynamic data) =>
    data is List ? data.whereType<OrderData>().toList() : [];
String orderRef(Map row) => row['reference'] ?? '#${row['id']}';
String orderBuyer(Map row) => '${row['customer_name'] ?? ''}'.trim().isEmpty
    ? 'Guest customer'
    : row['customer_name'].toString().trim();
String orderMoney(Map row, [Object? value]) =>
    saleMoney(saleNumber(value ?? row['total']), row['currency'] ?? 'Ks');
String prettyOrder(Object? value) {
  final s = (value ?? '').toString().replaceAll('_', ' ');
  return s.isEmpty ? '—' : '${s[0].toUpperCase()}${s.substring(1)}';
}

bool reviewable(Map r) =>
    r['status'] == 'pending' ||
    r['type'] == 'return' && r['status'] == 'approved';
bool saleReversed(Map row) => const [true, 1, '1'].contains(row['sale_voided']);
bool closedOrder(Map row) => ['expired', 'cancelled'].contains(row['status']);
String actionLabel(Map row, String action) =>
    action == 'confirm' && closedOrder(row)
    ? 'Record payment for refund'
    : orderActions[action] ?? 'Order action';

List<String> availableActions(Map row, bool Function(String) can) {
  final status = row['status'], payment = row['payment_status'];
  final manual = (row['payment_method']?['provider'] ?? 'manual') == 'manual';
  return [
    if (can('ecommerce_process')) ...[
      for (final key in _transitions[status] ?? const <String>[])
        if ((key != 'ready_for_pickup' || row['fulfillment'] == 'pickup') &&
            (!['dispatched', 'return_pending'].contains(key) ||
                row['fulfillment'] == 'delivery'))
          key,
      if (status == 'expired' && payment == 'proof_submitted') 'reopen',
    ],
    if (manual && can('ecommerce_payments')) ...[
      if (!closedOrder(row) &&
              status != 'completed' &&
              ['unpaid', 'proof_submitted'].contains(payment) ||
          closedOrder(row) && payment == 'proof_submitted')
        'confirm',
      if (payment == 'proof_submitted') 'reject',
    ],
    if (manual && can('ecommerce_refunds') && payment == 'refund_pending')
      'refund',
  ];
}

class ShopOrdersController extends ChangeNotifier {
  void Function(String, String)? prepareChat;
  final WorkspaceController w;
  final VoidCallback onPosted;
  ValueChanged<OrderData>? onOrderChanged;

  // A profile opened from an order can lead to a different order.
  // Restore the first record when the history detail is popped.
  void restoreDetail(OrderData previous) {
    if (!enabled || saving || previous['id'] == id) return;
    _request++;
    detail = previous;
    id = previous['id'];
    error = null;
    loading = false;
    notifyListeners();
  }

  final attention = ValueNotifier(0);
  final taskChanges = ValueNotifier(0);
  int? _cursor, _eventCursor;
  int _activityRevision = 0;

  // Only the foreground Orders toolbar checks for changes. Forms keep
  // their snapshot until the user saves, cancels or refreshes.
  Future<void> refreshActivity({
    bool poll = false,
    bool Function()? active,
    int? openId,
  }) async {
    if (!enabled ||
        poll && (loading || saving || list.loading || list.refreshing)) {
      return;
    }
    final revision = ++_activityRevision;
    final query = poll && _cursor != null && _eventCursor != null
        ? '?after_id=$_cursor&after_event_id=$_eventCursor'
        : '';
    try {
      final result = await read('/shop-admin/order-notifications$query');
      if (revision != _activityRevision || active?.call() == false) return;
      _cursor = result['cursor'] as int?;
      _eventCursor = result['event_cursor'] as int?;
      attention.value = int.tryParse('${result['action_required_count']}') ?? 0;
      final updates = orderRows(result['changes']);
      if (!poll ||
          !started ||
          updates.isEmpty && orderRows(result['items']).isEmpty) {
        return;
      }
      unawaited(list.refreshLoaded());
      if (openId != null &&
          id == openId &&
          updates.any((e) => e['order_id'] == id) &&
          !saving &&
          !loading) {
        await load(openId, force: true);
      }
    } catch (_) {
      // The optional badge and event feed must not block order management.
    }
  }

  late final PagedController list = PagedController(
    pageSize: 20,
    maxRefreshPageSize: 100,
    fetch: (q) => read('$orderBase?${Uri(queryParameters: q).query}'),
  );
  ShopOrdersController(this.w, this.onPosted) {
    w.addListener(_sync);
    _sync();
  }
  static bool _zonesReady = false;
  String get timezone => w.auth.session?.business['timezone'] ?? 'Asia/Rangoon';
  tz.Location get location {
    if (!_zonesReady) {
      zones.initializeTimeZones();
      _zonesReady = true;
    }
    try {
      return tz.getLocation(timezone);
    } catch (_) {
      return tz.getLocation('Asia/Yangon');
    }
  }

  DateTime get today => tz.TZDateTime.now(location);
  String date(dynamic raw) {
    if (raw == null || raw == '') return '';
    final s = raw.toString();
    final time = DateTime.tryParse(
      RegExp(r'(?:Z|[+-]\d\d:\d\d)$').hasMatch(s) ? s : '${s}Z',
    );
    if (time == null) return s;
    final d = tz.TZDateTime.from(time, location);
    String pad(int n) => n.toString().padLeft(2, '0');
    return '${pad(d.day)}/${pad(d.month)}/${d.year}, ${pad(d.hour)}:${pad(d.minute)}';
  }

  bool get enabled =>
      !_closed &&
      w.ready &&
      w.allowed('/shop/orders') &&
      w.auth.session != null;
  bool can(String key) =>
      enabled &&
      (w.auth.session?.user['role'] == 'owner' || w.permissions.contains(key));
  bool canAct(Map row, String action) =>
      availableActions(row, can).contains(action) &&
      (action != 'completed' || row['payment_status'] == 'paid');
  bool _closed = false, started = false, saving = false;
  String? _identity;
  int epoch = 0, _request = 0;
  String search = '';
  Map<String, String> filters = Map.of(orderDefaults);
  Map<String, String> get query =>
      {'q': search.trim(), ...filters}..remove('preset');
  int get filterCount => filters.entries
      .where((e) => e.key != 'preset' && e.value != orderDefaults[e.key])
      .length;
  OrderData? detail;
  int? id;
  bool loading = false;
  String? error;
  final _images = <String, Future<Uint8List>>{};
  void _sync() {
    final next = enabled ? w.identity : null;
    if (next == _identity) return;
    _identity = next;
    epoch++;
    _activityRevision++;
    _cursor = _eventCursor = null;
    attention.value = 0;
    _request++;
    started = saving = loading = false;
    detail = null;
    id = null;
    error = null;
    search = '';
    filters = Map.of(orderDefaults);
    _images.clear();
    list.reset();
    notifyListeners();
  }

  void guard(int ticket) {
    if (!enabled || ticket != epoch) {
      throw const ApiException('Account or access changed.');
    }
  }

  Future<OrderData> read(String path) async {
    final ticket = epoch;
    guard(ticket);
    final result = await w.auth.api.request(path);
    guard(ticket);
    if (result is! OrderData) throw const ApiException('Invalid order data.');
    return result;
  }

  Future<Uint8List> image(String path) {
    final chat =
        w.chatAllowed &&
        RegExp(r'^/shop-admin/chat/[a-fA-F0-9-]{36}/messages/\d+/image$')
            .hasMatch(path);
    if (!enabled ||
        !chat &&
            !RegExp(r'^/shop-admin/reviews/[1-9]\d*/photo$').hasMatch(path) &&
            !RegExp(
              r'^/shop-admin/orders/\d+/(?:(?:items|requests)/\d+/photo(?:\?v=[a-fA-F0-9]+)?|proofs/\d+)$',
            ).hasMatch(path) ||
        path.contains('/proofs/') && !can('ecommerce_payments')) {
      throw const ApiException('Image unavailable.');
    }
    if (_images.length >= 32 && !_images.containsKey(path)) {
      _images.remove(_images.keys.first);
    }
    return _images.putIfAbsent(path, () async {
      final ticket = epoch;
      try {
        final value = await w.auth.api.request(path, image: true);
        guard(ticket);
        return value as Uint8List;
      } catch (_) {
        if (ticket == epoch) _images.remove(path);
        rethrow;
      }
    });
  }

  Future<void> reload() {
    started = true;
    return list.reload(parameters: query);
  }

  Future<void> load(int orderId, {bool force = false}) async {
    if (!enabled ||
        saving ||
        id == orderId && !force && (loading || detail != null)) {
      return;
    }
    final request = ++_request;
    if (orderId != id) {
      detail = null;
      id = orderId;
    }
    loading = true;
    error = null;
    notifyListeners();
    try {
      final result = await read('$orderBase/$orderId');
      if (request != _request) return;
      if (result['id'] != orderId) {
        throw const ApiException('Order unavailable.');
      }
      detail = result;
    } catch (e) {
      if (request == _request) error = e.toString();
    } finally {
      if (request == _request) {
        loading = false;
        notifyListeners();
      }
    }
  }

  Future<void> submit(
    OrderData order,
    String command,
    OrderData payload,
  ) async {
    if (saving || loading || !identical(detail, order)) {
      throw const ApiException('Review the latest order before saving.');
    }
    final ticket = epoch;
    guard(ticket);
    saving = true;
    notifyListeners();
    try {
      final result = await w.auth.api.request(
        '$orderBase/${order['id']}/$command',
        method: 'POST',
        body: payload,
      );
      guard(ticket);
      if (result is OrderData &&
          result['id'] == order['id'] &&
          result['items'] is List) {
        // Transition responses omit the photo URLs provided by the detail endpoint.
        final photos = {
          for (final item in orderRows(order['items']))
            item['product_id']: item['photo_url'],
        };
        for (final item in orderRows(result['items'])) {
          item['photo_url'] ??= photos[item['product_id']];
        }
        detail = result;
      } else {
        detail = null;
      }
      onOrderChanged?.call(detail ?? order);
      if (detail == null || detail?['status'] != order['status']) {
        taskChanges.value++;
      }
      unawaited(refreshActivity());
      if (started) unawaited(list.refreshLoaded());
      if (command == 'payments/refund' ||
          command == 'transition' ||
          command == 'reopen' ||
          command.startsWith('requests/')) {
        onPosted();
      }
    } finally {
      if (ticket == epoch) {
        saving = false;
        notifyListeners();
      }
    }
    if (detail == null) await load(order['id'], force: true);
  }

  @override
  void dispose() {
    _closed = true;
    epoch++;
    _request++;
    w.removeListener(_sync);
    list.dispose();
    taskChanges.dispose();
    attention.dispose();
    _images.clear();
    super.dispose();
  }
}
