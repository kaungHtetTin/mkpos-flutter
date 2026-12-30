import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart' show MethodCall, StandardMethodCodec;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mkpos_mobile/core/ui/mk_ui.dart';

void main() {
  testWidgets('Predictive Back can cancel and commit after an opaque slide', (
    t,
  ) async {
    final nav = GlobalKey<NavigatorState>();
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        navigatorKey: nav,
        home: const Text('source'),
      ),
    );
    final route = MaterialPageRoute<void>(
      builder: (_) => const Text('details'),
    );
    nav.currentState!.push(route);
    await t.pumpAndSettle();
    Future<void> gesture(String method, [double? progress]) async {
      await t.binding.defaultBinaryMessenger.handlePlatformMessage(
        'flutter/backgesture',
        const StandardMethodCodec().encodeMethodCall(
          MethodCall(
            method,
            progress == null
                ? null
                : {
                    'touchOffset': [5.0, 300.0],
                    'progress': progress,
                    'swipeEdge': 0,
                  },
          ),
        ),
        (_) {},
      );
      await t.pump();
    }

    for (final end in ['cancelBackGesture', 'commitBackGesture']) {
      await gesture('startBackGesture', 0);
      await gesture('updateBackGestureProgress', .4);
      expect(nav.currentState!.userGestureInProgress, isTrue);
      expect(route.animation!.value, closeTo(.6, .01));
      await gesture(end);
      await t.pumpAndSettle();
      expect(nav.currentState!.userGestureInProgress, isFalse);
      expect(
        find.text(end == 'cancelBackGesture' ? 'details' : 'source'),
        findsOneWidget,
      );
    }
  });

  testWidgets('Reduced motion opens a page at its final position immediately', (
    t,
  ) async {
    final nav = GlobalKey<NavigatorState>();
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        navigatorKey: nav,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: const Text('source'),
      ),
    );
    nav.currentState!.push(
      MaterialPageRoute<void>(builder: (_) => const Text('details')),
    );
    await t.pump();
    // Navigator lays out a new route offstage for Hero discovery first.
    await t.pump(const Duration(milliseconds: 1));
    expect(t.getTopLeft(find.text('details')), Offset.zero);
    await t.pumpAndSettle();
  });

  for (final editor in [false, true]) {
    testWidgets(
      'Android ${editor ? "editor" : "page"} keeps content opaque on push and Back',
      (t) async {
        final root = GlobalKey();
        final nav = GlobalKey<NavigatorState>();
        final theme = AppTheme.light;
        const source = Color(0xffff0000);
        const target = Color(0xff0000ff);
        const destination = Column(
          children: [
            Expanded(
              child: ColoredBox(color: target, child: SizedBox.expand()),
            ),
            Spacer(),
          ],
        );
        await t.pumpWidget(
          RepaintBoundary(
            key: root,
            child: MaterialApp(
              navigatorKey: nav,
              theme: theme,
              home: const ColoredBox(color: source, child: SizedBox.expand()),
            ),
          ),
        );
        final route = editor
            ? PageRouteBuilder<void>(
                pageBuilder: (_, _, _) => destination,
                transitionsBuilder: (context, animation, secondary, child) =>
                    Theme.of(context).pageTransitionsTheme.buildTransitions(
                      ModalRoute.of(context)! as PageRoute,
                      context,
                      animation,
                      secondary,
                      child,
                    ),
              )
            : MaterialPageRoute<void>(builder: (_) => destination);
        nav.currentState!.push(route);

        // The upper stripe stands for dense text, the lower one for gaps between
        // lines. Even a transparent route body must mask the previous text.
        Future<void> check({bool settled = false}) async {
          final box =
              root.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final edge = t.getTopLeft(find.byWidget(destination)).dx;
          final colors = await t.runAsync(() async {
            final image = await box.toImage();
            try {
              final data = (await image.toByteData(
                format: ui.ImageByteFormat.rawRgba,
              ))!;
              int pixel(int x, int y) =>
                  data.getUint32(4 * (y * image.width + x)) >> 8;
              return [
                for (int x = 5; x < image.width; x += 10)
                  // Only the moving sheet's subpixel edge is antialiased.
                  if ((x - edge).abs() > 1) (x, pixel(x, 100), pixel(x, 500)),
              ];
            } finally {
              image.dispose();
            }
          });
          final old = (
            source.toARGB32() & 0xffffff,
            source.toARGB32() & 0xffffff,
          );
          final next = (
            target.toARGB32() & 0xffffff,
            theme.scaffoldBackgroundColor.toARGB32() & 0xffffff,
          );
          expect(
            colors!.every(
              (sample) =>
                  (sample.$2, sample.$3) ==
                  (!settled && sample.$1 < edge ? old : next),
            ),
            isTrue,
            reason:
                'Unexpected blended or transparent route pixels: ${colors.toSet()}',
          );
        }

        await t.pump();
        for (final ms in [36, 60, 72]) {
          await t.pump(Duration(milliseconds: ms));
          await check();
        }
        await t.pumpAndSettle();
        await check(settled: true);
        nav.currentState!.pop();
        await t.pump();
        for (final ms in [36, 60, 72]) {
          await t.pump(Duration(milliseconds: ms));
          await check();
        }
        await t.pumpAndSettle();
        expect(nav.currentState!.canPop(), isFalse);
      },
    );
  }
}
