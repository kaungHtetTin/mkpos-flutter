part of '../transactions/transactions.dart';

class SalePrintButton extends StatelessWidget {
  final SalesController controller;
  final int id;
  const SalePrintButton({
    super.key,
    required this.controller,
    required this.id,
  });
  @override
  Widget build(BuildContext context) => controller.can('receipt')
      ? IconButton(
          tooltip: context.tr('Print receipt'),
          icon: const MkNavigationIcon(MkNavGlyph.printer),
          onPressed: controller.services.printing
              ? null
              : () => controller.printSale(context, id),
        )
      : const SizedBox.shrink();
}

class SaleRecord extends StatefulWidget {
  final SalesController controller;
  final int id;
  final bool editing;
  const SaleRecord({
    super.key,
    required this.controller,
    required this.id,
    required this.editing,
  });
  @override
  State<SaleRecord> createState() => _SaleRecordState();
}

class _SaleRecordState extends State<SaleRecord> {
  SalesController get c => widget.controller;
  String? error;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) load();
    });
  }

  Future<void> load({bool refresh = false}) async {
    setState(() => error = null);
    try {
      if (refresh) await c.workspace.refresh();
      if (mounted) await c.detail(widget.id, force: refresh);
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    }
  }

  Widget detail(SaleRow row) {
    final print = c.can('receipt')
        ? MkButton(
            label: 'Print receipt',
            icon: MkIcons.printer,
            busy: c.services.printing,
            onPressed: () => c.printSale(context, widget.id),
          )
        : null;
    final edit = c.editable(row)
        ? MkButton(
            label: 'Edit sale',
            variant: MkButtonVariant.secondary,
            icon: MkIcons.edit,
            onPressed: () => context.push('/sales/${widget.id}/edit'),
          )
        : null;
    return Column(
      children: [
        Expanded(
          child: MkRefreshIndicator(
            onRefresh: () => load(refresh: true),
            child: _ReceiptBody(controller: c, row: row),
          ),
        ),
        if (print != null || edit != null)
          MkFormActions(
            primary: print ?? edit!,
            secondary: print == null ? null : edit,
            primaryFirst: true,
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([c, c.services, c.workspace]),
    builder: (context, _) {
      final r = c.records[widget.id];
      if (error != null) {
        return ListView(
          padding: MkSpace.pagePadding,
          children: [
            MkNotice(message: error!, tone: MkTone.danger),
            MkButton(label: 'Retry', onPressed: () => load(refresh: true)),
          ],
        );
      }
      if (r == null) {
        return const Padding(
          padding: MkSpace.pagePadding,
          child: MkLoadingState(),
        );
      }
      if (!widget.editing) return detail(r);
      if (!c.editable(r)) {
        return const MkNotice(
          message: 'This sale cannot be edited.',
          tone: MkTone.warning,
        );
      }
      return _SaleEditor(controller: c, row: r);
    },
  );
}

/// Receipt geometry follows mobile/src/styles/sales-reference.css.
class _ReceiptBody extends StatelessWidget {
  final SalesController controller;
  final SaleRow row;
  const _ReceiptBody({required this.controller, required this.row});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final small = MediaQuery.sizeOf(context).width <= 370;
    final enlarged = MediaQuery.textScalerOf(context).scale(12) > 16;
    final items = (row['items'] as List).whereType<SaleRow>().toList();
    final due = saleNumber(row['credit_amount']) > 0;
    final stamp = _saleDate(row).split(' · ');
    final money = controller.money;
    final muted = Theme.of(context).textTheme.bodySmall!.copyWith(
      height: 1.4,
      color: colors.onSurfaceVariant,
      letterSpacing: 0,
    );
    final value = muted.copyWith(
      fontSize: 12,
      fontWeight: FontWeight.w600,
      color: colors.onSurface,
    );
    final heading = value.copyWith(fontSize: 14, fontWeight: FontWeight.w700);

    Widget panel(Widget content) =>
        MkPanel(padding: MkSpace.cardPadding, child: content);
    Widget payment(bool balance) {
      final warning = balance && due;
      final tone = MkTokens.of(context)
          .tone(context, warning ? MkTone.warning : MkTone.success);
      final label = MkLabel(
        balance ? 'Balance Due' : 'Paid Amount',
        style: muted.copyWith(fontSize: 11),
      );
      return Container(
        padding: const EdgeInsets.all(9),
        decoration: BoxDecoration(
          color: warning ? tone.background : colors.primaryContainer,
          borderRadius: BorderRadius.circular(MkRadius.small),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!balance)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: label,
              )
            else
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(child: label),
                  const SizedBox(width: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: warning && saleNumber(row['paid_amount']) == 0
                          ? colors.errorContainer
                          : tone.background,
                      borderRadius: BorderRadius.circular(MkRadius.small),
                    ),
                    child: MkLabel(
                      _status(row),
                      textAlign: TextAlign.center,
                      style: muted.copyWith(
                        color: warning && saleNumber(row['paid_amount']) == 0
                            ? colors.onErrorContainer
                            : tone.foreground,
                      ),
                    ),
                  ),
                ],
              ),
            const SizedBox(height: 5),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                money(row[balance ? 'credit_amount' : 'paid_amount']),
                style: heading.copyWith(fontSize: small ? 16 : 18, height: 1.2),
              ),
            ),
          ],
        ),
      );
    }

    Widget info(IconData icon, String label, String text, [String? extra]) =>
        Row(
          children: [
            MkIcon(icon, size: 21, color: colors.primary),
            SizedBox(width: small ? 6 : 10),
            Expanded(
              child: MkStack(
                gap: MkSpace.labelGap,
                children: [
                  MkLabel(label, style: muted),
                  Text(text, style: value),
                  if (extra != null) Text(extra, style: muted),
                ],
              ),
            ),
          ],
        );
    Widget pair(Widget left, Widget right) => enlarged
        ? MkStack(gap: MkSpace.md, children: [left, right])
        : IntrinsicHeight(
            child: Row(
              children: [
                Expanded(child: left),
                SizedBox(width: small ? 8 : 12),
                const VerticalDivider(width: 1, thickness: 1),
                const SizedBox(width: 12),
                Expanded(child: right),
              ],
            ),
          );
    Widget line(SaleRow item) {
      final qty = saleNumber(item['quantity']),
          price = saleNumber(item['unit_price']),
          free = saleNumber(item['foc_quantity']);
      final amount = Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            '${quantityLabel(qty)} × ${saleMoney(price, '').trim()}',
            style: muted,
            textAlign: TextAlign.end,
          ),
          const SizedBox(height: 4),
          Text(
            money(item['line_total'] ?? qty * price),
            style: value,
            textAlign: TextAlign.end,
          ),
        ],
      );
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(
          children: [
            SellPhoto(
              controller: controller.inventory.sell,
              product: {...item, 'id': item['product_id']},
              width: 43,
              height: 48,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: MkStack(
                gap: MkSpace.labelGap,
                children: [
                  Text(item['product_name'] ?? 'Product', style: value),
                  Text(
                    [
                      item['unit_name'] ?? item['price_type'] ?? 'Unit',
                      if ((item['sku'] ?? '').toString().isNotEmpty)
                        'SKU ${item['sku']}',
                    ].join(' · '),
                    style: muted,
                  ),
                  if (free > 0)
                    MkLabel('${quantityLabel(free)} FOC', style: muted),
                  if (enlarged) amount,
                ],
              ),
            ),
            if (!enlarged) ...[
              const SizedBox(width: 10),
              ConstrainedBox(
                constraints: BoxConstraints(
                  minWidth: 75,
                  maxWidth: small ? 108 : 140,
                ),
                child: amount,
              ),
            ],
          ],
        ),
      );
    }

    Widget total(String label, String key, {bool last = false}) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: MkLabel(
            label,
            style: last
                ? heading.copyWith(fontWeight: FontWeight.w400)
                : muted.copyWith(fontSize: 12),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            money(row[key]),
            style: last ? heading : value.copyWith(fontWeight: FontWeight.w400),
            textAlign: TextAlign.end,
          ),
        ),
      ],
    );
    return ListView(
      key: const PageStorageKey('sale-detail'),
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(
        MkAppBarStyle.edge,
        11,
        MkAppBarStyle.edge,
        20,
      ),
      children: [
        panel(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              MkLabel('Total Amount', style: muted.copyWith(fontSize: 12)),
              const SizedBox(height: 5),
              Text(
                money(row['total']),
                style: heading.copyWith(fontSize: 25, height: 1.2),
              ),
              const SizedBox(height: 10),
              if (enlarged)
                MkStack(
                  gap: MkSpace.fieldGap,
                  children: [payment(false), payment(true)],
                )
              else
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: payment(false)),
                      const SizedBox(width: MkSpace.sm),
                      Expanded(child: payment(true)),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: MkSpace.sectionGap),
        panel(
          MkStack(
            gap: small ? MkSpace.md : MkSpace.sectionGap,
            children: [
              pair(
                info(MkIcons.customer, 'Customer', _customer(context, row)),
                info(
                  MkIcons.calendarBlank,
                  'Sale Date',
                  stamp.first,
                  stamp.length > 1 ? stamp.last : null,
                ),
              ),
              pair(
                info(
                  MkIcons.wallet,
                  'Payment Method',
                  row['payment_method'] ?? 'Cash',
                ),
                info(MkIcons.tag, 'Sale ID', _receipt(row)),
              ),
              if (row['source'] == 'ecommerce')
                const Align(
                  alignment: Alignment.centerLeft,
                  child: MkBadge('Online', tone: MkTone.info),
                ),
            ],
          ),
        ),
        const SizedBox(height: MkSpace.sectionGap),
        panel(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: MkLabel('Items (${items.length})', style: heading),
              ),
              const SizedBox(height: 8),
              for (final (index, item) in items.indexed) ...[
                if (index > 0) const Divider(height: 1),
                line(item),
              ],
            ],
          ),
        ),
        const SizedBox(height: MkSpace.sectionGap),
        panel(
          MkStack(
            gap: MkSpace.sm,
            children: [
              total(
                'Subtotal (${items.length} ${items.length == 1 ? 'item' : 'items'})',
                'subtotal',
              ),
              total('Discount', 'discount'),
              if (saleNumber(row['delivery_fee']) > 0)
                total('Delivery fee', 'delivery_fee'),
              const Divider(height: 7),
              total('Total Amount', 'total', last: true),
            ],
          ),
        ),
      ],
    );
  }
}
