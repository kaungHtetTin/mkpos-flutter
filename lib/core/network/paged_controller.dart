import 'package:flutter/foundation.dart';

import 'api_client.dart';

/// Bounded endless pagination shared by catalog and choice lists.
class PagedController extends ChangeNotifier {
  final Future<Object?> Function(Map<String, String>) fetch;
  final int pageSize, maxRefreshPageSize;
  List<Map<String, dynamic>> items = [];
  Map<String, String> query = {};
  int? total;
  int offset = 0, _generation = 0;
  bool loading = false, exhausted = false, _disposed = false;
  String? error;
  bool refreshing = false;
  bool _refreshingWindow = false;
  PagedController({
    required this.fetch,
    this.pageSize = 20,
    this.maxRefreshPageSize = 500,
  });
  bool get hasMore => !exhausted;
  void _emit() {
    if (!_disposed) notifyListeners();
  }

  Future<void> reload({
    Map<String, String>? parameters,
    bool preserveItems = false,
  }) {
    ++_generation;
    _refreshingWindow = false;
    if (parameters != null) query = Map.of(parameters);
    refreshing = preserveItems && items.isNotEmpty;
    if (!preserveItems) items = [];
    offset = 0;
    if (!preserveItems) total = null;
    exhausted = false;
    loading = false;
    error = null;
    return loadMore();
  }

  Future<void> loadMore() async {
    if (loading || _refreshingWindow || exhausted || _disposed) return;
    final generation = _generation;
    loading = true;
    error = null;
    _emit();
    try {
      final payload = await fetch({
        ...query,
        'with_total': 'true',
        'limit': '$pageSize',
        'offset': '$offset',
      });
      if (_disposed || generation != _generation) return;
      final rows = payload is Map ? payload['items'] : payload;
      if (rows is! List) {
        throw const ApiException('The server returned an invalid list.');
      }
      final next = rows
          .whereType<Map>()
          .map((row) => Map<String, dynamic>.from(row))
          .toList();
      final byId = {
        if (offset != 0)
          for (final row in items) row['id']: row,
      };
      for (final row in next) {
        if (row['id'] != null) byId[row['id']] = row;
      }
      items = byId.values.toList();
      offset += rows.length;
      if (payload is Map && payload['total'] is num) {
        total = (payload['total'] as num).toInt();
      }
      exhausted =
          rows.isEmpty ||
          (total != null ? offset >= total! : rows.length < pageSize);
    } catch (failure) {
      if (_disposed || generation != _generation) return;
      error = failure is ApiException
          ? failure.message
          : 'Unable to load this list. Please try again.';
    } finally {
      if (!_disposed && generation == _generation) {
        loading = false;
        refreshing = false;
        _emit();
      }
    }
  }

  void replaceItems(List<Map<String, dynamic>> next) {
    items = next;
    _emit();
  }

  /// Refresh the loaded window after a mutation, keeping rows and scroll visible.
  Future<void> refreshLoaded() async {
    final generation = ++_generation;
    final target = items.length < pageSize ? pageSize : items.length;
    _refreshingWindow = true;
    refreshing = true;
    loading = false;
    error = null;
    _emit();
    final next = <Map<String, dynamic>>[];
    var cursor = 0;
    int? count;
    try {
      while (cursor < target) {
        final limit = (target - cursor).clamp(1, maxRefreshPageSize);
        final result = await fetch({
          ...query,
          'with_total': 'true',
          'limit': '$limit',
          'offset': '$cursor',
        });
        if (_disposed || generation != _generation) return;
        final rows = result is Map ? result['items'] : result;
        if (rows is! List) throw const ApiException('Invalid list response.');
        next.addAll(
          rows.whereType<Map>().map((r) => Map<String, dynamic>.from(r)),
        );
        cursor += rows.length;
        count = result is Map && result['total'] is num
            ? (result['total'] as num).toInt()
            : null;
        if (rows.length < limit || (count != null && cursor >= count)) break;
      }
      items = {for (final row in next) row['id']: row}.values.toList();
      total = count;
      offset = cursor;
      exhausted = count != null ? cursor >= count : cursor < target;
    } catch (e) {
      if (!_disposed && generation == _generation) error = e.toString();
    } finally {
      if (!_disposed && generation == _generation) {
        refreshing = false;
        _refreshingWindow = false;
        _emit();
      }
    }
  }

  void reset() {
    refreshing = false;
    _refreshingWindow = false;
    ++_generation;
    items = [];
    offset = 0;
    total = null;
    exhausted = false;
    loading = false;
    error = null;
    _emit();
  }

  @override
  void dispose() {
    _disposed = true;
    ++_generation;
    super.dispose();
  }
}
