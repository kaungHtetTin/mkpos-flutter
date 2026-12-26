part of 'sell_controller.dart';

extension HeldSales on SellController {
  String get _key => WorkStore.key(workspace.workScope, 'held');
  bool get editable =>
      enabled && !saving && !holding && !uncertain && !priceBusy;
  String get _activeKey => WorkStore.key(workspace.workScope, 'activeCart');
  String get _quickKey => WorkStore.key(workspace.workScope, 'shortcuts');
  Map<String, dynamic> _snapshot() => {
    'items': [for (final line in cart) line.toPayload()],
    'total': totals.total,
    'customer': customer,
    'discount': discount,
    'type': priceType,
    'method': paymentMethod,
    if (operationId != null) 'operation': operationId,
  };
  Future<void> _persistCart({bool force = false}) async {
    if (!initialised || !enabled || holding || saving && !force || _disposed) {
      return;
    }
    if (cart.isEmpty && _lastDraft == null) return;
    final signature = cart.isEmpty
        ? null
        : (cart, customer, discount, priceType, paymentMethod, operationId);
    if (!force && signature == _lastDraft) return;
    _lastDraft = signature;
    final data = cart.isEmpty ? null : _snapshot();
    final g = _generation;
    try {
      await WorkStore.write(
        _activeKey,
        data == null
            ? null
            : {...data, 'when': DateTime.now().millisecondsSinceEpoch},
      );
    } catch (_) {
      if (_active(g) && !_storageWarning) {
        _storageWarning = true;
        notice = 'Cart backup unavailable. Keep this sale open.';
        _emit();
      }
    }
  }

  void _saveQuick() {
    WorkStore.write(_quickKey, shortcuts).catchError((Object _) {
      if (!_disposed) {
        notice = 'Draft storage unavailable';
        _emit();
      }
    });
  }

  void favourite(Map p) {
    final key = p['id'].toString();
    final row = shortcuts.putIfAbsent(
      key,
      () => {'id': p['id'], 'name': p['name']},
    );
    row['star'] = row['star'] != true;
    _saveQuick();
    _emit();
  }

  void _recordSales(List<SaleLine> lines) {
    for (final l in lines) {
      final row = shortcuts.putIfAbsent(l.id.toString(), () => {'id': l.id});
      row['name'] = l.name;
      row['count'] = (row['count'] ?? 0) + 1;
      row['time'] = DateTime.now().millisecondsSinceEpoch;
    }
    final old = shortcuts.values.where((r) => r['star'] != true).toList()
      ..sort((a, b) => (b['time'] as int? ?? 0).compareTo(a['time'] ?? 0));
    for (final row in old.skip(100)) {
      shortcuts.remove(row['id'].toString());
    }
    _saveQuick();
  }

  Future<void> quickAdd(dynamic id) async {
    final g = _generation;
    try {
      final product = offline
          ? local!.stock(local!.catalog[id]!)
          : await api.request('/products/$id');
      if (!_active(g) || !editable) return;
      if (product is! Map ||
          product['id'] != id ||
          product['is_active'] == false ||
          product['is_active'] == 0) {
        throw StateError('unavailable');
      }
      add(Map<String, dynamic>.from(product));
    } catch (_) {
      if (_active(g)) {
        notice = 'Product unavailable. Refresh the catalog.';
        _emit();
      }
    }
  }

  Future<void> loadHeld() async {
    final g = _generation;
    final activeKey = _activeKey, heldKey = _key, quickKey = _quickKey;
    try {
      final data = await Future.wait([
        WorkStore.read(heldKey),
        WorkStore.read(activeKey),
        WorkStore.read(quickKey),
      ]);
      if (!_active(g) || holding || held.isNotEmpty) return;
      final [rows, draft, quick] = data;
      if (quick is Map) {
        shortcuts.addAll(quick.cast<String, Map<String, dynamic>>());
      }
      if (rows is List) held.addAll(rows.cast<Map<String, dynamic>>());
      if (draft is Map &&
          (draft['items'] as List).isNotEmpty &&
          !held.any((e) => e['when'] == draft['when'])) {
        held.insert(0, {...Map<String, dynamic>.from(draft), 'auto': true});
        await WorkStore.write(heldKey, held);
        if (!_active(g)) return;
        if (_lastDraft == null) await WorkStore.write(activeKey, null);
      }
      if (_active(g)) _emit();
    } catch (_) {
      if (_active(g)) {
        notice = 'Could not load held sales.';
        _emit();
      }
    }
  }

  Future<void> forgetHeld(Map<String, dynamic> row) async {
    final g = _generation;
    final next = [...held]..remove(row);
    await WorkStore.write(_key, next);
    if (_active(g)) {
      held.remove(row);
      _emit();
    }
  }

  Future<bool> hold({String name = ''}) async {
    if (!editable || cart.isEmpty) return false;
    final g = _generation;
    final entry = <String, dynamic>{
      ..._snapshot(),
      'when': DateTime.now().millisecondsSinceEpoch,
      if (name.trim().isNotEmpty) 'label': name.trim(),
    };
    holding = true;
    _emit();
    try {
      final rows = await WorkStore.read(_key);
      if (!_active(g)) return false;
      final next = [entry, ...?(rows as List?)?.cast<Map<String, dynamic>>()];
      await WorkStore.write(_key, next);
      if (!_active(g)) return false;
      held
        ..clear()
        ..addAll(next);
      holding = false;
      newSale();
      return true;
    } catch (_) {
      if (_active(g)) notice = 'Could not hold sale. Cart unchanged.';
      return false;
    } finally {
      if (_active(g)) {
        holding = false;
        _emit();
      }
    }
  }

  Future<bool> resumeHeld(
    Map<String, dynamic> entry,
    Future<bool> Function(List<SaleLine>) review,
  ) async {
    if (entry['operation'] != null ||
        !editable ||
        cart.isNotEmpty ||
        !held.contains(entry)) {
      return false;
    }
    final g = _generation, wasOffline = offline;
    holding = true;
    _emit();
    try {
      final type = entry['type'] as String;
      final lines = <SaleLine>[], changes = <SaleLine>[];
      if (!priceTypes.contains(type) || offline && entry['customer'] != null) {
        throw StateError('Unavailable');
      }
      final items = entry['items'] as List;
      for (var i = 0; i < items.length; i += 4) {
        final current = await Future.wait(
          items.skip(i).take(4).map((item) async {
            final id = item['product_id'];
            if (offline) {
              final pos = local;
              if (pos == null || !pos.ready || !pos.catalog.containsKey(id)) {
                throw StateError('Unavailable');
              }
              return pos.stock(pos.catalog[id]!);
            }
            return Map<String, dynamic>.from(
              await api.request('/products/$id') as Map,
            );
          }),
        );
        if (!_active(g)) return false;
        if (offline != wasOffline) throw StateError('Network changed');
        for (final p in current) {
          final item = items[lines.length];
          final price = productPrice(p, type);
          if (p['id'] != item['product_id'] ||
              p['is_active'] == false ||
              p['is_active'] == 0 ||
              price <= 0) {
            throw StateError('Unavailable');
          }
          final line = SaleLine(
            product: p,
            priceType: type,
            unitPrice: price,
            quantity: saleNumber(item['quantity']),
            free: saleNumber(item['foc_quantity']),
          );
          lines.add(line);
          if (line.overStock || price.round() != item['unit_price']) {
            changes.add(line);
          }
        }
      }
      if (changes.isNotEmpty && !await review(changes)) return false;
      if (!_active(g) || cart.isNotEmpty || !held.contains(entry)) return false;
      if (offline != wasOffline) throw StateError('Network changed');
      final next = [...held]..remove(entry);
      await WorkStore.write(_key, next.isEmpty ? null : next);
      if (!_active(g)) return false;
      held.remove(entry);
      cart = lines;
      customer = entry['customer'];
      priceType = type;
      paymentMethod = paymentMethods.contains(entry['method'])
          ? entry['method']
          : paymentMethods.first;
      discount = entry['discount'];
      paidAmount = '';
      notice = null;
      receipt = null;
      fieldErrors = {};
      return true;
    } catch (_) {
      if (_active(g)) {
        notice = 'Could not verify the held sale. Connect and retry.';
      }
      return false;
    } finally {
      if (_active(g)) {
        holding = false;
        _emit();
      }
    }
  }
}
