import 'package:material_ui/material_ui.dart';

import 'design_tokens.dart';
import 'app_typography.dart';

/// App-wide card/input appearance, taken from the approved login/signup forms.
abstract final class MkSurfaceStyle {
  static const onHero = Color(0xffe8f5ef);
  static const hero = Color(0xff086b50);
  static const darkHero = Color(0xff104f42);
  static Color selectedFill(ColorScheme colors) =>
      Color.lerp(colors.surface, colors.primaryContainer, .54)!;
  static ShapeBorder selectedShape(ColorScheme colors) => cardShape.copyWith(
    side: BorderSide(color: colors.primary.withValues(alpha: .48)),
  );
  static const cardRadius = MkRadius.sheet;
  static const inputRadius = MkRadius.card;
  static const inputPadding = EdgeInsets.symmetric(
    horizontal: 11,
    vertical: 10,
  );
  static const panelPadding = EdgeInsets.fromLTRB(19, 18, 19, 22);
  static RoundedRectangleBorder get cardShape =>
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(cardRadius));
  static OutlineInputBorder border(Color color, {double width = 1}) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(inputRadius),
        borderSide: BorderSide(color: color, width: width),
      );
  static TextStyle inputText(ColorScheme colors, {bool compact = false}) =>
      TextStyle(
        fontFamily: MkTypography.family,
        fontFamilyFallback: MkTypography.fallback,
        fontSize: compact ? 13 : 14,
        height: 1.4,
        color: colors.onSurface,
      );
  static CardThemeData card(ColorScheme colors) => CardThemeData(
    color: colors.surface,
    surfaceTintColor: Colors.transparent,
    elevation: colors.brightness == Brightness.dark ? 0 : .5,
    shadowColor: const Color(0x10172b2a),
    margin: EdgeInsets.zero,
    shape: cardShape.copyWith(
      side: BorderSide(color: colors.outlineVariant, width: .65),
    ),
  );
  static InputDecorationTheme input(ColorScheme colors) => InputDecorationTheme(
    filled: true,
    fillColor: colors.surface,
    isDense: true,
    contentPadding: inputPadding,
    prefixIconConstraints: const BoxConstraints(minWidth: 40, minHeight: 41),
    suffixIconConstraints: const BoxConstraints(minWidth: 35, minHeight: 38),
    border: border(colors.outlineVariant),
    enabledBorder: border(
      Color.lerp(colors.outlineVariant, colors.onSurfaceVariant, .14)!,
    ),
    prefixIconColor: WidgetStateColor.resolveWith(
      (states) => states.contains(WidgetState.focused)
          ? colors.primary
          : colors.onSurfaceVariant,
    ),
    floatingLabelStyle: TextStyle(
      color: colors.primary,
      fontWeight: FontWeight.w600,
    ),
    disabledBorder: border(colors.outlineVariant),
    focusedBorder: border(colors.primary, width: 1.5),
    errorBorder: border(colors.error),
    focusedErrorBorder: border(colors.error),
    hintStyle: inputText(colors).copyWith(color: colors.onSurfaceVariant),
    helperStyle: inputText(colors).copyWith(
      fontSize: MkTypography.caption.fontSize,
      color: colors.onSurfaceVariant,
    ),
    helperMaxLines: 4,
    errorMaxLines: 4,
  );
  static BoxDecoration controlDecoration(ColorScheme colors) => BoxDecoration(
    color: colors.surface,
    border: Border.all(color: colors.outlineVariant),
    borderRadius: BorderRadius.circular(inputRadius),
  );
}
