import 'package:material_ui/material_ui.dart';

import 'app_theme.dart';

/// Capacitor filter-drawer.css and controls.css drawer choice overrides.
abstract final class MkFilterStyle {
  static const headerPadding = EdgeInsets.symmetric(
    horizontal: MkSpace.pageEdge,
    vertical: MkSpace.xs,
  );
  static const bodyPadding = EdgeInsets.symmetric(
    horizontal: MkSpace.pageEdge,
    vertical: MkSpace.sm,
  );
  static const title = TextStyle(
    fontSize: 14,
    height: 1.6,
    fontWeight: FontWeight.w600,
  );
  static const heading = TextStyle(
    fontSize: 14,
    height: 1.5,
    fontWeight: FontWeight.w600,
  );
  static const option = TextStyle(
    fontSize: 13,
    height: 1.5,
    fontWeight: FontWeight.w400,
  );
  static ThemeData theme(ThemeData base) => base.copyWith(
    filledButtonTheme: FilledButtonThemeData(
      style: MkActionStyle.primary(AppTheme.primary, Colors.white),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: MkActionStyle.secondary(base.colorScheme),
    ),
  );
}
