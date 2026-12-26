import 'package:material_ui/material_ui.dart';

import 'mobile_messages.g.dart';
import 'native_messages.dart';

/// Translate presentation copy only. Never pass stored names, messages,
/// identifiers, input values, API parameters or export data through this lookup.
extension MkLocale on BuildContext {
  String tr(String source) =>
      Localizations.maybeLocaleOf(this)?.languageCode == 'my'
      ? myanmarText(source)
      : source;
  String paymentLabel(String method) =>
      const {
        'Cash',
        'Card',
        'Credit',
        'Bank transfer',
        'Banking Pay',
        'Wallet Pay',
        'FOC',
      }.contains(method)
      ? tr(method)
      : method;
  String? trOptional(String? source) => source == null ? null : tr(source);
}

final _messages = <String, String>{...mobileMessages, ...nativeMessages};
final _aliases = <String, String>{
  for (final e in _messages.entries) _key(e.key): e.value,
};
final _punctuation = RegExp(r'[.!?…: *]+$');
String _key(String text) => text
    .toLowerCase()
    .replaceAll('’', "'")
    .replaceAll('–', '-')
    .replaceFirst(_punctuation, '');
final _parameters = RegExp(r'\$(\d+)');
// The web app scopes count patterns to individual pages. Limit them to
// numbers here so a command ending with a noun cannot become a count.
final _countPattern = RegExp(
  r'^\^\(\.\+\) (?:record|customer|supplier|payment|purchase|plan|line|item|product)s\?\$$',
);
RegExp _compile(String key) => RegExp(
  _countPattern.hasMatch(key) ? key.replaceFirst('(.+)', r'([\d,]+)') : key,
);
final _patterns = [
  for (final e in {...nativePatterns, ...mobilePatterns}.entries)
    (_compile(e.key), e.value),
];
final _clock = RegExp(r'^(\d{1,2}:\d\d) (AM|PM)$');
final _date = RegExp(
  r'\b(\d{1,2}) (Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec) (\d{4})\b',
);
const _months = {
  'Jan': 'ဇန်နဝါရီ',
  'Feb': 'ဖေဖော်ဝါရီ',
  'Mar': 'မတ်',
  'Apr': 'ဧပြီ',
  'May': 'မေ',
  'Jun': 'ဇွန်',
  'Jul': 'ဇူလိုင်',
  'Aug': 'ဩဂုတ်',
  'Sep': 'စက်တင်ဘာ',
  'Oct': 'အောက်တိုဘာ',
  'Nov': 'နိုဝင်ဘာ',
  'Dec': 'ဒီဇင်ဘာ',
};

String myanmarText(String source) {
  final text = source.trim();
  if (text.isEmpty || !_latin.hasMatch(text)) return source;
  final translated = _translate(text);
  return translated == text ? source : source.replaceFirst(text, translated);
}

final _latin = RegExp('[a-zA-Z]');
String _translate(String text) {
  final direct = _messages[text] ?? _aliases[_key(text)];
  if (direct != null) return direct;
  if (text.length > 512) return text;
  for (final (pattern, format) in _patterns) {
    final match = pattern.firstMatch(text);
    if (match != null) {
      return format.replaceAllMapped(
        _parameters,
        (p) => match[int.parse(p[1]!)] ?? '',
      );
    }
  }
  for (final sep in [' · ', ' • ', '\n', ' – ', ' - ']) {
    if (text.contains(sep)) return text.split(sep).map(myanmarText).join(sep);
  }
  final time = _clock.firstMatch(text);
  if (time != null) return '${_messages[time[2]]} ${time[1]}';
  final date = text.replaceAllMapped(
    _date,
    (m) => '${m[1]} ${_months[m[2]]} ${m[3]}',
  );
  if (date != text) return date;
  final suffix = RegExp(r'^(.+) (\([^()]+\))$').firstMatch(text);
  if (suffix != null) {
    final label = _messages[suffix[1]] ?? _aliases[_key(suffix[1]!)];
    if (label != null) return '$label ${suffix[2]}';
  }
  return text;
}

/// A const-friendly label that subscribes to locale changes in the nearest app.
class MkLabel extends StatelessWidget {
  const MkLabel(
    this.text, {
    super.key,
    this.literal = false,
    this.style,
    this.textAlign,
    this.maxLines,
    this.overflow,
    this.softWrap,
    this.textScaler,
  });
  final String text;
  final bool literal;
  final TextStyle? style;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow? overflow;
  final bool? softWrap;
  final TextScaler? textScaler;
  @override
  Widget build(BuildContext context) => Text(
    literal ? text : context.tr(text),
    style: style,
    textAlign: textAlign,
    maxLines: maxLines,
    overflow: overflow,
    softWrap: softWrap,
    textScaler: textScaler,
  );
}
