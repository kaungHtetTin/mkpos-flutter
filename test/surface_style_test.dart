import 'package:flutter_test/flutter_test.dart';
import 'package:mkpos_mobile/core/theme/app_theme.dart';
import 'package:mkpos_mobile/core/theme/auth_theme.dart';
import 'package:mkpos_mobile/core/theme/sell_theme.dart';
import 'package:mkpos_mobile/core/theme/customer_form_theme.dart';
import 'package:mkpos_mobile/core/theme/checkout_theme.dart';
import 'package:mkpos_mobile/core/theme/navigation_theme.dart';

void main() {
  test(
    'all screen themes retain the auth card and input standard in both modes',
    () {
      for (final base in [AppTheme.light, AppTheme.dark]) {
        final reference = MkAuthStyle.theme(base);
        for (final theme in [
          base,
          MkAuthStyle.theme(base, signup: true),
          MkSellStyle.theme(base),
          MkCustomerFormStyle.theme(base),
          MkCheckoutStyle.theme(base),
          MkNavigationStyle.theme(base),
        ]) {
          expect(theme.cardTheme.shape, reference.cardTheme.shape);
          expect(theme.cardTheme.elevation, reference.cardTheme.elevation);
          expect(theme.cardTheme.color, reference.cardTheme.color);
          final input = theme.inputDecorationTheme,
              expected = reference.inputDecorationTheme;
          expect(input.enabledBorder, expected.enabledBorder);
          expect(input.focusedBorder, expected.focusedBorder);
          expect(input.errorBorder, expected.errorBorder);
          expect(input.disabledBorder, expected.disabledBorder);
          expect(input.contentPadding, expected.contentPadding);
          expect(input.fillColor, expected.fillColor);
        }
      }
    },
  );
}
