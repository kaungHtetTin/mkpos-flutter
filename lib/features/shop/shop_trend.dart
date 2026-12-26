part of 'orders.dart';

class _ShopTrend extends StatelessWidget {
  final ShopOrdersController c;
  final OrderData data;
  final bool table;
  final VoidCallback toggle;
  const _ShopTrend(this.c, this.data, this.table, this.toggle);
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme,
        days = orderRows(data['trend']),
        currency = data['currency'];
    String t(String s) => _t(c, s);
    String money(dynamic n) => '${reportNumber(n)} $currency';
    Widget legend(String title, Color color) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        MkIcon(MkIcons.dot, size: 8, color: color),
        const SizedBox(width: 4),
        Flexible(child: _small(context, title)),
      ],
    );
    Widget total(String label, String value) => Expanded(
      child: Column(
        children: [
          Text(value, style: _strong, textAlign: TextAlign.center),
          Text(
            t(label),
            style: const TextStyle(fontSize: 11),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
    Widget line(
      String date,
      String sales,
      String orders, {
      bool header = false,
    }) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: DefaultTextStyle(
        style: TextStyle(
          fontSize: 12,
          color: colors.onSurface,
          fontWeight: header ? FontWeight.bold : FontWeight.normal,
        ),
        child: Row(
          children: [
            Expanded(flex: 4, child: Text(date)),
            Expanded(flex: 5, child: Text(sales, textAlign: TextAlign.end)),
            Expanded(flex: 3, child: Text(orders, textAlign: TextAlign.end)),
          ],
        ),
      ),
    );
    return MkPanel(
      child: MkStack(
        children: [
          Row(
            children: [
              Expanded(child: Text(t('Daily sales trend'), style: _strong)),
              Flexible(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    style: TextButton.styleFrom(
                      tapTargetSize: MaterialTapTargetSize.padded,
                    ),
                    onPressed: toggle,
                    child: Text(
                      t(table ? 'Show chart' : 'Show daily table'),
                      style: const TextStyle(fontSize: 12),
                      textAlign: TextAlign.end,
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (!table)
            Wrap(
              alignment: WrapAlignment.start,
              runSpacing: 4,
              spacing: 18,
              children: [
                legend("${t('Completed sales')} ($currency)", colors.primary),
                legend(
                  t('Completed orders (right axis)'),
                  colors.primary.withValues(alpha: .36),
                ),
              ],
            ),
          if (days.isEmpty)
            Text(t('No data for this period.'))
          else if (table) ...[
            Text(t('Daily completed sales'), style: _strong),
            line(t('Date'), t('Sales'), t('Orders'), header: true),
            for (final item in days) ...[
              const Divider(height: 1),
              line(
                item['date'],
                money(item['sales']),
                reportNumber(item['orders']),
              ),
            ],
          ] else
            Semantics(
              label: t('Daily completed sales and completed orders'),
              image: true,
              child: SizedBox(
                height: 148,
                child: CustomPaint(
                  painter: _TrendPainter(
                    days,
                    colors,
                    Theme.of(context).textTheme.bodySmall!,
                  ),
                ),
              ),
            ),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: colors.primaryContainer.withValues(alpha: .5),
              borderRadius: BorderRadius.circular(MkRadius.control),
            ),
            child: IntrinsicHeight(
              child: Row(
                children: [
                  total('Completed sales', money(data['summary']['sales'])),
                  const VerticalDivider(width: 12),
                  total(
                    'Completed orders',
                    reportNumber(data['summary']['completed_orders']),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TrendPainter extends CustomPainter {
  final List<OrderData> days;
  final ColorScheme colors;
  final TextStyle style;
  const _TrendPainter(this.days, this.colors, this.style);
  @override
  void paint(Canvas canvas, Size size) {
    final raw = days.fold<double>(
      1,
      (v, r) => math.max(v, saleNumber(r['sales'])),
    );
    final step = math.pow(10, (math.log(raw) / math.ln10).floor());
    final maximum = (raw / step).ceil() * step;
    final orders = days.fold<double>(
      4,
      (v, r) => math.max(v, saleNumber(r['orders'])),
    );
    final rightMax = (orders / 4).ceil() * 4;
    const left = 45.0, top = 10.0;
    final right = size.width - 33,
        bottom = size.height - 22,
        span = bottom - top;
    void label(String text, double x, double y, double anchor) {
      final painter = TextPainter(
        text: TextSpan(
          text: text,
          style: style.copyWith(
            fontSize: 10,
            height: 1.1,
            color: colors.onSurfaceVariant,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      painter.paint(
        canvas,
        Offset(
          (x - painter.width * anchor)
              .clamp(0, math.max(0.0, size.width - painter.width))
              .toDouble(),
          y - painter.height / 2,
        ),
      );
      painter.dispose();
    }

    String tick(num value) => value >= 1e9
        ? '${reportNumber(value / 1e9)}B'
        : value >= 1e6
        ? '${reportNumber(value / 1e6)}M'
        : value >= 1000
        ? '${reportNumber(value / 1000)}K'
        : reportNumber(value);
    final grid = Paint()..color = colors.outlineVariant;
    for (var i = 0; i <= 4; i++) {
      final y = bottom - span * i / 4;
      canvas.drawLine(Offset(left, y), Offset(right, y), grid);
      label(tick(maximum * i / 4), left - 6, y, 1);
      label(tick(rightMax * i / 4), right + 6, y, 0);
    }
    final bars = Paint()..color = colors.primary.withValues(alpha: .22);
    final path = Path(), points = <Offset>[];
    final width = math.min(14.0, (right - left) * .77 / days.length);
    final labels = math.max(
      2,
      math.min(days.length, ((right - left) / 62).floor()),
    );
    final indices = {
      for (var i = 0; i < labels; i++)
        (i * (days.length - 1) / (labels - 1)).round(),
    };
    for (final (i, r) in days.indexed) {
      final x = days.length == 1
          ? (right + left) / 2
          : left + i * (right - left) / (days.length - 1);
      final y = bottom - saleNumber(r['sales']) / maximum * span;
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTRB(
            x - width / 2,
            bottom - saleNumber(r['orders']) / rightMax * span,
            x + width / 2,
            bottom,
          ),
          topLeft: const Radius.circular(3),
          topRight: const Radius.circular(3),
        ),
        bars,
      );
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
      points.add(Offset(x, y));
      if (indices.contains(i)) {
        label(_reportDate(r['date'], short: true), x, bottom + 14, .5);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = colors.primary
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeJoin = StrokeJoin.round,
    );
    if (days.length <= 31) {
      final dots = Paint()..color = colors.primary;
      for (final p in points) {
        canvas.drawCircle(p, 2.3, dots);
      }
    }
  }

  @override
  bool shouldRepaint(_TrendPainter old) =>
      old.days != days || old.colors != colors || old.style != style;
}
