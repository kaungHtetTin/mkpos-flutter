import '../../core/network/request_id.dart';

import 'dart:async';

import 'package:flutter/widgets.dart' hide Row;

import '../../core/network/api_client.dart';
import '../sell/sale_models.dart';
import '../workspace/workspace_controller.dart';
import 'offline_store.dart';
import 'offline_receipt.dart';

class OfflinePos with WidgetsBindingObserver {
  OfflinePos(
    this.workspace,
    this.store,
    this.changed,
    this.posted,
    this.initialSellData,
  ) : identity = workspace.identity,
      scope = accountScope(workspace.auth.api, workspace.auth.session!);
  final WorkspaceController workspace;
  final OfflineStore store;
  final String identity, scope;
  final VoidCallback changed, posted;
  final Future<({Row settings, List<String> categories})?> Function()
  initialSellData;
  ApiClient get api => workspace.auth.api;
  bool get offline => workspace.auth.offline;
  bool get current =>
      !_closed && workspace.identity == identity && workspace.allowed('/sell');
  bool get authorized =>
      current && offlineAuthorized(workspace.auth.session!, workspace.config);
  bool get canSync =>
      current &&
      (workspace.auth.session!.user['role'] == 'owner' ||
          (workspace.config['action_permissions'] ??
                  workspace.auth.session!.data['action_permissions'] ??
                  [])
              .contains('sales.create'));
  bool get ready => authorized && catalog.isNotEmpty;
  bool loading = true,
      downloading = false,
      syncing = false,
      _closed = false,
      _checking = false,
      _saving = false;
  String? message;
  int? sending;
  final downloadProgress = ValueNotifier<int>(0);
  int get downloaded => downloadProgress.value;
  Timer? _timer, _dirty;
  StreamSubscription<bool>? _network;
  final catalog = <Object, Row>{};
  Row settings = {};
  List<String> categories = [];
  List<Row> sales = [];
  int count(String status) => sales.where((r) => state(r) == status).length;
  String state(Row r) => r['id'] == sending ? 'syncing' : r['status'];
  int get waiting => count('pending') + count('failed') + count('syncing');
  late final Future<void> initialized;
  void start() {
    WidgetsBinding.instance.addObserver(this);
    initialized = _open(offline ? workspace.auth.restoringCatalog : null);
  }

  void _emit() {
    if (current) changed();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !loading) unawaited(reconnect());
  }

  void _schedule() {
    _timer?.cancel();
    if (!current) return;
    _timer = Timer(
      Duration(seconds: offline || waiting > 0 ? 15 : 60),
      () async {
        if (WidgetsBinding.instance.lifecycleState ==
            AppLifecycleState.resumed) {
          await reconnect();
        }
        _schedule();
      },
    );
  }

  Future<void> _open(Row? restoredCatalog) async {
    try {
      final rows = await store.invoices(scope);
      if (!current) return;
      sales = rows;
      final data = restoredCatalog ?? await store.read(scope, 'catalog');
      if (!current) return;
      if (data != null) _use(data);
    } catch (_) {
      message = 'Cannot read offline storage. Reopen the app before making offline sales.';
      _emit();
      return;
    }
    if (!current) return;
    loading = false;
    _network = store.networkChanges.listen(
      (online) {
        if (!current) return;
        if (!online) {
          disconnect();
        } else if (offline) {
          unawaited(reconnect());
        }
      },
      onError: (Object _) {
        /* The periodic API check remains active. */
      },
    );
    _emit();
    _schedule();
    if (!offline) {
      if (workspace.error != null) {
        disconnect();
        return;
      }
      await sync();
      if (!authorized || offline) return;
      // Give the landing route priority over the full 500-row background pages.
      // Never block the local queue or cached checkout on the online catalog.
      await WidgetsBinding.instance.endOfFrame;
      if (!authorized || offline) return;
      final initial = await initialSellData();
      if (authorized && !offline) await download(initial: initial);
    }
  }

  List<Row>? _byName;
  void _use(Row data) {
    _byName = null;
    settings = data['settings'];
    categories = List<String>.from(data['categories']);
    catalog.clear();
    for (final row in (data['products'] as List).cast<Row>()) {
      if (row['is_active'] != false && row['id'] != null) {
        catalog[row['id']] = row;
      }
    }
  }

  void invalidate() {
    if (offline || !current) return;
    _dirty?.cancel();
    _dirty = Timer(const Duration(seconds: 2), () {
      if (downloading || syncing || loading) {
        invalidate();
        return;
      }
      unawaited(download());
    });
  }

  Future<void> download({
    ({Row settings, List<String> categories})? initial,
  }) async {
    if (!authorized || offline || downloading || loading || syncing) return;
    _dirty?.cancel();
    downloading = true;
    downloadProgress.value = 0;
    _emit();
    try {
      final session = workspace.auth.session!, config = workspace.config;
      final token = await api.tokens.read();
      if (token == null || !authorized || offline) return;
      Future<Object?> get(String path) => api.request(
        path,
        accessToken: token,
        requestTimeout: const Duration(seconds: 30),
      );
      final meta = initial == null
          ? await Future.wait([get('/settings'), get('/categories')])
          : <Object?>[initial.settings, initial.categories];
      if (meta[0] is! Row || meta[1] is! List) throw const FormatException();
      final products = <Object, Row>{};
      while (authorized && !offline) {
        final page = await get(
          '/products?with_total=true&limit=500&offset=$downloaded',
        );
        if (!authorized || offline) return;
        final rows = (page is Map ? page['items'] : page) as List;
        final total = page is Map ? page['total'] as int? : null;
        for (final r in rows.cast<Row>()) {
          if (r['id'] == null || products.containsKey(r['id'])) {
            throw const FormatException();
          }
          products[r['id']] = r;
        }
        downloadProgress.value += rows.length;
        if (total == null ? rows.length < 500 : downloaded >= total) break;
        if (rows.isEmpty || downloaded >= 50000) throw const FormatException();
      }
      if (!authorized || offline) return;
      final data = <String, dynamic>{
        'products': products.values.toList(),
        'settings': meta[0],
        'categories': (meta[1] as List).map((e) => e.toString()).toList(),
      };
      await store.write(scope, 'catalog', data);
      if (!authorized ||
          offline ||
          token != await api.tokens.read() ||
          !current) {
        return;
      }
      await store.authorize(api, session, config, token);
      if (!authorized || offline) return;
      _use(data);
      message = null;
    } catch (e) {
      if (!current) return;
      message = 'Could not refresh offline products. Pull down to retry.';
      if (connectionFailure(e)) disconnect();
    } finally {
      downloading = false;
      _emit();
    }
  }

  void disconnect() {
    if (!ready || offline) return;
    workspace.auth.disconnected(workspace.config);
    _schedule();
    _emit();
  }

  Future<void> reconnect({bool force = false}) async {
    if (!current || _checking || _saving || syncing || loading) return;
    _checking = true;
    try {
      final wasOffline = offline;
      if (wasOffline || force || workspace.error != null) {
        await workspace.refresh();
        if (!current ||
            offline ||
            workspace.error != null ||
            workspace.auth.error != null) {
          disconnect();
          return;
        }
      } else {
        await api.checkHealth();
      }
      if (!current) return;
      await sync();
      if ((wasOffline || force || !ready) && !offline) await download();
    } catch (e) {
      if (connectionFailure(e)) disconnect();
    } finally {
      _checking = false;
      _schedule();
      _emit();
    }
  }

  Future<bool> checkBeforePayment() async {
    if (offline) return true;
    try {
      await api
          .request(
            '/health',
            authenticated: false,
            requestTimeout: const Duration(seconds: 4),
          )
          .then((result) {
            if (result is! Map || result['ok'] != true) {
              throw const ApiException('Server unavailable.');
            }
          });
      return current && !offline;
    } catch (e) {
      if (connectionFailure(e)) disconnect();
      return false;
    }
  }

  Row page(Map<String, String> query) {
    if (!ready) {
      throw const ApiException('Connect to download the offline catalog.');
    }
    final q = (query['q'] ?? '').trim().toLowerCase();
    final category = query['category'] ?? '';
    // The catalog is replaced atomically. Sort it once per version instead
    // of repeating the same sort on every keystroke and page.
    final sorted = _byName ??= (catalog.values.toList()
      ..sort((a, b) {
        final cmp = a['name'].toString().toLowerCase().compareTo(
          b['name'].toString().toLowerCase(),
        );
        return cmp == 0 ? (a['id'] as int).compareTo(b['id']) : cmp;
      }));
    final ordered = query['sort'] == 'name_desc' ? sorted.reversed : sorted;
    final matches = category.isEmpty && q.isEmpty
        ? ordered
        : ordered
              .where(
                (r) =>
                    (category.isEmpty || r['category'] == category) &&
                    (q.isEmpty ||
                        ['name', 'barcode', 'sku', 'category'].any(
                          (key) => (r[key] ?? '')
                              .toString()
                              .toLowerCase()
                              .contains(q),
                        )),
              )
              .toList();

    return {
      'total': matches.length,
      'items': matches
          .skip(int.parse(query['offset'] ?? '0'))
          .take(int.parse(query['limit'] ?? '20'))
          .map(stock)
          .toList(),
    };
  }

  Row stock(Row product) {
    var left = saleNumber(product['stock']);
    for (final row in sales.where((r) => r['status'] != 'synced')) {
      for (final item in row['payload']['items']) {
        if (item['product_id'] == product['id']) {
          left -=
              saleNumber(item['quantity']) + saleNumber(item['foc_quantity']);
        }
      }
    }
    return {...product, 'stock': left};
  }

  Row barcode(String code) {
    final p = catalog.values
        .where(
          (r) => r['barcode']?.toString().toLowerCase() == code.toLowerCase(),
        )
        .firstOrNull;
    if (!ready || p == null) {
      throw const ApiException('Product not found in offline products.');
    }
    return stock(p);
  }

  Row receipt(Row sale) =>
      offlineReceipt(sale, settings, workspace.auth.session!.business);
  Future<Row> save(
    List<SaleLine> cart,
    SaleTotals totals,
    String payment,
  ) async {
    if (!offline || !ready || !canSync || loading || _saving || cart.isEmpty) {
      throw const ApiException(
        'Offline sale unavailable. Connect and refresh products.',
      );
    }
    final methods = (settings['payment_methods'] ?? 'Cash')
        .toString()
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty && s.toLowerCase() != 'credit');
    if (!(methods.isEmpty ? ['Cash'] : methods).contains(payment)) {
      throw const ApiException('Choose a cached payment method.');
    }
    final items = <Row>[];
    for (final line in cart) {
      final product = catalog[line.id];
      if (product == null ||
          line.quantity <= 0 ||
          !line.quantity.isFinite ||
          !line.free.isFinite ||
          line.free < 0 ||
          line.unitPrice <= 0 ||
          productPrice(product, line.priceType) != line.unitPrice) {
        throw const ApiException(
          'Check cached prices and quantities. FOC-only lines require a connection.',
        );
      }
      final revenue = totals.subtotal == 0
          ? 0
          : line.lineTotal * totals.total / totals.subtotal;
      if (['1', 'true'].contains(settings['admin_pin_set'].toString()) &&
          (product['cost'] == null ||
              revenue + 0.0005 <
                  (line.quantity + line.free) * saleNumber(product['cost']))) {
        throw const ApiException(
          'Admin authorization requires a connection. Check discount and free quantities.',
        );
      }
      items.add({...line.toPayload(), 'product_name': product['name']});
    }
    if (items
            .fold<double>(
              0,
              (sum, r) =>
                  sum + saleNumber(r['quantity']) * saleNumber(r['unit_price']),
            )
            .round() !=
        totals.subtotal) {
      throw const ApiException('Check item prices before saving offline.');
    }
    _saving = true;
    try {
      final id = sales.isEmpty ? 1 : (sales.last['id'] as int) + 1;
      final row = <String, dynamic>{
        'id': id,
        'status': 'pending',
        'scope': scope,
        'payload': {
          'offline_sale_uuid': newRequestId(),
          'offline_created_at': DateTime.now().toUtc().toIso8601String(),
          'items': items,
          'discount': totals.discount,
          'payment_method': payment,
          'payment_type': 'cash',
          'paid_amount': totals.total,
          'customer_id': null,
        },
      };
      final result = receipt(row);
      await store.write(scope, 'sale-$id', row);
      sales.add(row);
      _emit();
      return result;
    } on ApiException {
      rethrow;
    } catch (_) {
      throw const ApiException(
        'Cannot save this invoice on the device. Check storage.',
      );
    } finally {
      _saving = false;
    }
  }

  Future<void> sync({
    Row? retry,
    Future<String?> Function(String)? authorize,
  }) async {
    if (!canSync || syncing || loading || _saving) return;
    if (retry == null && count('pending') == 0) return;
    syncing = true;
    var applied = false;
    message = null;
    _emit();
    try {
      Future<void> patch(Row row, Row fields) async {
        await store.write(scope, 'sale-${row['id']}', {...row, ...fields});
        row.addAll(fields);
      }

      if (retry != null &&
          sales.contains(retry) &&
          retry['status'] == 'failed') {
        await patch(retry, {'status': 'pending', 'error': null});
      }
      if (offline || !canSync) return;
      final token = await api.tokens.read();
      if (token == null) return;
      for (final row in sales.where((r) => r['status'] == 'pending').toList()) {
        if (!canSync ||
            offline ||
            row['scope'] != scope ||
            token != await api.tokens.read() ||
            !current) {
          break;
        }
        sending = row['id'];
        _emit();
        Object? result;
        try {
          Future<Object?> send([String? pin]) => api.request(
            '/sales/offline-sync',
            method: 'POST',
            accessToken: token,
            body: {...row['payload'] as Row, 'authorization_pin': ?pin},
            requestTimeout: const Duration(seconds: 30),
          );
          try {
            result = await send();
          } on ApiException catch (e) {
            if (e.payload?['code'] != 'admin_pin_required' ||
                authorize == null ||
                !canSync ||
                offline) {
              rethrow;
            }
            final pin = await authorize(e.message);
            if (pin == null ||
                !canSync ||
                offline ||
                token != await api.tokens.read() ||
                !current) {
              rethrow;
            }
            result = await send(pin);
          }
        } on ApiException catch (e) {
          if (!current) return;
          final rejected =
              [404, 409, 422].contains(e.status) ||
              e.payload?['code'] == 'admin_pin_required';
          await patch(row, {
            'status': rejected ? 'failed' : 'pending',
            'error': e.message,
            'failure_code': e.payload?['code'],
            'failure_fields': e.payload?['errors'] is Map
                ? (e.payload!['errors'] as Map).keys.toList()
                : [],
          });
          if (rejected) continue;
          message = e.message;
          if (connectionFailure(e)) disconnect();
          break;
        }
        if (result is! Map || result['id'] == null) {
          message = 'Unconfirmed sync. This invoice will be checked again.';
          break;
        }
        await patch(row, {
          'status': 'synced',
          'receipt_no': result['receipt_no'],
          'server_id': result['id'],
          'error': null,
        });
        if (!current) return;
        applied = true;
      }
    } catch (_) {
      message = 'Sync interrupted. Pull down to retry.';
    } finally {
      sending = null;
      syncing = false;
      if (applied && current) {
        posted();
        invalidate();
      }
      _emit();
    }
  }

  void dispose() {
    _closed = true;
    downloadProgress.dispose();
    unawaited(_network?.cancel());
    _timer?.cancel();
    _dirty?.cancel();
    WidgetsBinding.instance.removeObserver(this);
  }
}
