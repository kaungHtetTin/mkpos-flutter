import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mkpos_mobile/core/ui/mk_ui.dart';

void main() {
  testWidgets(
    'System reduced motion shows final amount and static content from first frame',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: true),
            child: Scaffold(
              body: MkMotion(
                enter: true,
                child: MkAmount('-12,345.50 Ks', countUp: true),
              ),
            ),
          ),
        ),
      );
      expect(find.text('-12,345.50 Ks'), findsOneWidget);
      expect(tester.binding.transientCallbackCount, 0);
    },
  );
  testWidgets(
    'Metric counts to the exact signed formatted value and does not restart on rebuild',
    (tester) async {
      Widget view() => MaterialApp(
        home: Scaffold(body: MkAmount('-12,345.50 Ks', countUp: true)),
      );
      await tester.pumpWidget(view());
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('-12,345.50 Ks'), findsNothing);
      await tester.pumpAndSettle();
      expect(find.text('-12,345.50 Ks'), findsOneWidget);
      await tester.pumpWidget(view());
      expect(find.text('-12,345.50 Ks'), findsOneWidget);
    },
  );
  testWidgets('Paged results wait for replacement data and ignore pagination', (
    tester,
  ) async {
    Widget view(int n, String filter) => MaterialApp(
      home: Scaffold(
        body: MkResults(
          filters: filter,
          count: n,
          child: const Text('results'),
        ),
      ),
    );
    await tester.pumpWidget(view(10, 'all'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(view(20, 'all'));
    expect(tester.binding.transientCallbackCount, 0);
    await tester.pumpWidget(view(0, 'new'));
    expect(tester.binding.transientCallbackCount, 0);
    await tester.pumpWidget(view(4, 'new'));
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    await tester.pumpAndSettle();
  });
}
