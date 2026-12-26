import 'package:material_ui/material_ui.dart';

import 'mk_ui.dart';
import 'mkpos_mark.g.dart';

/// Native and Flutter both center the mark in the full window. Safe insets
/// and text size affect only the content below it.
class MkStartupScreen extends StatelessWidget {
  final Widget? recovery;
  const MkStartupScreen({super.key, this.recovery});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      resizeToAvoidBottomInset: false,
      backgroundColor: theme.brightness == Brightness.dark
          ? const Color(0xff101820)
          : Colors.white,
      body: recovery != null
          ? SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(MkSpace.xl),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 400),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const _StartupMark(1),
                        const SizedBox(height: MkSpace.xl),
                        recovery!,
                      ],
                    ),
                  ),
                ),
              ),
            )
          : Stack(
              fit: StackFit.expand,
              children: [
                const Center(child: _OpeningMark()),
                Column(
                  children: [
                    const Spacer(),
                    Expanded(
                      child: SafeArea(
                        top: false,
                        child: Padding(
                          padding: const EdgeInsets.only(
                            top: MkposMark.size / 2 + MkSpace.lg,
                          ),
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.all(MkSpace.sm),
                            child: Semantics(
                              liveRegion: true,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const MkSpinner(size: 20),
                                  const SizedBox(height: MkSpace.lg),
                                  MkLabel(
                                    'Opening $mkAppName…',
                                    style: theme.textTheme.bodyMedium,
                                    textAlign: TextAlign.center,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
    );
  }
}

/// Start the sweep once the engine can actually show it. Cold starts can
/// spend more than the whole animation building and rasterizing frame one.
class _OpeningMark extends StatelessWidget {
  const _OpeningMark();
  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return const _StartupMark(1);
    return FutureBuilder<void>(
      future: WidgetsBinding.instance.waitUntilFirstFrameRasterized,
      builder: (context, frame) => TweenAnimationBuilder<double>(
        tween: Tween(
          begin: 0,
          end: frame.connectionState == ConnectionState.done ? 1 : 0,
        ),
        duration: const Duration(milliseconds: 950),
        builder: (context, progress, _) => _StartupMark(progress),
      ),
    );
  }
}

class _StartupMark extends StatelessWidget {
  const _StartupMark(this.progress);
  final double progress;
  @override
  Widget build(BuildContext context) => CustomPaint(
    key: const ValueKey('startup-mark'),
    size: const Size.square(MkposMark.size),
    painter: _MarkPainter(progress),
  );
}

class _MarkPainter extends CustomPainter {
  const _MarkPainter(this.progress);
  final double progress;
  @override
  void paint(Canvas canvas, Size size) {
    const bounds = Rect.fromLTWH(0, 0, MkposMark.size, MkposMark.size);
    canvas.scale(size.width / MkposMark.size);
    if (progress <= 0 || progress >= 1) {
      MkposMark.paint(canvas);
      return;
    }
    final t = Curves.easeInOut.transform(progress);
    // The smile lifts at the corners. Its baseline and the M stay fixed.
    canvas.saveLayer(bounds, Paint());
    MkposMark.paint(canvas, smileLift: .48 * t * (1 - t));
    final x = -60 + 280 * t;
    canvas.drawRect(
      bounds,
      Paint()
        ..blendMode = BlendMode.srcATop
        ..shader =
            const LinearGradient(
              colors: [Color(0x00ffffff), Color(0x80ffffff), Color(0x00ffffff)],
              begin: Alignment(-1, -.32),
              end: Alignment(1, .32),
            ).createShader(
              Rect.fromCenter(center: Offset(x, 64), width: 70, height: 70),
            ),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MarkPainter oldDelegate) =>
      progress != oldDelegate.progress;
}
