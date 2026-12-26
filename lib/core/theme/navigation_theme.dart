import 'package:material_ui/material_ui.dart';

import '../ui/icon_style.dart';

import 'app_theme.dart';

/// Measurements from navigation-reference.css, controls.css and sell-reference.css.
abstract final class MkNavigationStyle {
  static const contentWidth = 720.0;

  static const railWidth = 66.0;
  static const expandedWidth = 216.0;
  static double sidebarWidth(double available, {bool collapsed = false}) =>
      available < AppLayout.rail
      ? 0
      : available < AppLayout.desktop || collapsed
      ? railWidth
      : expandedWidth;
  static const drawerMaxWidth = 360.0;
  static const drawerFraction = .79;
  static double drawerWidth(double screenWidth) =>
      (screenWidth * drawerFraction).clamp(0, drawerMaxWidth).toDouble();
  static const headerHeight = 56.0;
  static const bottomHeight = 60.0;
  static const headerInset = 14.0;
  static const heading = TextStyle(
    fontSize: 11,
    height: 1.8,
    fontWeight: FontWeight.w600,
    letterSpacing: 1.25,
  );
  static const module = TextStyle(
    fontSize: 14,
    height: 1.8,
    fontWeight: FontWeight.w400,
  );
  static const bottomLabel = TextStyle(fontSize: 10, height: 1.6);
  static const account = TextStyle(
    fontSize: 13,
    height: 1.4,
    fontWeight: FontWeight.w600,
  );
  static const role = MkTypography.caption;
  static Color sidebar(Color primary) =>
      Color.lerp(primary, const Color(0xff090e16), .72)!;
  static Color mutedSurface(ThemeData theme) {
    final neutral = Color.lerp(AppTheme.primary, const Color(0xff687078), .85)!;
    final dark = theme.brightness == Brightness.dark;
    return Color.lerp(
      neutral,
      dark ? const Color(0xff10151c) : Colors.white,
      dark ? .55 : .90,
    )!;
  }

  static ThemeData theme(ThemeData base) => base.copyWith(
    drawerTheme: DrawerThemeData(
      backgroundColor: base.colorScheme.surface,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        minimumSize: const Size(44, 44),
        padding: EdgeInsets.zero,
        foregroundColor: base.colorScheme.onPrimaryContainer,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MkRadius.control),
        ),
      ).copyWith(foregroundBuilder: MkIconStyle.press),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        padding: EdgeInsets.zero,
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MkRadius.control),
        ),
      ),
    ),
  );
}
