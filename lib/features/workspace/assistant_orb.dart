import 'package:flutter/rendering.dart'
    show BoxHitTestResult, RenderSemanticsAnnotations, RenderParagraph;
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:material_ui/material_ui.dart';

import '../../core/ui/mk_ui.dart';
import 'assistant_shortcut.dart';

/// Limit the overlay to browsing surfaces. New forms remain unobstructed.
bool canFloatAssistant(String path) {
  if (path == '/sell' || path == '/sell/offline-sales') return true;
  if (path.startsWith('/sell/')) return false;
  if (path.split('/').length == 2) return true;
  if (const {
    '/reports/product-sales',
    '/settings/about',
    '/settings/prices',
    '/shop/orders',
    '/shop/customers',
    '/shop/reviews',
    '/shop/report',
    '/shop/catalog',
    '/shop/promotions',
    '/shop/contacts',
    '/shop/delivery',
    '/shop/methods',
    '/shop/sales-ai/topups',
  }.contains(path)) {
    return true;
  }
  return RegExp(
    r'^/(products|sales|purchases|customers|suppliers|shop/orders)/[0-9]+$',
  ).hasMatch(path);
}

class AssistantOrb extends StatefulWidget {
  const AssistantOrb({
    super.key,
    required this.shortcut,
    required this.browsing,
    required this.layoutRevision,
    required this.content,
    required this.label,
    required this.onOpen,
  });
  final GlobalKey content;
  final AssistantShortcut shortcut;
  final ValueListenable<bool> browsing;
  final ValueListenable<int> layoutRevision;
  final String label;
  final VoidCallback onOpen;

  @override
  State<AssistantOrb> createState() => _AssistantOrbState();
}

class _AssistantOrbState extends State<AssistantOrb> {
  bool hidden = false;
  Offset? drag;
  static const target = 48.0;
  static const inset = 3.0;
  double? _adjustedY;

  // Probe the page underneath, excluding the floating overlay itself. Only
  // check when settled, so list scrolling and dragging stay inexpensive.
  void _avoidButtons(Offset preferred, double limit) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || drag != null || widget.browsing.value) return;
      final page = widget.content.currentContext?.findRenderObject();
      final overlay = context.findRenderObject();
      if (page is! RenderBox ||
          overlay is! RenderBox ||
          !page.hasSize ||
          !overlay.hasSize ||
          overlay.size.isEmpty) {
        return;
      }
      final origin = page.globalToLocal(
        overlay.localToGlobal(const Offset(inset, inset)),
      );
      // Probe both edges and the center once the scroll settles.

      bool blocked(double y) {
        for (final offset in const [
          Offset(24, 24),
          Offset(8, 24),
          Offset(40, 24),
          Offset(18, 6),
          Offset(18, 42),
          Offset(5, 12),
          Offset(5, 36),
          Offset(43, 12),
          Offset(43, 36),
        ]) {
          final hits = BoxHitTestResult();
          page.hitTest(
            hits,
            position: origin + Offset(preferred.dx, y) + offset,
          );
          for (final hit in hits.path) {
            final node = hit.target;
            if (node is RenderParagraph &&
                node
                    .getBoxesForSelection(
                      TextSelection(
                        baseOffset: 0,
                        extentOffset: node.text.toPlainText().length,
                      ),
                    )
                    .any(
                      (box) => box.toRect().contains(
                        node.globalToLocal(
                          page.localToGlobal(
                            origin + Offset(preferred.dx, y) + offset,
                          ),
                        ),
                      ),
                    )) {
              return true;
            }
            if (node is RenderSemanticsAnnotations &&
                node.properties.button == true &&
                node.size.width <= 72) {
              return true;
            }
          }
        }
        return false;
      }

      double? adjusted;
      if (blocked(preferred.dy)) {
        // Search nearby gaps first, then move further for dense tables.
        for (final shift in const [
          52,
          -52,
          26,
          -26,
          80,
          -80,
          104,
          -104,
          156,
          -156,
          208,
          -208,
          260,
          -260,
          312,
          -312,
        ]) {
          final y = (preferred.dy + shift).clamp(0.0, limit);
          if (!blocked(y)) {
            adjusted = y;
            break;
          }
        }
      }
      if (_adjustedY != adjusted) setState(() => _adjustedY = adjusted);
    });
  }

  @override
  Widget build(BuildContext context) => ModalRoute.isCurrentOf(context) == false
      ? const SizedBox.shrink()
      : LayoutBuilder(
          builder: (context, box) {
            final prefs = widget.shortcut;
            final reduced = MediaQuery.disableAnimationsOf(context);
            // Leave the lower corner to the page's Add button and pinned actions.
            final dx = box.maxWidth - target - 2 * inset;
            final dy = box.maxHeight - target - inset - 84;
            if (hidden || dx <= 0 || dy <= 0) return const SizedBox.shrink();
            Offset clamp(Offset point) =>
                Offset(point.dx.clamp(0, dx), point.dy.clamp(0, dy));
            final preferred = Offset(
              prefs.right ? dx : 0,
              prefs.heightFraction * dy,
            );
            final position = clamp(
              drag ?? Offset(preferred.dx, _adjustedY ?? preferred.dy),
            );
            return Stack(
              clipBehavior: Clip.none,
              children: [
                AnimatedPositioned(
                  duration: drag != null || reduced
                      ? Duration.zero
                      : const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  left: inset + position.dx,
                  top: inset + position.dy,
                  width: target,
                  height: target,
                  child: GestureDetector(
                    excludeFromSemantics: true,
                    onLongPress: () {
                      setState(() => hidden = true);
                      Future.delayed(const Duration(seconds: 25), () {
                        if (mounted) setState(() => hidden = false);
                      });
                    },
                    onPanStart: (_) => setState(() => drag = position),
                    onPanUpdate: (event) => setState(
                      () => drag = clamp((drag ?? position) + event.delta),
                    ),
                    onPanCancel: () => setState(() => drag = null),
                    onPanEnd: (_) {
                      final point = clamp(drag ?? position);
                      setState(() => drag = null);
                      prefs.move(point.dx >= dx / 2, point.dy / dy);
                    },
                    child: IconButton(
                      key: const ValueKey('wyne-wyne-orb'),
                      tooltip: widget.label,
                      onPressed: widget.onOpen,
                      style: IconButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: const Size.square(target),
                        shape: const CircleBorder(),
                      ),
                      icon: ListenableBuilder(
                        listenable: Listenable.merge([
                          widget.browsing,
                          widget.layoutRevision,
                        ]),
                        builder: (context, child) {
                          final scrolling = widget.browsing.value;
                          if (!scrolling && drag == null) {
                            _avoidButtons(preferred, dy);
                          }
                          return AnimatedSlide(
                            offset: scrolling && drag == null
                                ? Offset(prefs.right ? .55 : -.55, 0)
                                : Offset.zero,
                            duration: MkIconStyle.duration(context),
                            child: AnimatedScale(
                              scale: scrolling && drag == null ? .62 : 1,
                              duration: MkIconStyle.duration(context),
                              curve: Curves.easeOutCubic,
                              child: child,
                            ),
                          );
                        },
                        child: RepaintBoundary(
                          child: AnimatedContainer(
                            duration: reduced
                                ? Duration.zero
                                : const Duration(milliseconds: 120),
                            width: 44,
                            height: 44,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  Color.lerp(
                                    AppTheme.primary,
                                    const Color(0xff26be90),
                                    drag == null ? .48 : .7,
                                  )!,
                                  AppTheme.primary,
                                ],
                              ),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: .65),
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: AppTheme.primary.withValues(
                                    alpha: .24,
                                  ),
                                  blurRadius: drag == null ? 10 : 16,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: SvgPicture.asset(
                              'assets/navigation/wyne-wyne.svg',
                              width: 25,
                              height: 25,
                              excludeFromSemantics: true,
                              colorFilter: const ColorFilter.mode(
                                Colors.white,
                                BlendMode.srcIn,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        );
}
