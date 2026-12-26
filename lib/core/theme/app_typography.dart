import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, TargetPlatform;
import 'package:material_ui/material_ui.dart';

abstract final class MkTypography {
  static const appBarTitle = TextStyle(
    letterSpacing: -.25,
    fontSize: 18,
    fontWeight: FontWeight.w700,
    height: 1.5,
  );
  static TextStyle toolbarTitle(double width, TextScaler scaler) =>
      width < scaler.scale(84)
      ? appBarTitle.copyWith(fontSize: 16)
      : appBarTitle;
  static const listItemTitle = TextStyle(
    letterSpacing: -.12,
    fontSize: 15,
    fontWeight: FontWeight.w600,
    height: 1.4,
  );
  static const figures = [FontFeature.tabularFigures()];
  static const caption = TextStyle(fontSize: 12, height: 1.4);
  static const badge = TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w600,
    height: 1.5,
  );
  static const fallback = ['NotoSansMyanmar'];
  static String get family => switch (defaultTargetPlatform) {
    TargetPlatform.iOS || TargetPlatform.macOS => 'CupertinoSystemText',
    _ => 'Inter',
  };
  static TextTheme get compactTextTheme {
    final base = textTheme;
    return base.copyWith(
      titleMedium: base.titleMedium!.merge(listItemTitle),
      titleSmall: base.titleSmall!.copyWith(height: 1.4),
      bodyMedium: base.bodyMedium!.copyWith(fontSize: 13, height: 1.5),
      bodySmall: base.bodySmall!.merge(caption),
      labelSmall: base.labelSmall!.merge(badge),
      labelMedium: base.labelMedium!.copyWith(height: 1.5),
    );
  }

  static TextTheme get textTheme => const TextTheme(
    displaySmall: TextStyle(
      fontSize: 32,
      fontWeight: FontWeight.w700,
      height: 1.5,
    ),
    headlineLarge: TextStyle(
      fontFeatures: figures,
      fontSize: 28,
      fontWeight: FontWeight.w700,
      height: 1.5,
    ),
    headlineMedium: TextStyle(
      fontFeatures: figures,
      fontSize: 24,
      fontWeight: FontWeight.w700,
      height: 1.5,
    ),
    headlineSmall: TextStyle(
      fontFeatures: figures,
      fontSize: 22,
      fontWeight: FontWeight.w600,
      height: 1.5,
    ),
    titleLarge: TextStyle(
      fontSize: 20,
      fontWeight: FontWeight.w600,
      height: 1.6,
    ),
    titleMedium: TextStyle(
      fontFeatures: figures,
      fontSize: 16,
      fontWeight: FontWeight.w600,
      height: 1.6,
    ),
    titleSmall: TextStyle(
      fontFeatures: figures,
      fontSize: 14,
      fontWeight: FontWeight.w600,
      height: 1.6,
    ),
    bodyLarge: TextStyle(fontSize: 16, height: 1.65),
    bodyMedium: TextStyle(fontSize: 14, height: 1.65),
    bodySmall: TextStyle(fontSize: 12, height: 1.65),
    labelLarge: TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w600,
      height: 1.6,
    ),
    labelMedium: TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w600,
      height: 1.6,
    ),
    labelSmall: TextStyle(
      fontFeatures: figures,
      fontSize: 11,
      fontWeight: FontWeight.w600,
      height: 1.6,
    ),
  ).apply(fontFamily: family, fontFamilyFallback: fallback);
}
