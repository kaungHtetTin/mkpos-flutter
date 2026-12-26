part of 'sell_widgets.dart';

class HeldSaleButton extends StatelessWidget {
  const HeldSaleButton(this.c, {super.key});
  final SellController c;
  Future<void> _open(BuildContext context) async {
    final hold = c.cart.isNotEmpty;
    final rows = List.of(c.held);
    String name = '', q = '';
    String title(Map row) =>
        row['label'] ??
        (row['auto'] == true
            ? context.tr('Recovered cart')
            : row['customer']?['name'] ?? context.tr('Walk-in customer'));
    final choice = await showMkSheet<int>(
      context,
      title: 'Held sales',
      layout: MkSheetLayout.menu,
      child: StatefulBuilder(
        builder: (ctx, update) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (hold)
              MkFieldWidth(
                child: TextField(
                  onChanged: (v) => name = v,
                  decoration: InputDecoration(
                    hintText: context.tr('Cart name (optional)'),
                  ),
                ),
              ),
            if (rows.length > 1)
              TextField(
                onChanged: (v) => update(() => q = v.toLowerCase()),
                decoration: InputDecoration(
                  hintText: context.tr('Search held sales'),
                ),
              ),
            if (hold)
              const MkSheetAction(
                value: -1,
                icon: MkIcons.clock,
                label: 'Hold current sale',
              ),
            if (hold && c.held.isNotEmpty)
              const MkLabel('Hold the current sale before resuming another.'),
            for (final (i, row) in rows.indexed)
              if ('${title(row)} ${row['customer']?['name'] ?? ''} ${row['total']}'
                  .toLowerCase()
                  .contains(q))
                MkSheetAction(
                  value: i,
                  icon: MkIcons.sell,
                  enabled: !hold,
                  label: row['operation'] != null
                      ? '${title(row)} · ${context.tr('Check status')}'
                      : title(row),
                  literal: true,
                  subtitle:
                      "${(row['items'] as List).length} ${context.tr('items')}  -  ${saleMoney(row['total'], c.currency)}  -  ${DateTime.fromMillisecondsSinceEpoch(row['when']).toString().substring(0, 16)}",
                ),
          ],
        ),
      ),
    );
    if (choice == null ||
        !context.mounted ||
        !c.editable ||
        hold != c.cart.isNotEmpty) {
      return;
    }
    if (choice >= 0 && rows[choice]['operation'] != null) {
      final row = rows[choice];
      try {
        final id = await confirmedRecord(c.api, row['operation']);
        if (!context.mounted) return;
        if (id != null) {
          await c.forgetHeld(row);
          if (context.mounted) {
            showMkSnackBar(
              context,
              '${context.tr('Record confirmed')} #$id',
              tone: MkTone.success,
            );
          }
        } else if (await showMkConfirmation(
          context,
          title: 'Unconfirmed sale',
          message: 'Check sale history before discarding this backup. This cannot cancel a sale.',
          confirmLabel: 'Discard',
        )) {
          await c.forgetHeld(row);
        }
      } catch (_) {
        if (context.mounted) {
          showMkSnackBar(
            context,
            'Status unavailable. Check history before re-entering.',
            tone: MkTone.warning,
          );
        }
      }
      return;
    }
    final ok = choice < 0
        ? await c.hold(name: name)
        : await c.resumeHeld(rows[choice], (changes) async {
            if (!context.mounted) return false;
            return showMkConfirmation(
              context,
              title: 'Check price and stock',
              message: changes
                  .map(
                    (l) =>
                        "${l.name} - ${saleMoney(l.unitPrice, c.currency)} - ${context.tr('Stock')} ${quantityLabel(l.stock)}",
                  )
                  .join('\n'),
              confirmLabel: 'Resume sale',
            );
          });
    if (context.mounted) {
      if (ok) {
        showMkSnackBar(
          context,
          choice < 0 ? 'Sale held' : 'Sale resumed',
          tone: MkTone.success,
        );
      } else if (c.notice != null) {
        showMkSnackBar(context, c.notice!, tone: MkTone.warning);
      }
    }
  }

  @override
  Widget build(BuildContext context) => c.holding
      ? const MkLoadingMore()
      : IconButton(
          tooltip: context.tr('Held sales'),
          onPressed: c.editable ? () => _open(context) : null,
          icon: Badge.count(
            count: c.held.length,
            isLabelVisible: c.held.isNotEmpty,
            child: const MkIcon(MkIcons.history),
          ),
        );
}

class LineStepper extends StatelessWidget {
  const LineStepper(this.c, this.line, {super.key});
  final SellController c;
  final SaleLine line;
  void _change(BuildContext context, double qty) {
    final i = c.cart.indexOf(line);
    if (!c.editable || i < 0) return;
    if (qty <= 0 && line.free == 0) {
      c.remove(i);
      return;
    }
    c.quantity(i, qty.clamp(0, double.infinity));
    if (c.cart[i].overStock) {
      showMkSnackBar(context, 'Quantity exceeds stock', tone: MkTone.warning);
    }
  }

  Future<void> _enter(BuildContext context) async {
    final value = await showMkSheet<double>(
      context,
      title: 'Sold quantity',
      child: _EnterQuantity(line.quantity),
    );
    if (value != null && context.mounted) _change(context, value);
  }

  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.primary.withValues(alpha: .065),
    borderRadius: BorderRadius.circular(MkRadius.card),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: context.tr('Decrease quantity'),
          onPressed: c.editable
              ? () => _change(context, line.quantity - 1)
              : null,
          icon: const MkIcon(MkIcons.minus, size: 18),
        ),
        Flexible(
          child: TextButton(
            key: ValueKey('sell-quantity-${line.id}'),
            style: TextButton.styleFrom(
              minimumSize: const Size.square(AppLayout.touchTarget),
              padding: const EdgeInsets.symmetric(horizontal: 6),
            ),
            onPressed: c.editable ? () => _enter(context) : null,
            child: MkReveal(
              value: line.quantity,
              child: Text(
                quantityLabel(line.quantity),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        ),
        IconButton(
          tooltip: context.tr('Increase quantity'),
          onPressed: c.editable
              ? () => _change(context, line.quantity + 1)
              : null,
          icon: const MkIcon(MkIcons.addBold, size: 18),
        ),
      ],
    ),
  );
}

class _EnterQuantity extends StatefulWidget {
  const _EnterQuantity(this.initial);
  final double initial;
  @override
  State<_EnterQuantity> createState() => _EnterQuantityState();
}

class _EnterQuantityState extends State<_EnterQuantity> {
  late final input = TextEditingController(text: quantityLabel(widget.initial));
  @override
  void initState() {
    super.initState();
    input.selection = TextSelection(
      baseOffset: 0,
      extentOffset: input.text.length,
    );
  }

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final valid = RegExp(r'^\d{1,9}(\.\d{1,3})?$').hasMatch(input.text);
    void apply() {
      if (valid) Navigator.pop(context, double.parse(input.text));
    }

    return MkFieldWidth(
      maxWidth: AppLayout.numberWidth,
      child: MkStack(
        children: [
          TextField(
            controller: input,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => apply(),
            decoration: InputDecoration(
              labelText: context.tr('Sold quantity'),
              errorText: valid ? null : context.tr('Enter a valid quantity'),
            ),
          ),
          MkButton(label: 'Apply', onPressed: valid ? apply : null),
        ],
      ),
    );
  }
}
