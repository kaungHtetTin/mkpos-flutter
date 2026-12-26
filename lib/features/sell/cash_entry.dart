import 'dart:math' as math;

/// Only edits the tender draft; totals and paid/credit clamps stay in SaleTotals.
String editCashEntry(String value, String key, {int? start, int? end}) {
  var from = (start ?? value.length).clamp(0, value.length);
  final to = (end ?? from).clamp(from, value.length);
  if (key == 'backspace') {
    if (from == to && from > 0) from--;
    return value.replaceRange(from, to, '');
  }
  if (!RegExp(r'^(\d{1,2}|\.)$').hasMatch(key)) return value;
  var next = value
      .replaceRange(from, to, key)
      .replaceFirst(RegExp(r'^0+(?=\d)'), '');
  if (!RegExp(r'^\d*\.?\d*$').hasMatch(next)) return value;
  if (next.startsWith('.')) next = '0$next';
  return next.replaceAll('.', '').length <= 15 ? next : value;
}

/// Convenient next tender amounts, derived from the total rather than fixtures.
List<int> cashSuggestions(int total) {
  if (total <= 0) return [];
  final base = math
      .pow(
        10,
        math.max(0, ((math.log(math.max(1, total - 1)) / math.ln10).floor())),
      )
      .toInt();
  return {
    for (final step in [base, base * 5]) ((total ~/ step) + 1) * step,
  }.toList()..sort();
}
