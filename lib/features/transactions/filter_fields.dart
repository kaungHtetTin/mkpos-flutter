part of 'transactions.dart';

const _periods = {
  'all': 'All time',
  'today': 'Today',
  'week': 'This week',
  'last7': 'Last 7 days',
  'last30': 'Last 30 days',
  'month': 'This month',
  'lastmonth': 'Last month',
  'year': 'This year',
  'custom': 'Custom range',
};
Map<String, String> _range(String preset, [DateTime? reference]) {
  final now = reference ?? DateTime.now(),
      today = DateTime(now.year, now.month, now.day);
  if (preset == 'all' || preset == 'custom') return {'preset': preset};
  final from = switch (preset) {
    'yesterday' => DateTime(now.year, now.month, now.day - 1),
    'week' => DateTime(now.year, now.month, now.day - today.weekday + 1),
    'last7' => DateTime(now.year, now.month, now.day - 6),
    'last30' => DateTime(now.year, now.month, now.day - 29),
    'month' => DateTime(now.year, now.month),
    'lastmonth' => DateTime(now.year, now.month - 1),
    'year' => DateTime(now.year),
    _ => today,
  };
  return {
    'preset': preset,
    'start': _date(from),
    'end': _date(
      preset == 'yesterday'
          ? from
          : preset == 'lastmonth'
          ? DateTime(now.year, now.month, 0)
          : today,
    ),
  };
}

String _matchingPeriod(String from, String to) {
  if (from.isEmpty && to.isEmpty) return 'all';
  for (final preset in _periods.keys) {
    final dates = _range(preset);
    if (dates['start'] == from && dates['end'] == to) return preset;
  }
  return 'custom';
}

class MkFilterDates extends StatelessWidget {
  const MkFilterDates(
    this.preset,
    this.from,
    this.to,
    this.onChanged, {
    super.key,
    this.reference,
    this.requireBoth = false,
    this.boundedPeriod = false,
  });
  final String preset, from, to;
  final bool requireBoth, boundedPeriod;
  final DateTime? reference;
  final void Function(String, String, String) onChanged;

  Future<void> choose(BuildContext context, String key) async {
    if (key != 'custom') {
      final values = _range(key, reference);
      onChanged(key, values['start'] ?? '', values['end'] ?? '');
      return;
    }
    final start = DateTime.tryParse(from), end = DateTime.tryParse(to);
    final selected = await showDateRangePicker(
      context: context,
      firstDate: DateTime(1900),
      lastDate: DateTime(2200),
      initialDateRange: start != null && end != null && !end.isBefore(start)
          ? DateTimeRange(start: start, end: end)
          : null,
    );
    if (selected != null && context.mounted) {
      onChanged('custom', _date(selected.start), _date(selected.end));
    }
  }

  @override
  Widget build(BuildContext context) => MkStack(
    children: [
      const MkLabel('Date range', style: MkFilterStyle.heading),
      Wrap(
        spacing: MkSpace.xs,
        children: [
          for (final e in _periods.entries) ...[
            if (e.key != 'all' || !boundedPeriod)
              ChoiceChip(
                label: MkLabel(e.value),
                selected: preset == e.key,
                showCheckmark: false,
                onSelected: (_) => choose(context, e.key),
              ),
            if (e.key == 'today' && boundedPeriod)
              ChoiceChip(
                label: const MkLabel('Yesterday'),
                selected: preset == 'yesterday',
                showCheckmark: false,
                onSelected: (_) => choose(context, 'yesterday'),
              ),
          ],
        ],
      ),
      _DateField(
        'From',
        from,
        (value) => onChanged(
          value.isEmpty && to.isEmpty ? 'all' : 'custom',
          value,
          to,
        ),
      ),
      _DateField(
        'To',
        to,
        (value) => onChanged(
          value.isEmpty && from.isEmpty ? 'all' : 'custom',
          from,
          value,
        ),
      ),
      if (from.isNotEmpty && to.isNotEmpty && from.compareTo(to) > 0)
        const MkNotice(
          message: 'End date must be on or after start date.',
          tone: MkTone.danger,
        )
      else if (requireBoth && from.isEmpty != to.isEmpty)
        const MkNotice(
          message: 'Select both dates or choose All time.',
          tone: MkTone.danger,
        ),
    ],
  );
}

Widget _filterMethods(
  Iterable<String> methods,
  String value,
  ValueChanged<String> onChanged,
) => MkFilterChoices(
  label: 'Payment method',
  value: value,
  options: {
    '': 'All methods',
    for (final m in methods)
      if (m.isNotEmpty) m: m,
    if (value.isNotEmpty) value: value,
  },
  onChanged: onChanged,
);
