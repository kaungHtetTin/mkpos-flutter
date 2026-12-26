import 'package:material_ui/material_ui.dart';

import 'app_theme.dart';
import 'sell_theme.dart';

/// Main Capacitor customer CRUD form: customer-reference.css.
abstract final class MkCustomerFormStyle {
  static const sectionTitle = TextStyle(
    fontSize: 14,
    height: 1.35,
    fontWeight: FontWeight.w600,
  );
  static const counter = TextStyle(fontSize: 11, height: 1.5);
  static ThemeData theme(ThemeData base) {
    final theme = MkSellStyle.theme(base);
    return theme.copyWith(
      textTheme: theme.textTheme.copyWith(
        labelMedium: TextStyle(
          fontSize: 13,
          height: 1.5,
          fontFamily: MkTypography.family,
          fontFamilyFallback: MkTypography.fallback,
          color: base.colorScheme.onSurfaceVariant,
        ),
      ),
      inputDecorationTheme: MkSurfaceStyle.input(base.colorScheme).copyWith(
        constraints: const BoxConstraints(minHeight: AppLayout.touchTarget),
      ),
    );
  }
}
