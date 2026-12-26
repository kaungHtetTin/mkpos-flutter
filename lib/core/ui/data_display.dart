import 'motion.dart';
import 'mk_icons.dart';
import 'icon_style.dart';
import '../l10n/mk_locale.dart';

import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import 'layout.dart';
import 'feedback.dart';

class MkAmount extends StatelessWidget {
  final String value;
  final TextStyle? style;
  final Alignment alignment;
  final bool countUp;
  const MkAmount(
    this.value, {
    super.key,
    this.style,
    this.alignment = Alignment.centerLeft,
    this.countUp = false,
  });
  @override
  Widget build(BuildContext context) {
    Widget text(String label) => Text(
      label,
      key: ValueKey(value),
      maxLines: 1,
      softWrap: false,
      style: (style ?? Theme.of(context).textTheme.titleMedium)?.copyWith(
        fontFeatures: MkTypography.figures,
      ),
    );
    Widget fit(String label) => FittedBox(
      alignment: alignment,
      fit: BoxFit.scaleDown,
      child: text(label),
    );
    if (!countUp || MediaQuery.disableAnimationsOf(context)) {
      return MkReveal(value: value, alignment: alignment, child: fit(value));
    }
    final match = RegExp(r'^([^0-9]*)(\d[\d,]*)(\.\d+)?([^0-9]*)$')
        .firstMatch(value);
    if (match == null) return fit(value);
    final number = double.tryParse(
      match[2]!.replaceAll(',', '') + (match[3] ?? ''),
    );
    if (number == null || !number.isFinite || number > 1e15) return fit(value);
    final precision = (match[3]?.length ?? 1) - 1;
    if (precision > 6) return fit(value);
    return Semantics(
      label: value,
      excludeSemantics: true,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: number),
        duration: mkDuration(context, 440),
        curve: Curves.easeOutCubic,
        builder: (_, amount, _) {
          if (amount == number) return fit(value);
          final parts = amount.toStringAsFixed(precision).split('.');
          if (match[2]!.contains(',')) {
            parts[0] = parts[0].replaceAllMapped(
              RegExp(r'(\d)(?=(\d{3})+$)'),
              (m) => '${m[1]},',
            );
          }
          return fit('${match[1]}${parts.join(".")}${match[4]}');
        },
      ),
    );
  }
}

class MkMetricDelta extends StatelessWidget {
  const MkMetricDelta({
    super.key,
    required this.current,
    required this.previous,
    required this.change,
    this.expense = false,
  });
  final double current, previous;
  final String change;
  final bool expense;

  @override
  Widget build(BuildContext context) {
    final delta = current - previous;
    final tone = delta == 0
        ? MkTone.neutral
        : (delta > 0) != expense
        ? MkTone.success
        : MkTone.danger;
    final percent = previous > 0 ? delta.abs() / previous * 100 : null;
    return Row(
      children: [
        Expanded(
          child: MkLabel(
            'Change in amount',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        const SizedBox(width: MkSpace.sm),
        Flexible(
          child: Align(
            alignment: Alignment.centerRight,
            child: MkBadge(
              percent == null || !percent.isFinite || delta == 0
                  ? change
                  : '$change · ${percent.toStringAsFixed(1)}%',
              literal: true,
              tone: tone,
              icon: delta == 0
                  ? MkIcons.minus
                  : delta > 0
                  ? MkIcons.arrowUpRight
                  : MkIcons.arrowDownRight,
            ),
          ),
        ),
      ],
    );
  }
}

/// A miniature of the same ordered observations shown in the full chart.
class MkSparkline extends StatelessWidget {
  const MkSparkline(this.values, {super.key});
  final List<double> values;
  @override
  Widget build(BuildContext context) {
    if (values.length < 2 || values.any((v) => !v.isFinite)) {
      return const SizedBox.shrink();
    }
    return ExcludeSemantics(
      child: MkMotion(
        enter: true,
        value: Object.hashAll(values),
        effect: MkEffect.chart,
        child: CustomPaint(
          size: const Size(72, 24),
          painter: _TrendPainter(values, Theme.of(context).colorScheme.primary),
        ),
      ),
    );
  }
}

class _TrendPainter extends CustomPainter {
  const _TrendPainter(this.values, this.color);
  final List<double> values;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    var low = values.first, high = low;
    for (final value in values) {
      if (value < low) {
        low = value;
      }
      if (value > high) {
        high = value;
      }
    }
    final line = Path();
    late Offset point;
    for (var i = 0; i < values.length; i++) {
      final ratio = high == low ? .5 : (values[i] - low) / (high - low);
      point = Offset(
        3 + (size.width - 6) * i / (values.length - 1),
        3 + (size.height - 6) * (1 - ratio),
      );
      if (i == 0) {
        line.moveTo(point.dx, point.dy);
      } else {
        line.lineTo(point.dx, point.dy);
      }
    }
    canvas.drawPath(
      line,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(point, 2.6, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_TrendPainter old) =>
      old.values != values || old.color != color;
}

/// Keep adjacent totals level, with enough room for localized labels.
class MkMetricPair extends StatelessWidget {
  final Widget first, second;
  final bool stackForLargeText;
  const MkMetricPair(
    this.first,
    this.second, {
    super.key,
    this.stackForLargeText = true,
  });

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final stack =
          box.maxWidth < 280 ||
          (stackForLargeText &&
              MediaQuery.textScalerOf(context).scale(12) > 17);
      return Align(
        alignment: Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: stack ? AppLayout.maxForm : AppLayout.tablet,
          ),
          child: stack
              ? MkStack(children: [first, second])
              : IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: first),
                      const SizedBox(width: MkSpace.listGap),
                      Expanded(child: second),
                    ],
                  ),
                ),
        ),
      );
    },
  );
}

class MkMetricCard extends StatelessWidget {
  final String label, value;
  final String? hint;
  final Widget icon;
  final bool literal, amount;
  final MkTone tone;
  final VoidCallback? onTap;
  const MkMetricCard({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.hint,
    this.tone = MkTone.neutral,
    this.literal = false,
    this.amount = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final highlighted = tone == MkTone.primary;
    final secondary = highlighted
        ? MkSurfaceStyle.onHero
        : colors.onSurfaceVariant;
    final foreground = highlighted
        ? Colors.white
        : tone == MkTone.danger
        ? colors.error
        : colors.onSurface;
    final iconColor = highlighted
        ? Colors.white
        : tone == MkTone.danger
        ? colors.error
        : tone == MkTone.warning
        ? MkTokens.of(context).warning.foreground
        : colors.primary;
    final large = MediaQuery.textScalerOf(context).scale(12) > 16;
    final body = InkWell(
      onTap: onTap,
      customBorder: MkSurfaceStyle.cardShape,
      child: Padding(
        padding: MkSpace.cardPadding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(
              children: [
                Expanded(
                  child: MkLabel(
                    label,
                    literal: literal,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: secondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (!large) ...[
                  const SizedBox(width: MkSpace.xs),
                  Container(
                    width: 26,
                    height: 26,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: iconColor.withValues(
                        alpha: highlighted ? .14 : .09,
                      ),
                      borderRadius: BorderRadius.circular(MkRadius.control),
                    ),
                    child: IconTheme(
                      data: IconThemeData(color: iconColor, size: 17),
                      child: icon,
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: MkSpace.labelGap),
            Row(
              children: [
                Expanded(
                  child: MkAmount(
                    value,
                    countUp: true,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontSize: amount ? 16 : 23,
                      height: 1.3,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                      color: foreground,
                    ),
                  ),
                ),
                if (onTap != null)
                  MkIcon(MkIcons.chevronRight, size: 18, color: secondary),
              ],
            ),
            if (hint != null)
              MkLabel(
                hint!,
                style: theme.textTheme.bodySmall?.copyWith(color: secondary),
              ),
          ],
        ),
      ),
    );
    return highlighted ? MkHighlightPanel(child: body) : Card(child: body);
  }
}

class MkAvatar extends StatelessWidget {
  final String name;
  final ImageProvider? image;
  const MkAvatar({super.key, required this.name, this.image});
  @override
  Widget build(BuildContext context) {
    final words = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .take(2);
    final initials = words
        .map((word) => word.characters.first)
        .join()
        .toUpperCase();
    return CircleAvatar(
      backgroundImage: image,
      backgroundColor: Theme.of(context).colorScheme.primaryContainer,
      foregroundColor: Theme.of(context).colorScheme.onPrimaryContainer,
      child: image == null ? Text(initials.isEmpty ? '?' : initials) : null,
    );
  }
}

class MkKeyValue extends StatelessWidget {
  final String label;
  final String value;
  const MkKeyValue(this.label, this.value, {super.key});
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final scale = MediaQuery.textScalerOf(context);
      final valueStyle = Theme.of(context).textTheme.titleSmall
          ?.copyWith(fontFeatures: MkTypography.figures);
      var stack = box.maxWidth < 240 || scale.scale(14) > 21;
      // Let a long amount or identifier use the whole line before it wraps.
      if (!stack && value.length >= 10 && box.hasBoundedWidth) {
        final measure = TextPainter(
          text: TextSpan(text: value, style: valueStyle),
          textScaler: scale,
          textDirection: Directionality.of(context),
          maxLines: 1,
        )..layout(maxWidth: (box.maxWidth - MkSpace.md) / 2);
        stack = measure.didExceedMaxLines;
        measure.dispose();
      }
      final labelWidget = MkLabel(
        label,
        style: Theme.of(context).textTheme.bodyMedium
            ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
      );
      final valueWidget = Text(
        value,
        style: valueStyle,
        textAlign: stack ? TextAlign.start : TextAlign.end,
      );
      return stack
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                labelWidget,
                const SizedBox(height: MkSpace.xs),
                valueWidget,
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: labelWidget),
                const SizedBox(width: MkSpace.md),
                Expanded(child: valueWidget),
              ],
            );
    },
  );
}

/// Long trailing values wrap below text on narrow screens / larger text sizes.
class MkRecordTile extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;
  const MkRecordTile({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.onTap,
  });
  @override
  Widget build(BuildContext context) => Card(
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppLayout.touchTarget),
        child: Padding(
          padding: EdgeInsets.all(MkTokens.of(context).itemGap),
          child: LayoutBuilder(
            builder: (context, box) {
              final stacked =
                  box.maxWidth < 360 ||
                  MediaQuery.textScalerOf(context).scale(14) > 21;
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (leading != null) ...[
                    leading!,
                    const SizedBox(width: MkSpace.md),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        if (subtitle != null)
                          Text(
                            subtitle!,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        if (stacked && trailing != null) ...[
                          const SizedBox(height: MkSpace.sm),
                          trailing!,
                        ],
                      ],
                    ),
                  ),
                  if (!stacked && trailing != null) ...[
                    const SizedBox(width: MkSpace.md),
                    Flexible(child: trailing!),
                  ],
                  if (onTap != null)
                    const Padding(
                      padding: EdgeInsets.only(left: MkSpace.sm),
                      child: MkIcon(MkIcons.chevronRight, size: 20),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    ),
  );
}
