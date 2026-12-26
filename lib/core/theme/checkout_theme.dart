import 'package:material_ui/material_ui.dart';

import 'app_theme.dart';
import 'sell_theme.dart';

/// Approved phone/tablet payment-workspace concept.
abstract final class MkCheckoutStyle {
  static const tabletWidth = AppLayout.workspace;
  static const workspaceWidth = 1280.0;
  static const paymentWidth = AppLayout.maxForm;
  static const controlHeight = AppLayout.touchTarget;
  static const amountTopPadding = MkSpace.md;
  static const paymentOptionTopPadding = MkSpace.sm;
  static const inset = MkSpace.pageEdge;
  static const gap = MkSpace.sm;
  static const tightGap = MkSpace.xs;
  // Explicit exception to the app-wide outlined input style for checkout money.
  static UnderlineInputBorder moneyBorder(Color color, {double width = 1}) =>
      UnderlineInputBorder(
        borderSide: BorderSide(color: color, width: width),
      );
  static const moneyPadding = EdgeInsets.symmetric(vertical: MkSpace.xs);
  static const amount = TextStyle(
    fontSize: 32,
    height: 1.2,
    fontWeight: FontWeight.w700,
  );
  static const received = TextStyle(
    fontSize: 24,
    height: 1.25,
    fontWeight: FontWeight.w600,
  );
  static const discount = TextStyle(
    fontSize: 16,
    height: 1.25,
    fontWeight: FontWeight.w600,
  );
  static const title = TextStyle(
    fontSize: 14,
    height: 1.4,
    fontWeight: FontWeight.w700,
  );
  static const body = TextStyle(fontSize: 13, height: 1.4);
  static const label = TextStyle(fontSize: 13, height: 1.4);
  static ThemeData theme(ThemeData base) {
    final theme = MkSellStyle.theme(base);
    return theme.copyWith(
      scaffoldBackgroundColor: base.colorScheme.surface,
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(0, controlHeight),
          padding: const EdgeInsets.symmetric(horizontal: 4),
          foregroundColor: base.colorScheme.onPrimaryContainer,
          textStyle: TextStyle(
            fontFamily: MkTypography.family,
            fontFamilyFallback: MkTypography.fallback,
            fontSize: 13,
            height: 1.5,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }
}
