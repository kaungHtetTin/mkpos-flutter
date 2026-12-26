import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

Duration mkDuration(BuildContext context, [int ms = 180]) =>
    MediaQuery.disableAnimationsOf(context)
    ? Duration.zero
    : Duration(milliseconds: ms);

enum MkEffect { reveal, pulse, step, shake, chart, row }

/// Animates a change without replacing the subtree, scroll position or focus.
class MkMotion extends StatefulWidget {
  const MkMotion({
    super.key,
    this.value,
    this.enter = false,
    this.effect = MkEffect.reveal,
    required this.child,
  });
  final Object? value;
  final bool enter;
  final MkEffect effect;
  final Widget child;
  @override
  State<MkMotion> createState() => _MotionState();
}

class _MotionState extends State<MkMotion> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this, value: 1);
  bool _first = true;
  double direction = 1;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else if (_first && widget.enter) {
      _play();
    }
    _first = false;
  }

  void _play() {
    _controller.duration = Duration(
      milliseconds: switch (widget.effect) {
        MkEffect.chart => 440,
        MkEffect.shake => 240,
        MkEffect.step => 200,
        _ => 180,
      },
    );
    _controller.forward(from: 0);
  }

  @override
  void didUpdateWidget(MkMotion oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value == widget.value ||
        MediaQuery.disableAnimationsOf(context)) {
      return;
    }
    if (widget.effect == MkEffect.shake && widget.value == null) return;
    direction =
        widget.value is int &&
            oldWidget.value is int &&
            (widget.value as int) < (oldWidget.value as int)
        ? -1
        : 1;
    _play();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    child: widget.child,
    builder: (_, child) {
      final t = _controller.value;
      final eased = Curves.easeOutCubic.transform(t);
      final wave = math.sin(t * math.pi);
      return switch (widget.effect) {
        MkEffect.row => Transform.translate(
          offset: Offset(0, 10 * (1 - eased)),
          child: Opacity(opacity: .58 + .42 * eased, child: child),
        ),
        MkEffect.pulse => Transform.scale(scale: 1 + .16 * wave, child: child),
        MkEffect.shake => Transform.translate(
          offset: Offset(4 * math.sin(t * 4 * math.pi) * (1 - t), 0),
          child: child,
        ),
        MkEffect.step => Transform.translate(
          offset: Offset(direction * 16 * (1 - eased), 0),
          child: Opacity(opacity: .55 + .45 * eased, child: child),
        ),
        MkEffect.chart => ClipRect(clipper: _ChartClip(eased), child: child),
        MkEffect.reveal => Opacity(
          opacity:
              (widget.enter ? 0.0 : .64) + (widget.enter ? 1.0 : .36) * eased,
          child: Transform.scale(scale: .985 + .015 * eased, child: child),
        ),
      };
    },
  );
}

class _ChartClip extends CustomClipper<Rect> {
  const _ChartClip(this.progress);
  final double progress;
  @override
  Rect getClip(Size size) =>
      Offset.zero & Size(size.width * progress, size.height);
  @override
  bool shouldReclip(_ChartClip oldClipper) => oldClipper.progress != progress;
}

class MkDrawnCheck extends StatelessWidget {
  const MkDrawnCheck({
    super.key,
    required this.color,
    required this.size,
    this.circle = false,
  });
  final Color color;
  final double size;
  final bool circle;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    duration: mkDuration(context, 260),
    tween: Tween(
      begin: MediaQuery.disableAnimationsOf(context) ? 1 : 0,
      end: 1,
    ),
    curve: Curves.easeOutCubic,
    builder: (_, v, _) => CustomPaint(
      size: Size.square(size),
      painter: _CheckPainter(v, color, circle),
    ),
  );
}

class _CheckPainter extends CustomPainter {
  const _CheckPainter(this.progress, this.color, this.circle);
  final double progress;
  final Color color;
  final bool circle;
  @override
  void paint(Canvas canvas, Size size) {
    final d = size.width;
    final pen = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = d * .09;
    if (circle) {
      canvas.drawCircle(size.center(Offset.zero), d * .44, pen);
      canvas.translate(d * .19, d * .19);
      canvas.scale(.62);
    }
    final line = Path()
      ..moveTo(d * .12, d * .52)
      ..lineTo(d * .39, d * .77)
      ..lineTo(d * .88, d * .24);
    final metric = line.computeMetrics().first;
    canvas.drawPath(metric.extractPath(0, metric.length * progress), pen);
  }

  @override
  bool shouldRepaint(_CheckPainter old) =>
      old.progress != progress || old.color != color || old.circle != circle;
}

/// Wait for filtered results before revealing them. Appends stay still.
class MkResults extends StatefulWidget {
  const MkResults({
    super.key,
    required this.filters,
    required this.count,
    required this.child,
  });
  final Object filters;
  final int count;
  final Widget child;
  @override
  State<MkResults> createState() => _ResultsState();
}

class _ResultsState extends State<MkResults> {
  int revision = 0;
  bool pending = false;
  @override
  void didUpdateWidget(MkResults oldWidget) {
    super.didUpdateWidget(oldWidget);
    pending = pending || widget.filters != oldWidget.filters;
    if (widget.count > 0 && pending) {
      revision++;
      pending = false;
    }
  }

  @override
  Widget build(BuildContext context) =>
      MkMotion(value: revision, child: widget.child);
}
