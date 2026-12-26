import 'package:material_ui/material_ui.dart';

import '../ui/icon_style.dart';

import 'app_theme.dart';

/// Kept in the shared theme layer so authentication pages use one design.
abstract final class MkAuthStyle {
  static const gap = 12.0;
  static const brand = TextStyle(
    fontSize: 35,
    fontWeight: FontWeight.w800,
    height: 1.1,
    letterSpacing: -1.2,
  );
  static const heading = TextStyle(
    fontSize: 26,
    fontWeight: FontWeight.w700,
    height: 1.3,
    letterSpacing: -.6,
  );
  static const header = TextStyle(
    fontSize: 20,
    fontWeight: FontWeight.w700,
    height: 1.3,
    letterSpacing: -.4,
  );
  static const caption = TextStyle(fontSize: 13, height: 1.5);
  static const forgot = TextStyle(
    fontSize: 12,
    height: 1.5,
    fontWeight: FontWeight.w600,
  );
  static ThemeData theme(ThemeData base, {bool signup = false}) {
    final colors = base.colorScheme;
    final body = TextStyle(
      fontFamily: MkTypography.family,
      fontFamilyFallback: MkTypography.fallback,
      fontSize: 14,
      height: 1.5,
      color: colors.onSurface,
    );
    final text = base.textTheme.copyWith(
      bodyLarge: body.copyWith(fontSize: signup ? 13 : 14, height: 1.4),
      bodyMedium: body,
      bodySmall: body.copyWith(fontSize: 10),
      labelMedium: body.copyWith(
        fontSize: signup ? 12 : 14,
        height: 1.4,
        color: colors.onSurfaceVariant,
        fontWeight: FontWeight.w400,
      ),
      labelLarge: body.copyWith(
        fontSize: 16,
        height: 1.5,
        fontWeight: FontWeight.w700,
      ),
      titleMedium: heading.copyWith(
        fontFamily: MkTypography.family,
        fontFamilyFallback: MkTypography.fallback,
        color: colors.onSurface,
      ),
    );
    final link = TextButton.styleFrom(
      foregroundColor: colors.primary,
      minimumSize: Size.zero,
      padding: EdgeInsets.zero,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      textStyle: body.copyWith(fontSize: 13, fontWeight: FontWeight.w700),
    );
    return base.copyWith(
      textTheme: text,
      extensions: [
        ...base.extensions.values.where((value) => value is! MkTokens),
        base.extension<MkTokens>()!.copyWith(itemGap: gap),
      ],
      appBarTheme: base.appBarTheme.copyWith(
        titleTextStyle: header.copyWith(
          fontFamily: MkTypography.family,
          fontFamilyFallback: MkTypography.fallback,
          color: colors.onSurface,
        ),
      ),
      cardTheme: MkSurfaceStyle.card(colors),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(35, 38),
          padding: EdgeInsets.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          foregroundColor: colors.onSurfaceVariant,
        ).copyWith(foregroundBuilder: MkIconStyle.press),
      ),
      inputDecorationTheme: MkSurfaceStyle.input(colors).copyWith(
        hintStyle: MkSurfaceStyle.inputText(
          colors,
          compact: signup,
        ).copyWith(color: colors.onSurfaceVariant),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppTheme.primary,
          foregroundColor: Colors.white,
          elevation: 0,
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.all(8),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          textStyle: text.labelLarge,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(MkRadius.card),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(style: link),
      outlinedButtonTheme: OutlinedButtonThemeData(style: link),
    );
  }
}
