import 'package:material_ui/material_ui.dart';

import 'app_theme.dart';

/// Source measurements: sell-reference.css and the final sell-module.css rules.
abstract final class MkSellStyle {
  static const inset = MkSpace.pageEdge;
  static const cardGap = MkSpace.listGap;
  static double productImageSize(BuildContext context) =>
      MediaQuery.sizeOf(context).width < 350 ||
          MediaQuery.textScalerOf(context).scale(14) > 19
      ? 48
      : 72;
  static const cartImage = Size(80, 88);
  static const customerRowHeight = 64.0;
  static const customerAvatarSize = 36.0;
  static const customerName = MkTypography.listItemTitle;
  static const customerSelected = MkTypography.caption;
  static BoxDecoration addButtonDecoration(ThemeData theme, bool enabled) =>
      BoxDecoration(
        color: enabled
            ? AppTheme.primary
            : theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(MkRadius.control),
        border: Border.all(
          color: enabled
              ? Colors.white.withValues(alpha: .16)
              : theme.colorScheme.outlineVariant,
        ),
        boxShadow: enabled
            ? [
                BoxShadow(
                  color: AppTheme.primary.withValues(alpha: .16),
                  blurRadius: 5,
                  offset: const Offset(0, 2),
                ),
              ]
            : [],
      );
  static const productTitle = MkTypography.listItemTitle;
  static const productDetail = MkTypography.caption;
  static const price = TextStyle(
    fontFeatures: [FontFeature.tabularFigures()],
    fontSize: 16,
    fontWeight: FontWeight.w700,
    height: 1.4,
  );
  static const label = TextStyle(fontSize: 12, height: 1.5);
  static const small = MkTypography.caption;
  static const stock = MkTypography.caption;
  static const heading = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w700,
    height: 1.4,
  );
  static const checkoutTotal = TextStyle(
    fontFeatures: [FontFeature.tabularFigures()],
    fontSize: 26,
    fontWeight: FontWeight.w700,
    height: 1.3,
  );
  static const receivedAmount = TextStyle(
    fontFeatures: [FontFeature.tabularFigures()],
    fontSize: 20,
    fontWeight: FontWeight.w600,
    height: 1.4,
  );
  static ThemeData theme(ThemeData base) {
    final colors = base.colorScheme;
    return base.copyWith(
      textTheme: base.textTheme
          .copyWith(
            bodyLarge: MkSurfaceStyle.inputText(colors),
            bodyMedium: base.textTheme.bodyMedium?.copyWith(
              fontSize: 13,
              height: 1.5,
            ),
            labelMedium: label.copyWith(
              color: colors.onSurfaceVariant,
              fontFamily: MkTypography.family,
              fontFamilyFallback: MkTypography.fallback,
            ),
            labelLarge: TextStyle(
              fontSize: 13,
              fontFamily: MkTypography.family,
              fontFamilyFallback: MkTypography.fallback,
              fontWeight: FontWeight.w600,
              height: 1.4,
            ),
          )
          .apply(bodyColor: colors.onSurface, displayColor: colors.onSurface),
      cardTheme: MkSurfaceStyle.card(colors),
      inputDecorationTheme: MkSurfaceStyle.input(colors),
    );
  }
}
