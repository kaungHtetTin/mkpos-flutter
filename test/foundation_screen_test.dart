import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mkpos_mobile/core/config/app_config.dart';
import 'package:mkpos_mobile/core/network/api_client.dart';
import 'package:mkpos_mobile/core/theme/app_theme.dart';
import 'package:mkpos_mobile/features/foundation/foundation_screen.dart';

Widget screen(Future<void> Function() check) => MaterialApp(
  theme: AppTheme.light,
  home: FoundationScreen(config: AppConfig(), checkConnection: check),
);

void main() {
  for (final size in [
    const Size(320, 800),
    const Size(768, 1024),
    const Size(1366, 900),
  ]) {
    testWidgets('fits ${size.width} without overflow', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(screen(() async {}));
      await tester.pumpAndSettle();
      expect(find.text('MKPOS Plus'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('connection action runs once while busy, then reports success', (
    tester,
  ) async {
    final pending = Completer<void>();
    var calls = 0;
    await tester.pumpWidget(
      screen(() {
        calls++;
        return pending.future;
      }),
    );
    await tester.tap(find.text('Check connection'));
    await tester.pump();
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    expect(calls, 1);
    pending.complete();
    await tester.pumpAndSettle();
    expect(find.text('Connected. The live API is healthy.'), findsOneWidget);
  });
  testWidgets('connection failure allows retry', (tester) async {
    var calls = 0;
    await tester.pumpWidget(
      screen(() async {
        if (++calls == 1) throw const ApiException('Offline.');
      }),
    );
    await tester.tap(find.text('Check connection'));
    await tester.pumpAndSettle();
    expect(find.text('Offline.'), findsOneWidget);
    await tester.tap(find.text('Check connection'));
    await tester.pumpAndSettle();
    expect(calls, 2);
    expect(find.text('Connected. The live API is healthy.'), findsOneWidget);
  });
}
