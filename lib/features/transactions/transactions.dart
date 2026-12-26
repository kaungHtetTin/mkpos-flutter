import 'package:flutter/foundation.dart' show mapEquals;

import 'dart:async';

import '../../core/network/request_id.dart';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:file_picker/file_picker.dart';

import '../../core/network/api_client.dart';
import '../../core/network/paged_controller.dart';
import '../../core/theme/navigation_theme.dart';
import '../../core/theme/filter_theme.dart';
import '../../core/theme/sell_theme.dart';
import '../../core/ui/mk_ui.dart';
import '../inventory/inventory_controller.dart';
import '../workspace/assistant_shortcut.dart';
import '../workspace/workspace_controller.dart';

import '../inventory/inventory_widgets.dart';
import '../sell/sale_models.dart';
import '../sell/sell_widgets.dart';
import '../sell/sell_overlays.dart';
import '../purchases/purchase_documents.dart';
import '../sell/sell_services.dart';
import '../sell/sell_controller.dart';
part '../finance/controller.dart';
part '../finance/history.dart';
part '../finance/editor.dart';
part '../finance/filters.dart';
part '../finance/reports.dart';
part '../finance/overview.dart';
part '../finance/export.dart';
part '../contacts/controller.dart';
part '../contacts/directory.dart';
part '../contacts/account.dart';
part '../contacts/form.dart';
part '../contacts/documents.dart';
part '../sales/history.dart';
part '../sales/record.dart';
part '../sales/editor.dart';

part '../purchases/history.dart';
part '../purchases/models.dart';
part 'export.dart';
part '../purchases/form.dart';
part '../purchases/presentation.dart';
part 'filter_fields.dart';
part '../purchases/choices.dart';
part '../purchases/supplier.dart';

typedef TransactionRow = Map<String, dynamic>;
typedef PurchaseRow = TransactionRow;
Widget _footer(PagedController list, {MkEmptyState? empty}) {
  if (list.exhausted &&
      list.items.isNotEmpty &&
      list.error == null &&
      !list.loading) {
    return const SizedBox.shrink();
  }
  return InventoryListFooter(list: list, empty: empty);
}

String _date(DateTime d) => d.toIso8601String().split('T').first;
String _day(Object? d) => (d ?? '').toString().split(RegExp('[ T]')).first;
String _supplier(Map r) => (r['supplier_name'] ?? '').toString().trim().isEmpty
    ? 'No supplier'
    : r['supplier_name'].toString();
String _status(Map r) => saleNumber(r['credit_amount']) <= 0
    ? 'Paid'
    : saleNumber(r['paid_amount']) > 0
    ? 'Part paid'
    : 'Unpaid';

class TransactionController extends ChangeNotifier {
  final InventoryController inventory;
  final String resource;
  VoidCallback? onContactChange;
  TransactionController(this.inventory, this.resource) {
    history = pages('/$resource');
    workspace.addListener(sync);
    sync();
  }
  late final PagedController history;
  final records = <int, TransactionRow>{};
  String identity = '';
  int epoch = 0;
  bool busy = false, started = false, disposed = false;
  num? payable;
  Map<String, String> filters = {};
  String search = '';
  final settings = <String, dynamic>{};
  WorkspaceController get workspace => inventory.workspace;
  bool get enabled =>
      !disposed &&
      workspace.ready &&
      workspace.allowed('/$resource') &&
      workspace.auth.session != null;
  bool can(String action) => enabled && inventory.can('$resource.$action');
  bool get canAddSupplier =>
      enabled &&
      workspace.allowed('/suppliers') &&
      inventory.can('suppliers.create');
  String money(Object? amount) => saleMoney(
    saleNumber(amount),
    (settings['currency'] ?? inventory.sell.currency).toString(),
  );
  void sync() {
    if (identity == workspace.identity && (enabled || !started)) return;
    identity = workspace.identity;
    epoch++;
    records.clear();
    settings.clear();
    filters = {};
    search = '';
    payable = null;
    started = busy = false;
    history.reset();
    notifyListeners();
  }

  void check(int ticket) {
    if (ticket != epoch || !enabled) {
      throw const ApiException('Account or access changed.');
    }
  }

  Future<Object?> read(String path) async {
    final ticket = epoch;
    check(ticket);
    final value = await inventory.api.request(path);
    check(ticket);
    return value;
  }

  PagedController pages(String path) {
    var sequence = 0;
    return PagedController(
      fetch: (q) async {
        final ticket = ++sequence;
        final balance = path == '/purchases' && q['offset'] == '0';
        final params = {...q, if (balance) 'with_current_balance': 'true'};
        final result = await read(
          '$path?${Uri(queryParameters: params).query}',
        );
        if (balance &&
            ticket == sequence &&
            result is Map &&
            result['current_payable_total'] != null) {
          payable = saleNumber(result['current_payable_total']);
        }
        return result;
      },
    );
  }

  Map<String, String> get query => {
    if (resource == 'sales') 'status': 'completed',
    ...filters,
    if (search.trim().isNotEmpty) 'q': search.trim(),
  };
  Future<void> reload() => history.reload(parameters: query);
  Future<void> configure() async {
    final data = await read('/settings');
    if (data is Map) {
      settings
        ..clear()
        ..addAll(Map<String, dynamic>.from(data));
      notifyListeners();
    }
  }

  Future<void> refresh() async {
    final ticket = epoch;
    await workspace.refresh();
    if (ticket != epoch || !enabled) return;
    await history.refreshLoaded();
  }

  Future<TransactionRow> detail(int id, {bool force = false}) async {
    if (!force && records.containsKey(id)) return records[id]!;
    final data = await read('/$resource/$id');
    if (data is! TransactionRow || data['items'] is! List) {
      throw const ApiException('Invalid transaction record.');
    }
    records[id] = data;
    notifyListeners();
    return data;
  }

  Future<TransactionRow?> submit(
    BuildContext context,
    String method,
    int? id,
    TransactionRow body,
  ) async {
    if (busy) return null;
    final ticket = epoch;
    busy = true;
    notifyListeners();
    try {
      final result = await inventoryAction(context, (pin) async {
        check(ticket);
        if (!can(
          method == 'POST'
              ? 'create'
              : method == 'PUT'
              ? 'update'
              : 'delete',
        )) {
          throw const ApiException('Permission denied.');
        }
        if (!inventory.sell.subscriptionValid) {
          throw const ApiException('An active subscription is required.');
        }
        return inventory.api.request(
          id == null ? '/$resource' : '/$resource/$id',
          method: method,
          body: {
            ...body,
            if (pin != null) ...{
              'authorization_pin': pin,
              if (resource == 'sales' || method == 'DELETE') 'admin_pin': pin,
            },
          },
        );
      });
      check(ticket);
      if (result == null) return null;
      if (result is! TransactionRow || result['id'] is! int) {
        throw ApiException('Check $resource history before trying again.');
      }
      if (method == 'DELETE') {
        records.remove(id);
      } else {
        records[result['id'] as int] = result;
      }
      onContactChange?.call();
      inventory.records.clear();
      unawaited(history.refreshLoaded());
      if (inventory.ready) {
        unawaited(
          inventory.reconcile().catchError((Object _) {
            inventory.ready = false;
          }),
        );
      }
      if (inventory.sell.enabled) {
        inventory.sell.local?.invalidate();
        unawaited(inventory.sell.products.refreshLoaded());
      }
      return result;
    } finally {
      if (ticket == epoch && !disposed) {
        busy = false;
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    disposed = true;
    epoch++;
    workspace.removeListener(sync);
    history.dispose();
    super.dispose();
  }
}

class _CheckOperation extends StatefulWidget {
  const _CheckOperation(this.api, this.uuid, this.onConfirmed);
  final ApiClient api;
  final String uuid;
  final void Function(int) onConfirmed;
  @override
  State<_CheckOperation> createState() => _CheckOperationState();
}

class _CheckOperationState extends State<_CheckOperation> {
  bool checking = false;
  @override
  Widget build(BuildContext context) => MkButton(
    label: 'Check status',
    busy: checking,
    variant: MkButtonVariant.secondary,
    onPressed: checking
        ? null
        : () async {
            setState(() => checking = true);
            try {
              final id = await confirmedRecord(widget.api, widget.uuid);
              if (!context.mounted ||
                  ModalRoute.of(context)?.isCurrent != true) {
                return;
              }
              if (id != null) {
                widget.onConfirmed(id);
                return;
              }
              showMkSnackBar(
                context,
                'Not confirmed yet. Check again before re-entering.',
                tone: MkTone.warning,
              );
            } catch (_) {
              if (context.mounted) {
                showMkSnackBar(
                  context,
                  'Status unavailable. Check history before re-entering.',
                  tone: MkTone.warning,
                );
              }
            } finally {
              if (mounted) setState(() => checking = false);
            }
          },
  );
}
