import 'dart:async';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';

import '../../core/network/api_client.dart';
import '../purchases/purchase_documents.dart' show csvCell;
import '../sell/sale_models.dart';
import 'customer_controller.dart';
import 'order_controller.dart';
import 'order_documents.dart';

const reviewDefaults = {
  'type': '',
  'rating': '',
  'reply_status': '',
  'content': '',
  'date_from': '',
  'date_to': '',
  'preset': 'all',
  'sort': 'newest',
};
const _blankPeriod = {
  'currency': '',
  'date_from': '',
  'date_to': '',
  'preset': 'custom',
};

class ShopInsights extends ChangeNotifier {
  final ShopOrdersController orders;
  late final reviews = BuyerResults(
    orders,
    reviewBase,
    reviewDefaults,
    maxRefreshPageSize: 50,
  );
  VoidCallback? openReviewFilters;
  int _revision = 0;
  late int _epoch;
  OrderData? report;
  String? error;
  bool loading = false;
  Map<String, String> period = _blankPeriod;
  Map<String, String>? original;
  Map<String, String> _requested = _blankPeriod;
  List<String> get currencies => {
    ...?(report?['currencies'] as List?)?.whereType<String>(),
    if (report?['currency'] != null) report!['currency'] as String,
  }.toList();
  ShopInsights(this.orders) {
    _epoch = orders.epoch;
    orders.addListener(_sync);
  }
  void _sync() {
    if (_epoch == orders.epoch) return;
    _epoch = orders.epoch;
    _revision++;
    reviews.reset();
    report = null;
    error = null;
    loading = false;
    period = _requested = _blankPeriod;
    original = null;
    notifyListeners();
  }

  Future<void> load([Map<String, String>? filters]) async {
    if (!orders.enabled) return;
    final ticket = ++_revision;
    _requested = Map.of(filters ?? _requested);
    final query = Map.of(_requested)
      ..remove('preset')
      ..removeWhere((k, v) => v.isEmpty);
    final retrying = error != null;
    loading = true;
    error = null;
    // During first build the page already renders its skeleton.
    if (report != null || filters != null || retrying) notifyListeners();
    try {
      final data = await orders.read(
        '/shop-admin/report?${Uri(queryParameters: {'analytics': '1', ...query}).query}',
      );
      if (ticket != _revision) return;
      if (data['summary'] is! OrderData ||
          data['currency'] is! String ||
          data['date_from'] is! String ||
          data['date_to'] is! String) {
        throw const ApiException('Invalid shop report.');
      }
      report = data;
      period = {
        for (final k in ['currency', 'date_from', 'date_to'])
          k: data[k] as String,
        'preset': _requested['preset'] ?? 'custom',
      };
      original ??= Map.of(period);
    } catch (e) {
      if (ticket == _revision) error = e.toString();
    } finally {
      if (ticket == _revision) {
        loading = false;
        notifyListeners();
      }
    }
  }

  Future<void> saveReply(int id, String text) async {
    if (!orders.can('ecommerce_process')) {
      throw const ApiException(
        'You do not have permission to reply to reviews.',
      );
    }
    final ticket = orders.epoch;
    final r = await orders.w.auth.api.request(
      '$reviewBase/$id/reply',
      method: 'PUT',
      body: {'reply': text.trim()},
    );
    orders.guard(ticket);
    if (r is! OrderData || !r.containsKey('reply')) {
      throw const ApiException('Reply was not confirmed.');
    }
    orders.taskChanges.value++;
    if (!reviews.started) return;
    final list = reviews.list;
    final status = reviews.filters['reply_status'];
    final replied = (r['reply'] ?? '').toString().isNotEmpty;
    if (list.loading ||
        list.refreshing ||
        status == 'replied' && !replied ||
        status == 'unreplied' && replied) {
      unawaited(reviews.refresh());
    } else {
      list.replaceItems([
        for (final row in list.items)
          if (row['id'] == id)
            {...row, 'reply': r['reply'], 'replied_at': r['replied_at']}
          else
            row,
      ]);
    }
  }

  Future<String?> export({required bool analytics}) async {
    final ticket = orders.epoch;
    orders.guard(ticket);
    final Uint8List bytes;
    if (analytics) {
      if (report == null || loading) return null;
      bytes = shopReportCsv(report!);
    } else {
      final result = await ordersCsv(reviews.query, (path) {
        orders.guard(ticket);
        return orders.read(path);
      }, path: reviewBase);
      if (result.count == 0) return 'No matching reviews to export.';
      bytes = result.bytes;
    }
    orders.guard(ticket);
    final name = analytics ? 'shop-report' : 'shop-reviews';
    final target = await FilePicker.saveFile(
      fileName:
          '$name-${DateTime.now().toIso8601String().split('T').first}.csv',
      bytes: bytes,
      mimeType: 'text/csv',
    );
    return target == null ? null : 'CSV saved.';
  }

  @override
  void dispose() {
    _revision++;
    orders.removeListener(_sync);
    reviews.list.dispose();
    super.dispose();
  }
}

String reportNumber(dynamic value) {
  final parts = saleNumber(value)
      .toStringAsFixed(2)
      .replaceFirst(RegExp(r'\.?0{1,2}$'), '')
      .split('.');
  parts[0] = parts.first.replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
    (m) => '${m[1]},',
  );
  return parts.join('.');
}

double? reportChange(dynamic value, dynamic old, {bool rate = false}) {
  final current = saleNumber(value), previous = saleNumber(old);
  return rate
      ? current - previous
      : previous == 0
      ? null
      : (current - previous) / previous * 100;
}

bool validShopPeriod(String from, String to) {
  final first = DateTime.tryParse('${from}T00:00:00Z'),
      last = DateTime.tryParse('${to}T00:00:00Z');
  if (first == null || last == null) return false;
  final days = last.difference(first).inDays;
  return days >= 0 && days < 366;
}

Uint8List shopReportCsv(OrderData report) {
  final output = StringBuffer(
    '\ufeffsection,metric,item,value,unit,date from,date to,timezone\r\n',
  );
  final currency = report['currency'];
  void add(
    String section,
    String metric,
    dynamic value, [
    dynamic unit = 'count',
    dynamic item = '',
  ]) {
    final prev = section == 'Previous period';
    output.write(
      [
        section,
        metric,
        item,
        value ?? 0,
        unit,
        report[prev ? 'previous_from' : 'date_from'],
        report[prev ? 'previous_to' : 'date_to'],
        report['timezone'],
      ].map(csvCell).join(','),
    );
    output.write('\r\n');
  }

  for (final section in ['summary', 'previous']) {
    for (final entry in (report[section] as OrderData? ?? {}).entries) {
      final metric = entry.key;
      final money = const {
        'sales',
        'average_order_value',
        'paid_order_value',
        'refund_pending',
        'refunded',
      }.contains(metric);
      add(
        section == 'summary' ? 'Summary' : 'Previous period',
        metric,
        entry.value,
        money
            ? currency
            : metric.endsWith('_rate')
            ? 'percent'
            : 'count',
      );
    }
  }
  for (final day in orderRows(report['trend'])) {
    add('Daily trend', 'completed sales', day['sales'], currency, day['date']);
    add('Daily trend', 'completed orders', day['orders'], 'count', day['date']);
  }
  for (final item in orderRows(report['top_products'])) {
    add('Top products', 'sales', item['sales'], currency, item['name']);
    add(
      'Top products',
      'quantity',
      item['quantity'],
      item['unit_name'],
      item['name'],
    );
  }
  for (final (key, label, field) in [
    ('outcomes', 'Order outcomes', 'orders'),
    ('origins', 'Order origins', 'orders'),
    ('buyers', 'Buyers', 'buyers'),
    ('fulfillment', 'Fulfillment', 'orders'),
    ('segments', 'Customer segments', 'buyers'),
  ]) {
    for (final row in orderRows(report[key])) {
      add(label, field, row[field], 'count', row['name'] ?? row['status']);
      if (row['spend'] != null) {
        add(label, 'historical spend', row['spend'], currency, row['name']);
      }
    }
  }
  add(
    'Payment status',
    'prepaid awaiting fulfillment',
    report['prepaid'],
    currency,
  );
  for (final row in orderRows(report['follow_up'])) {
    add(
      'Inactive repeat buyers',
      'purchases',
      row['purchases'],
      'count',
      row['name'],
    );
    add(
      'Inactive repeat buyers',
      'historical spend',
      row['spend'],
      currency,
      row['name'],
    );
  }
  return Uint8List.fromList(utf8.encode(output.toString()));
}
