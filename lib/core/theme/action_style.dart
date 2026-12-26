import 'package:material_ui/material_ui.dart';

import 'design_tokens.dart';
import 'app_typography.dart';

/// Standard actions measured from View cart / Continue to checkout / Search.
abstract final class MkActionStyle {
  static const height = 42.0;
  static const padding = EdgeInsets.symmetric(horizontal: 12, vertical: 8);
  static const footerPadding = EdgeInsets.symmetric(
    horizontal: 17,
    vertical: 9,
  );
  static const footerWidth = 720.0;
  static TextStyle get text => TextStyle(
    fontFamily: MkTypography.family,
    fontFamilyFallback: MkTypography.fallback,
    fontSize: 13,
    height: 1.4,
    fontWeight: FontWeight.w600,
  );
  static ButtonStyle primary(Color fill, Color foreground) =>
      FilledButton.styleFrom(
        minimumSize: const Size(0, height),
        padding: padding,
        backgroundColor: fill,
        foregroundColor: foreground,
        elevation: 0,
        textStyle: text,
        tapTargetSize: MaterialTapTargetSize.padded,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MkRadius.card),
        ),
      );
  static ButtonStyle secondary(ColorScheme colors) => OutlinedButton.styleFrom(
    minimumSize: const Size(0, height),
    padding: padding,
    foregroundColor: colors.onPrimaryContainer,
    side: BorderSide(color: colors.outlineVariant),
    textStyle: text,
    tapTargetSize: MaterialTapTargetSize.padded,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(MkRadius.card),
    ),
  );
}
