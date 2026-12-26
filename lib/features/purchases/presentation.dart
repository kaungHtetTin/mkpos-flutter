part of '../transactions/transactions.dart';

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];
String _displayDate(Object? value) {
  final date = DateTime.tryParse(_day(value));
  if (date == null) return _day(value);
  return '${date.day} ${_months[date.month - 1]} ${date.year}';
}

String _period(Map<String, String> filters) {
  final from = DateTime.tryParse(filters['date_from'] ?? ''),
      to = DateTime.tryParse(filters['date_to'] ?? '');
  if (from == null && to == null) return 'All dates';
  if (from != null &&
      to != null &&
      from.month == to.month &&
      from.year == to.year) {
    return from == to ? _displayDate(from) : '${from.day}–${_displayDate(to)}';
  }
  return '${from == null ? 'Any date' : _displayDate(from)} – ${to == null ? 'Today' : _displayDate(to)}';
}

String _code(Object? id) => 'PUR${id.toString().padLeft(4, '0')}';
Widget _fieldLabel(BuildContext context, String text) =>
    MkLabel(text, style: Theme.of(context).textTheme.labelMedium);
Widget _caption(BuildContext context, String text, {bool end = false}) =>
    MkLabel(
      text,
      textAlign: end ? TextAlign.end : TextAlign.start,
      style: Theme.of(context).textTheme.bodySmall
          ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
    );
Widget _mark(
  BuildContext context,
  IconData icon, {
  bool round = false,
  double size = 44,
}) {
  final colors = Theme.of(context).colorScheme;
  return Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: colors.primaryContainer,
      borderRadius: BorderRadius.circular(
        round ? MkRadius.pill : MkRadius.control,
      ),
    ),
    child: MkIcon(icon, size: 22, color: colors.onPrimaryContainer),
  );
}

Widget _badge(Map row) {
  final status = _status(row);
  return MkBadge(
    status,
    tone: mkStatusTone(status),
    icon: switch (status) {
      'Paid' => MkIcons.checkCircle,
      'Unpaid' => MkIcons.error,
      _ => MkIcons.clock,
    },
  );
}

Widget _pair(Widget left, Widget right, {bool divide = false}) => LayoutBuilder(
  builder: (context, box) {
    if (box.maxWidth < 255 || MediaQuery.textScalerOf(context).scale(14) > 19) {
      return MkStack(gap: MkSpace.sm, children: [left, right]);
    }
    final result = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: left),
        if (divide)
          const VerticalDivider(width: MkSpace.xl)
        else
          const SizedBox(width: MkSpace.md),
        Expanded(child: right),
      ],
    );
    return divide ? IntrinsicHeight(child: result) : result;
  },
);
Widget _amount(
  BuildContext context,
  String label,
  String value, {
  bool due = false,
  String? hint,
}) {
  final theme = Theme.of(context);
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _caption(context, label),
      MkAmount(
        value,
        style: theme.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w700,
          color: due ? theme.colorScheme.error : null,
        ),
      ),
      if (hint != null) _caption(context, hint),
    ],
  );
}

Widget _total(
  BuildContext context,
  String label,
  String value, {
  bool due = false,
}) => Row(
  children: [
    Expanded(
      child: MkLabel(label, style: Theme.of(context).textTheme.titleSmall),
    ),
    Expanded(
      child: Text(
        value,
        textAlign: TextAlign.end,
        style: Theme.of(context).textTheme.titleMedium
            ?.copyWith(color: due ? Theme.of(context).colorScheme.error : null),
      ),
    ),
  ],
);
Widget _tint(BuildContext context, Widget child) => Container(
  padding: const EdgeInsets.all(MkSpace.sm),
  decoration: BoxDecoration(
    color: Theme.of(context).colorScheme.primaryContainer
        .withValues(alpha: .55),
    borderRadius: BorderRadius.circular(MkRadius.control),
  ),
  child: child,
);
Widget _identity(
  BuildContext context,
  String name, {
  List<String> lines = const [],
  Widget? trailing,
  Widget? leading,
}) => Row(
  crossAxisAlignment: CrossAxisAlignment.center,
  children: [
    leading ?? _mark(context, MkIcons.shop, round: true),
    const SizedBox(width: MkSpace.md),
    Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(name, style: Theme.of(context).textTheme.titleSmall),
          for (final line in lines)
            if (line.isNotEmpty) _caption(context, line),
        ],
      ),
    ),
    if (trailing != null) ...[const SizedBox(width: MkSpace.xs), trailing],
  ],
);
Widget _photo(TransactionController c, PurchaseRow row, {double size = 52}) =>
    SellPhoto(
      controller: c.inventory.sell,
      product: row,
      width: size,
      height: size,
    );
Widget _itemSummary(
  BuildContext context, {
  required Widget leading,
  required String name,
  required String info,
  required String total,
  required String unit,
}) {
  final theme = Theme.of(context);
  return LayoutBuilder(
    builder: (context, box) {
      final small =
          box.maxWidth < 315 || MediaQuery.textScalerOf(context).scale(14) > 18;
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          leading,
          const SizedBox(width: MkSpace.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: theme.textTheme.titleSmall),
                _caption(context, info),
                _caption(context, unit),
                if (small) Text(total, style: theme.textTheme.titleSmall),
              ],
            ),
          ),
          if (!small) ...[
            const SizedBox(width: MkSpace.xs),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: box.maxWidth * .35),
              child: Text(
                total,
                style: theme.textTheme.titleSmall,
                textAlign: TextAlign.end,
              ),
            ),
          ],
        ],
      );
    },
  );
}

class _TransactionSteps extends StatelessWidget {
  final int step;
  final bool editing;
  final ValueChanged<int>? onStep;
  final List<String>? stages;
  const _TransactionSteps(this.step, this.editing, this.onStep, {this.stages});
  @override
  Widget build(BuildContext context) {
    final compact =
        editing ||
        MediaQuery.textScalerOf(context).scale(14) > 17 ||
        MediaQuery.sizeOf(context).height < 600;
    final labels =
        stages ??
        (compact
            ? ['Basic', 'Products', 'Costs', 'Review']
            : switch (step) {
                0 => [
                  'Basic\ninformation',
                  'Select\nproducts',
                  'Quantities\nand costs',
                  'Review\nand submit',
                ],
                2 => ['Supplier', 'Products', 'Costs', 'Payment'],
                3 => [
                  'Supplier &\nreference',
                  'Products',
                  'Quantity\n& cost',
                  'Review',
                ],
                _ => ['Basic', 'Products', 'Costs', 'Review'],
              });
    return MkFormSteps(step: step, labels: labels, onStep: onStep);
  }
}
