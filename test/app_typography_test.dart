import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mkpos_mobile/core/theme/app_theme.dart';
import 'package:mkpos_mobile/core/theme/auth_theme.dart';
import 'package:mkpos_mobile/core/theme/navigation_theme.dart';
import 'package:mkpos_mobile/core/theme/sell_theme.dart';

void main() {
  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    test('shared text, inputs and actions use the $platform typeface', () {
      final previous = debugDefaultTargetPlatformOverride;
      addTearDown(() => debugDefaultTargetPlatformOverride = previous);
      debugDefaultTargetPlatformOverride = platform;
      final expected = platform == TargetPlatform.iOS
          ? 'CupertinoSystemText'
          : 'Inter';
      for (final base in [AppTheme.light, AppTheme.dark]) {
        for (final theme in [
          base,
          MkAuthStyle.theme(base),
          MkNavigationStyle.theme(base),
          MkSellStyle.theme(base),
        ]) {
          for (final style in [
            theme.textTheme.bodyLarge!,
            theme.textTheme.titleMedium!,
            theme.textTheme.labelLarge!,
            MkActionStyle.text,
          ]) {
            expect(style.fontFamily, expected);
            expect(style.fontFamilyFallback, contains('NotoSansMyanmar'));
          }
        }
      }
    });
  }
}
