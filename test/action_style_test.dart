import 'package:flutter_test/flutter_test.dart';
import 'package:mkpos_mobile/core/theme/app_theme.dart';
import 'package:mkpos_mobile/core/theme/sell_theme.dart';
import 'package:mkpos_mobile/core/theme/filter_theme.dart';
import 'package:mkpos_mobile/core/theme/customer_form_theme.dart';

void main() {
  test(
    'filter and form actions retain the Sell primary and secondary dimensions',
    () {
      for (final base in [AppTheme.light, AppTheme.dark]) {
        final reference = MkSellStyle.theme(base).filledButtonTheme.style!;
        for (final theme in [
          base,
          MkSellStyle.theme(base),
          MkFilterStyle.theme(base),
          MkCustomerFormStyle.theme(base),
        ]) {
          for (final style in [
            theme.filledButtonTheme.style!,
            theme.outlinedButtonTheme.style!,
          ]) {
            expect(
              style.minimumSize?.resolve({}),
              reference.minimumSize?.resolve({}),
            );
            expect(style.padding?.resolve({}), reference.padding?.resolve({}));
            expect(
              style.textStyle?.resolve({}),
              reference.textStyle?.resolve({}),
            );
            expect(style.shape?.resolve({}), reference.shape?.resolve({}));
          }
        }
      }
    },
  );
}
