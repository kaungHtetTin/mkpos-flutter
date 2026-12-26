import '../sell/sell_overlays.dart' show showSellAdminPin;

import 'package:material_ui/material_ui.dart';

import '../../core/ui/mk_ui.dart';
import '../../core/network/api_client.dart';
import '../printing/receipt_printer.dart';
import '../sell/sale_models.dart';
import '../sell/sell_controller.dart';
import '../sell/sell_copy.dart';
import 'offline_pos.dart';
import 'offline_receipt.dart';

class OfflinePage extends StatefulWidget {
  const OfflinePage(this.controller, {super.key});
  final SellController controller;
  @override
  State<OfflinePage> createState() => _OfflinePageState();
}

class _OfflinePageState extends State<OfflinePage> {
  SellController get c => widget.controller;
  SellCopy get t => SellCopy(c.workspace.auth.myanmar);
  final scroll = ScrollController();
  bool ascending = false;
  int limit = 20;
  @override
  void initState() {
    super.initState();
    scroll.addListener(() {
      if (scroll.position.extentAfter < 360 &&
          limit < (c.local?.sales.length ?? 0)) {
        setState(() => limit += 20);
      }
    });
  }

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  String status(String s) => switch (s) {
    'pending' => t('queuePending', 'Pending sync'),
    'failed' => t('queueConflict', 'Conflict'),
    'synced' => t('queueCompleted', 'Completed'),
    _ => t('queueSyncing', 'Syncing'),
  };
  MkTone tone(String s) => switch (s) {
    'pending' => MkTone.warning,
    'failed' => MkTone.danger,
    'synced' => MkTone.success,
    _ => MkTone.info,
  };
  String get view => t('viewLocalReceipt', 'View local receipt');
  String get printLabel => t('printReceipt', 'Print receipt');
  Widget _resolution(Map sale) {
    final rows = sale['payload']['items'] as List;
    final fields = sale['failure_fields'] as List? ?? [];
    final affected = fields
        .map(
          (s) => int.tryParse(
            RegExp(r'^items\.(\d+)').firstMatch(s.toString())?.group(1) ?? '',
          ),
        )
        .whereType<int>()
        .toSet();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        MkLabel(
          sale['failure_code'] == 'admin_pin_required'
              ? 'Retry online with an authorised PIN.'
              : 'Check the listed items against stock and prices, then retry this invoice.',
        ),
        for (final (i, row) in rows.indexed)
          if (affected.isEmpty || affected.contains(i))
            Text(
              "${row['product_name'] ?? row['product_id']} × ${row['quantity']}${(row['foc_quantity'] ?? 0) > 0 ? ' + ${row['foc_quantity']} FOC' : ''}",
              style: Theme.of(context).textTheme.bodySmall,
            ),
      ],
    );
  }

  String get retry => t('retryLabel', 'Retry');
  String get sync => t('syncNow', 'Sync now');
  Future<String?> requestPin(String message) async {
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) return null;
    return showSellAdminPin(context, message);
  }

  bool allowed(OfflinePos pos) =>
      mounted && pos.current && c.can('sales.receipt');
  Future<void> action(
    OfflinePos pos,
    Map<String, dynamic> sale,
    String? command,
  ) async {
    command ??= await showMkSheet<String>(
      context,
      title: localNumber(sale),
      layout: MkSheetLayout.menu,
      child: Column(
        children: [
          if (c.can('sales.receipt')) ...[
            MkSheetAction(value: 'view', icon: MkIcons.sales, label: view),
            MkSheetAction(
              value: 'print',
              icon: MkIcons.printer,
              label: printLabel,
            ),
          ],
          if (sale['status'] == 'failed' && pos.canSync)
            MkSheetAction(
              value: 'retry',
              icon: MkIcons.refresh,
              label: retry,
              enabled: !pos.syncing,
            ),
        ],
      ),
    );
    if (!mounted || !pos.current || command == null) return;
    if (command == 'retry') {
      await pos.sync(retry: sale, authorize: requestPin);
      return;
    }
    if (!allowed(pos)) return;
    final receipt = pos.receipt(sale);
    if (command == 'view') {
      final preview = ReceiptPrinter.load().then(
        (p) => ReceiptPrinter.preview(receipt, pos.settings, p),
      );
      command = await showMkSheet<String>(
        context,
        title: t('localReceiptTitle', 'Local receipt'),
        child: Builder(
          builder: (sheet) => MkStack(
            children: [
              Text(localNumber(sale)),
              FutureBuilder(
                future: preview,
                builder: (_, snap) {
                  if (snap.hasData) {
                    return Image.memory(
                      snap.requireData,
                      semanticLabel: receipt['text'],
                    );
                  }
                  if (snap.hasError) return SelectableText(receipt['text']);
                  return const MkLoadingState();
                },
              ),
              MkButton(
                label: printLabel,
                icon: MkIcons.printer,
                onPressed: () => Navigator.pop(sheet, 'print'),
              ),
            ],
          ),
        ),
      );
    }
    if (command != 'print' || !allowed(pos)) return;
    try {
      final result = await ReceiptPrinter.print(
        receipt,
        pos.settings,
        title: localNumber(sale),
        allowed: () => allowed(pos),
      );
      if (mounted && result == 'sent') {
        showMkSnackBar(
          context,
          'Receipt sent. Check the printer before printing again.',
          tone: MkTone.success,
        );
      }
    } catch (e) {
      if (mounted) {
        showMkSnackBar(
          context,
          e is ApiException ? e.message : 'Unable to print this receipt.',
          tone: MkTone.danger,
        );
      }
    }
  }

  Widget header(OfflinePos pos) {
    final theme = Theme.of(context), offline = pos.offline;
    final busy = pos.syncing;
    final compact =
        MediaQuery.textScalerOf(context).scale(13) > 15 ||
        MediaQuery.sizeOf(context).width < 355 ||
        t.myanmar;
    final title = offline
        ? t('youAreOffline', 'You’re offline')
        : t('connectionReady', 'Connection available');
    return MkStack(
      gap: MkSpace.sectionGap,
      children: [
        if (pos.message != null)
          MkNotice(
            message: pos.message!,
            tone: MkTone.warning,
            onDismiss: () => setState(() => pos.message = null),
          ),
        MkPanel(
          child: Row(
            children: [
              MkIcon(
                offline ? MkIcons.wifiSlash : MkIcons.refresh,
                color: offline
                    ? theme.colorScheme.error
                    : theme.colorScheme.primary,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    MkLabel(title, style: theme.textTheme.titleMedium),
                    MkLabel(
                      offline
                          ? t(
                              'localSalesAutoSync',
                              'Local sales will sync when online.',
                            )
                          : pos.count('failed') > 0 && pos.count('pending') == 0
                          ? context.tr(
                              'Resolve conflicts below before retrying.',
                            )
                          : t(
                              'readyToSync',
                              'Send waiting invoices to the server now.',
                            ),
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              MkBadge(
                offline
                    ? t('offlineLabel', 'Offline')
                    : t('onlineStatus', 'Online'),
                tone: offline ? MkTone.danger : MkTone.success,
              ),
            ],
          ),
        ),
        if (pos.downloading)
          ValueListenableBuilder<int>(
            valueListenable: pos.downloadProgress,
            builder: (_, count, _) => MkLabel(
              'Downloading products · $count',
              style: theme.textTheme.bodySmall,
            ),
          ),
        MkPanel(
          child: LayoutBuilder(
            builder: (_, box) => Wrap(
              runSpacing: 12,
              children: [
                for (final s in ['pending', 'syncing', 'failed', 'synced'])
                  SizedBox(
                    width: box.maxWidth / (compact ? 2 : 4),
                    child: Column(
                      children: [
                        Text(
                          '${pos.count(s)}',
                          style: theme.textTheme.titleLarge,
                        ),
                        MkLabel(
                          s == 'pending'
                              ? t('pendingLabel', 'Pending')
                              : status(s),
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall,
                        ),
                        MkIcon(
                          MkIcons.dot,
                          size: 8,
                          color: MkTokens.of(context)
                              .tone(context, tone(s))
                              .foreground,
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
        MkButton(
          label: sync,
          busy: busy,
          busyLabel: t('syncingSales', 'Syncing sales…'),
          icon: MkIcons.refresh,
          onPressed:
              offline || busy || !pos.canSync || pos.count('pending') == 0
              ? null
              : () => pos.sync(authorize: requestPin),
        ),
        Row(
          children: [
            Expanded(
              child: MkLabel(
                '${t('localSalesLabel', 'Local sales')} (${pos.sales.length})',
                style: theme.textTheme.titleMedium,
              ),
            ),
            Flexible(
              child: MkButton(
                variant: MkButtonVariant.ghost,
                trailing: const MkIcon(MkIcons.expand),
                label: ascending
                    ? t('oldestFirst', 'Oldest first')
                    : t('latestFirst', 'Latest first'),
                onPressed: () async {
                  final choice = await showMkSheet<bool>(
                    context,
                    title: t('localSalesSort', 'Local sales order'),
                    layout: MkSheetLayout.menu,
                    child: Column(
                      children: [
                        MkSheetAction(
                          value: false,
                          icon: MkIcons.arrowDown,
                          label: t('latestFirst', 'Latest first'),
                          selected: !ascending,
                        ),
                        MkSheetAction(
                          value: true,
                          icon: MkIcons.arrowUp,
                          label: t('oldestFirst', 'Oldest first'),
                          selected: ascending,
                        ),
                      ],
                    ),
                  );
                  if (mounted && choice != null && choice != ascending) {
                    setState(() {
                      ascending = choice;
                      limit = 20;
                    });
                  }
                },
              ),
            ),
          ],
        ),
        if (pos.sales.isEmpty)
          MkEmptyState(
            icon: MkIcons.sales,
            title: t('noOfflineInvoices', 'No offline invoices'),
            message: t(
              'offlineInvoicesAppearHere',
              'Sales saved without a connection will appear here.',
            ),
          ),
      ],
    );
  }

  Widget card(OfflinePos pos, Map<String, dynamic> sale) {
    final items = sale['payload']['items'] as List;
    final units = items.fold<double>(
      0,
      (n, r) => n + saleNumber(r['quantity']) + saleNumber(r['foc_quantity']),
    );
    final state = pos.state(sale),
        failed = state == 'failed',
        number = localNumber(sale);
    final text = Theme.of(context).textTheme;
    final canPrint = c.can('sales.receipt');
    return MkPanel(
      key: ValueKey(number),
      child: MkStack(
        children: [
          Row(
            children: [
              const MkIcon(MkIcons.sales),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(number, style: text.titleMedium),
                    MkLabel(
                      t(
                        'localSaleItems',
                        "{units} ${units == 1 ? 'unit' : 'units'} · {items} ${items.length == 1 ? 'item' : 'items'}",
                        {'units': quantityLabel(units), 'items': items.length},
                      ),
                      style: text.bodySmall,
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      saleMoney(
                        sale['payload']['paid_amount'],
                        (pos.settings['currency'] ?? c.currency).toString(),
                      ),
                      style: text.titleMedium,
                    ),
                    MkBadge(status(state), tone: tone(state)),
                  ],
                ),
              ),
              if (canPrint || failed && pos.canSync)
                IconButton(
                  tooltip: context.tr(
                    t('offlineSaleActions', 'Actions for {receipt}', {
                      'receipt': number,
                    }),
                  ),
                  onPressed: () => action(pos, sale, null),
                  icon: const MkIcon(MkIcons.more),
                ),
            ],
          ),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            children: [
              Text(localTime(sale), style: text.bodySmall),
              if (sale['receipt_no'] != null)
                Text(sale['receipt_no'].toString(), style: text.bodySmall),
            ],
          ),
          if (state == 'failed') _resolution(sale),
          if (sale['error'] != null)
            MkLabel(
              sale['error'],
              style: text.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          Row(
            children: [
              if (canPrint) ...[
                Expanded(
                  flex: 3,
                  child: MkButton(
                    variant: MkButtonVariant.secondary,
                    label: view,
                    icon: MkIcons.sales,
                    onPressed: () => action(pos, sale, 'view'),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                flex: 2,
                child: MkButton(
                  variant: MkButtonVariant.secondary,
                  icon: failed ? MkIcons.refresh : MkIcons.refresh,
                  label: failed
                      ? retry
                      : state == 'synced'
                      ? status(state)
                      : sync,
                  onPressed: pos.syncing || !pos.canSync
                      ? null
                      : failed
                      ? () => action(pos, sale, 'retry')
                      : !pos.offline && state == 'pending'
                      ? () => pos.sync(authorize: requestPin)
                      : null,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: c,
    builder: (_, _) {
      final pos = c.local;
      if (pos == null) {
        return MkPageBody(
          refreshApp: c.workspace.refresh,
          child: const MkNotice(
            message: 'Offline sales require device storage.',
          ),
        );
      }
      final count = pos.sales.length.clamp(0, limit);
      return MkRefreshIndicator(
        onRefresh: () => pos.reconnect(force: true),
        child: ListView.separated(
          controller: scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: MkSpace.pagePadding,
          itemCount: pos.loading ? 1 : count + 1,
          separatorBuilder: (_, _) => const SizedBox(height: MkSpace.listGap),
          itemBuilder: (_, i) {
            if (pos.loading) {
              return pos.message == null
                  ? const MkLoadingState()
                  : MkNotice(message: pos.message!, tone: MkTone.danger);
            }
            if (i == 0) return header(pos);
            return card(
              pos,
              pos.sales[ascending ? i - 1 : pos.sales.length - i],
            );
          },
        ),
      );
    },
  );
}
