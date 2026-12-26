import '../legal_link.dart';

import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/network/api_client.dart';
import '../../core/network/paged_controller.dart';
import '../../core/ui/mk_ui.dart';
import '../inventory/inventory_widgets.dart';
import '../purchases/purchase_documents.dart';
import '../sell/sale_models.dart';
import '../workspace/workspace_controller.dart';

part 'access.dart';
part 'access_form.dart';
part 'billing.dart';
part 'payment.dart';

part 'role_catalog.g.dart';
part 'role_permissions.dart';

typedef AdminRow = Map<String, dynamic>;
List<AdminRow> _rows(Object? value) => (value as List? ?? [])
    .map((e) => Map<String, dynamic>.from(e as Map))
    .toList();
String _error(Object e) => e is ApiException
    ? e.message
    : 'Unable to load the requested information. Please try again.';

bool _owner(WorkspaceController w) => w.auth.session?.user['role'] == 'owner';
bool _available(WorkspaceController w, bool billing) =>
    _owner(w) &&
    w.allowed(billing ? '/billing' : '/access') &&
    (billing || w.auth.session?.data['subscription']?['is_valid'] != false);

/// Bind cached lists and outstanding requests to one login.
class AdminController extends ChangeNotifier {
  AdminController(this.w) {
    w.addListener(sync);
    sync();
  }
  final WorkspaceController w;
  String identity = '';
  int generation = 0;
  bool closed = false;
  BillingData? _billing;
  void refreshOpenBilling() {
    if (_billing != null && _available(w, true)) {
      unawaited(_billing!.load());
    }
  }

  BillingData get billing => _billing ??= BillingData(this);
  void sync() {
    final next = '${w.identity}:${w.auth.session?.user['role']}';
    if (identity != next) {
      identity = next;
      generation++;
      _billing?.dispose();
      _billing = null;
    }
    notifyListeners();
  }

  void check(bool billing, int ticket, {bool write = false}) {
    if (closed || ticket != generation || !_available(w, billing)) {
      throw const ApiException('This page is unavailable for this account.');
    }
    if (write &&
        !billing &&
        w.auth.session?.data['subscription']?['can_mutate'] == false) {
      throw const ApiException('An active subscription is required.');
    }
  }

  Future<AdminRow> read(String path, {bool billing = false}) async {
    final ticket = generation;
    check(billing, ticket);
    final data = await w.auth.api.request(path);
    check(billing, ticket);
    if (data is! AdminRow) throw const ApiException('Invalid server response.');
    return data;
  }

  Future<bool> write(
    BuildContext context,
    String path,
    String method,
    AdminRow values,
  ) async {
    final ticket = generation;
    final result = await inventoryAction(context, (pin) async {
      check(false, ticket, write: true);
      return w.auth.api.request(
        path,
        method: method,
        body: {...values, 'authorization_pin': ?pin},
      );
    });
    check(false, ticket);
    if (result == null) return false;
    if (result is! Map || (result['ok'] != true && result['id'] == null)) {
      throw const ApiException('Check the list before trying again.');
    }
    if (values['permissions'] case final List<String> requested) {
      final saved = result['permissions'];
      if (saved is! List || !setEquals(requested.toSet(), saved.toSet())) {
        throw const ApiException(
          'Permissions unconfirmed. Check the role before trying again.',
        );
      }
    }
    return true;
  }

  @override
  void dispose() {
    closed = true;
    generation++;
    w.removeListener(sync);
    _billing?.dispose();
    super.dispose();
  }
}

class AdminPage extends StatelessWidget {
  const AdminPage(this.c, this.parts, {super.key});
  final AdminController c;
  final List<String> parts;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: c,
    builder: (_, _) {
      final billing = parts.first == 'billing';
      if (!_available(c.w, billing)) {
        final expired = _owner(c.w) && !billing;
        return MkPageBody(
          child: MkStack(
            children: [
              MkNotice(
                message: expired
                    ? 'An active subscription is required to manage staff.'
                    : 'Only the shop owner can manage ${parts.first}.',
              ),
              if (expired)
                MkButton(
                  label: 'Open Billing',
                  onPressed: () => context.go('/billing'),
                ),
            ],
          ),
        );
      }
      final root = parts.length == 1;
      return KeyedSubtree(
        key: ValueKey(c.generation),
        child: billing
            ? BillingScreen(
                c.billing,
                planId: root ? null : int.parse(parts.last),
              )
            : root
            ? AccessScreen(c)
            : AccessForm(c, parts),
      );
    },
  );
}

class AdminExport extends StatefulWidget {
  final AdminController c;
  final bool billing;
  const AdminExport(this.c, this.billing, {super.key});
  @override
  State<AdminExport> createState() => _AdminExportState();
}

class _AdminExportState extends State<AdminExport> {
  bool busy = false;
  Future<void> export() async {
    final c = widget.c, billing = widget.billing, ticket = c.generation;
    setState(() => busy = true);
    final rows = <List<Object?>>[
      billing
          ? [
              'Date',
              'Package',
              'Activity',
              'Term Days',
              'Reference',
              'Amount',
              'Currency',
              'Status',
            ]
          : ['Name', 'Email', 'Role', 'Status'],
    ];
    try {
      final path = billing ? '/subscription/billing-history' : '/staff';
      int offset = 0;
      while (mounted) {
        c.check(billing, ticket);
        final data = await c.read(
          '$path?limit=100&offset=$offset&with_total=true',
          billing: billing,
        );
        final items = _rows(data['items']);
        if (items.isEmpty && offset < (data['total'] ?? 0)) {
          throw const ApiException('List changed. Please try again.');
        }
        for (final r in items) {
          rows.add(
            billing
                ? [
                    r['paid_at'],
                    r['plan_name'],
                    _activity(r),
                    r['duration_days'],
                    _billNumber(r),
                    r['amount'],
                    r['currency'] ?? 'Ks',
                    'Paid',
                  ]
                : [
                    r['name'],
                    r['email'],
                    r['access_role']?['name'] ?? 'No role',
                    r['is_active'] == true ? 'Active' : 'Inactive',
                  ],
          );
        }
        offset += items.length;
        if (data['total'] == null
            ? items.length < 100
            : offset >= data['total']) {
          break;
        }
      }
      if (!mounted) return;
      c.check(billing, ticket);
      if (rows.length == 1) {
        showMkSnackBar(context, 'No records to export.', tone: MkTone.warning);
        return;
      }
      final result = await FilePicker.saveFile(
        fileName:
            'mkpos-${billing ? 'billing-history' : 'staff-accounts'}-${DateTime.now().toIso8601String().split('T').first}.csv',
        bytes: contactCsvBytes(rows),
        mimeType: 'text/csv',
      );
      if (mounted && result != null) {
        showMkSnackBar(context, 'CSV saved.', tone: MkTone.success);
      }
    } catch (e) {
      if (mounted) {
        showMkSnackBar(
          context,
          e is ApiException ? e.message : 'Unable to save CSV.',
          tone: MkTone.danger,
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => !_available(widget.c.w, widget.billing)
      ? const SizedBox.shrink()
      : IconButton(
          tooltip: context.tr(
            widget.billing ? 'Export CSV' : 'Export staff CSV',
          ),
          onPressed: busy ? null : export,
          icon: busy
              ? const MkSpinner()
              : const MkNavigationIcon(MkNavGlyph.export),
        );
}

Widget _small(BuildContext context, String label) =>
    MkLabel(label, style: Theme.of(context).textTheme.bodySmall);
Widget _name(BuildContext context, String label) =>
    MkLabel(label, style: Theme.of(context).textTheme.titleSmall);
Widget _mark(BuildContext context, IconData icon) => CircleAvatar(
  radius: 18,
  backgroundColor: Theme.of(context).colorScheme.primaryContainer,
  child: MkIcon(icon, size: 20, color: Theme.of(context).colorScheme.primary),
);

class _PagedRows extends StatefulWidget {
  const _PagedRows(
    this.controller,
    this.row, {
    this.header,
    this.refresh,
    required this.empty,
  });
  final MkEmptyState empty;
  final PagedController controller;
  final Widget Function(AdminRow) row;
  final Widget? header;
  final Future<void> Function()? refresh;
  @override
  State<_PagedRows> createState() => _PagedRowsState();
}

class _PagedRowsState extends State<_PagedRows> {
  final scroll = ScrollController();
  @override
  void initState() {
    super.initState();
    scroll.addListener(() {
      if (scroll.position.extentAfter < 300 &&
          widget.controller.error == null) {
        widget.controller.loadMore();
      }
    });
  }

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final list = widget.controller;
    return ListenableBuilder(
      listenable: list,
      builder: (_, _) {
        final view = MkSearchList.builder(
          search: null,
          localShortcut: true,
          controller: scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: MkSpace.pagePadding,
          itemCount: list.items.length + 2,
          itemBuilder: (_, i) {
            if (i == 0) return widget.header ?? const SizedBox.shrink();
            if (i > list.items.length) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 80),
                child: InventoryListFooter(list: list, empty: widget.empty),
              );
            }
            return Padding(
              padding: const EdgeInsets.only(bottom: MkSpace.sm),
              child: widget.row(list.items[i - 1]),
            );
          },
        );
        return widget.refresh == null
            ? view
            : MkRefreshIndicator(onRefresh: widget.refresh!, child: view);
      },
    );
  }
}
