import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'design_tokens.dart';

/// Common toolbar geometry for workspace, authentication and standalone pages.
abstract final class MkAppBarStyle {
  static bool compactTransfers(BuildContext context) {
    final media = MediaQuery.of(context);
    return media.size.width - media.padding.horizontal - 2 * edge - 4 * target <
        media.textScaler.scale(54);
  }

  static const baseHeight = 56.0;
  static const edge = MkSpace.pageEdge,
      target = 48.0,
      titleGap = 6.0,
      maxWidth = 720.0;
  static double inset(double width) =>
      math.max(0, (width - maxWidth) / 2) + edge;
  static double height(BuildContext context) => math.max(
    baseHeight,
    MediaQuery.textScalerOf(context).scale(18) * 1.6 +
        MediaQuery.textScalerOf(context).scale(11) * 1.5 +
        1,
  );
  static ButtonStyle icon(ColorScheme colors) =>
      IconButton.styleFrom(
        minimumSize: const Size.square(target),
        maximumSize: const Size.square(target),
        padding: const EdgeInsets.all(11),
        shape: const CircleBorder(),
        overlayColor: colors.onSurface,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        foregroundColor: colors.onSurface,
      ).copyWith(
        foregroundBuilder: (context, states, child) {
          final pressed = states.contains(WidgetState.pressed);
          return AnimatedScale(
            scale: pressed ? 0.92 : 1,
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : Duration(milliseconds: pressed ? 100 : 150),
            curve: Curves.easeOutCubic,
            child: child,
          );
        },
      );
}
