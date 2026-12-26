import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

/// The original MKPOS M stays still while the smile dips and springs back.
class MkAuthMark extends StatefulWidget {
  const MkAuthMark({super.key, required this.size});
  final double size;
  @override
  State<MkAuthMark> createState() => _MkAuthMarkState();
}

class _MkAuthMarkState extends State<MkAuthMark>
    with SingleTickerProviderStateMixin {
  Timer? _pause;
  late final AnimationController _motion =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 1250),
      )..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          _pause = Timer(
            const Duration(milliseconds: 3150),
            () => _motion.forward(from: 0),
          );
        }
      });
  bool _enabled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final enabled =
        TickerMode.valuesOf(context).enabled &&
        !MediaQuery.disableAnimationsOf(context);
    if (enabled == _enabled) return;
    _enabled = enabled;
    _pause?.cancel();
    if (enabled) {
      _motion.forward(from: 0);
    } else {
      _motion.reset();
    }
  }

  @override
  void dispose() {
    _pause?.cancel();
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final svg = SvgPicture.asset(
      'assets/branding/mkpos-green.svg',
      excludeFromSemantics: true,
    );
    return RepaintBoundary(
      child: SizedBox.square(
        dimension: widget.size,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ClipRect(clipper: const _MarkClip(smile: false), child: svg),
            AnimatedBuilder(
              animation: _motion,
              child: ClipRect(
                clipper: const _MarkClip(smile: true),
                child: svg,
              ),
              builder: (context, child) {
                final phase = _motion.value * math.pi;
                final dip = math.pow(math.sin(phase), 2).toDouble();
                final wave = math.sin(phase * 2) * dip;
                return Transform.rotate(
                  angle: .085 * wave,
                  alignment: Alignment.bottomCenter,
                  child: Transform.scale(
                    key: const ValueKey('mkpos-smile'),
                    alignment: Alignment.bottomCenter,
                    scaleX: 1 - .14 * dip,
                    scaleY: 1 - .42 * dip + .20 * wave,
                    child: child,
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

// Split in the clear space between the two paths in the 128-unit SVG.
class _MarkClip extends CustomClipper<Rect> {
  const _MarkClip({required this.smile});
  final bool smile;
  @override
  Rect getClip(Size size) {
    final split = size.height * 92 / 128;
    return Rect.fromLTRB(
      0,
      smile ? split : 0,
      size.width,
      smile ? size.height : split,
    );
  }

  @override
  bool shouldReclip(_MarkClip oldClipper) => oldClipper.smile != smile;
}
