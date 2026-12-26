import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mkpos_mobile/core/ui/auth_mark.dart';

void main() {
  testWidgets(
    'Green smile greets again after a pause and respects reduced motion',
    (t) async {
      Widget mark({bool reduced = false}) => MediaQuery(
        data: MediaQueryData(disableAnimations: reduced),
        child: const Directionality(
          textDirection: TextDirection.ltr,
          child: Center(child: MkAuthMark(size: 128)),
        ),
      );
      final smile = find.byKey(const ValueKey('mkpos-smile'));
      double height() => t.widget<Transform>(smile).transform.entry(1, 1);
      await t.pumpWidget(mark());
      await t.pump();
      await t.pump(const Duration(milliseconds: 625));
      expect(height(), lessThan(.7));
      await t.pump(const Duration(milliseconds: 625));
      expect(height(), closeTo(1, .001));
      await t.pump(const Duration(milliseconds: 16));
      await t.pump(const Duration(milliseconds: 3150));
      await t.pump(const Duration(milliseconds: 625));
      expect(height(), lessThan(.7));
      await t.pumpWidget(mark(reduced: true));
      await t.pump(const Duration(seconds: 5));
      expect(height(), 1);
      expect(t.hasRunningAnimations, isFalse);
    },
  );
}
