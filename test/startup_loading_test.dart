import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mkpos_mobile/app.dart';
import 'package:mkpos_mobile/core/config/app_config.dart';
import 'package:mkpos_mobile/core/network/api_client.dart';
import 'package:mkpos_mobile/core/network/paged_controller.dart';
import 'package:mkpos_mobile/core/storage/token_store.dart';
import 'package:mkpos_mobile/features/sell/sell_products_screen.dart';
import 'package:mkpos_mobile/core/ui/mk_ui.dart';

import 'package:mkpos_mobile/core/ui/startup_screen.dart';

import 'workspace_navigation_test.dart' as fixtures;

void main() {
  const mark = ValueKey('startup-mark');
  for (final screen in [
    const Size(360, 820),
    const Size(740, 320),
    const Size(768, 1024),
  ]) {
    testWidgets('Startup mark stays at the window center on $screen', (
      t,
    ) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = screen;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await t.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: MediaQuery(
            data: MediaQueryData(
              size: screen,
              padding: const EdgeInsets.fromLTRB(0, 44, 20, 12),
              textScaler: TextScaler.linear(2),
            ),
            child: const MkStartupScreen(),
          ),
        ),
      );
      for (final elapsed in [0, 350, 500]) {
        await t.pump(Duration(milliseconds: elapsed));
        final bounds = t.getRect(find.byKey(mark));
        expect(bounds.size, const Size.square(128));
        expect(bounds.center, screen.center(Offset.zero));
        expect(
          t.getTopLeft(find.byType(MkSpinner)).dy,
          greaterThan(bounds.bottom),
        );
      }
    });
  }
  testWidgets(
    'Reduced motion opens on the final mark and recovery remains scrollable',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(400, 270);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      Widget frame([Widget? recovery]) => MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(400, 270),
            disableAnimations: true,
          ),
          child: MkStartupScreen(recovery: recovery),
        ),
      );
      await t.pumpWidget(frame());
      await t.pumpAndSettle();
      expect(
        t
            .widget<CircularProgressIndicator>(
              find.byType(CircularProgressIndicator),
            )
            .value,
        isNotNull,
      );
      expect(t.getCenter(find.byKey(mark)), const Offset(200, 135));
      bool retried = false;
      await t.pumpWidget(
        frame(
          Column(
            children: [
              const Text('Unable to restore your session.'),
              MkButton(label: 'Retry', onPressed: () => retried = true),
            ],
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.byType(MkSpinner), findsNothing);
      await t.ensureVisible(find.text('Retry'));
      await t.pumpAndSettle();
      await t.tap(find.text('Retry'));
      expect(retried, isTrue);
    },
  );

  testWidgets(
    'one opening screen persists through session, workspace and first catalog; later loads stay local',
    (tester) async {
      final session = Completer<http.Response>(),
          workspace = Completer<http.Response>(),
          catalog = Completer<http.Response>();
      var productReads = 0, configReads = 0;
      final tokens = MemoryTokenStore();
      await tokens.write('fixture');
      final api = ApiClient(
        config: AppConfig(),
        tokens: tokens,
        client: MockClient((request) async {
          if (request.url.path.endsWith('/auth/me')) return session.future;
          if (request.url.path.endsWith('/app-config')) {
            configReads++;
            return workspace.future;
          }
          if (request.url.path.endsWith('/products')) {
            productReads++;
            return catalog.future;
          }
          if (request.url.path.endsWith('/categories')) {
            return fixtures.response([]);
          }
          if (request.url.path.endsWith('/settings')) {
            return fixtures.response({});
          }
          throw StateError('Unexpected request');
        }),
      );
      addTearDown(api.close);
      await tester.pumpWidget(MkposApp(config: AppConfig(), api: api));
      Future<void> frames() async {
        for (var i = 0; i < 8; i++) {
          await tester.pump(const Duration(milliseconds: 20));
        }
      }

      await frames();
      expect(find.text('Opening MKPOS Plus\u2026'), findsOneWidget);
      expect(configReads, 1);
      expect(productReads, 0);
      final initialMark = tester.element(find.byKey(mark));
      session.complete(fixtures.response(fixtures.session()));
      await frames();
      expect(find.text('Opening MKPOS Plus\u2026'), findsOneWidget);
      expect(find.byType(SellProductsScreen), findsNothing);
      workspace.complete(
        fixtures.response({
          'permissions': ['sell'],
        }),
      );
      await frames();
      expect(find.text('Opening MKPOS Plus\u2026'), findsOneWidget);
      expect(find.byType(SellProductsScreen), findsNothing);
      expect(tester.element(find.byKey(mark)), same(initialMark));
      catalog.complete(
        fixtures.response({
          'items': [
            {'id': 1, 'name': 'Product', 'price': 1000, 'stock': 10},
          ],
          'total': 1,
        }),
      );
      await tester.pumpAndSettle();
      expect(find.text('Opening MKPOS Plus\u2026'), findsNothing);
      expect(find.byType(SellProductsScreen), findsOneWidget);
      expect(productReads, 1);
      expect(configReads, 1);
      final c = tester
          .widget<SellProductsScreen>(find.byType(SellProductsScreen))
          .controller;
      var shellChanges = 0;
      c.navigation.addListener(() => shellChanges++);
      await c.setSearch('test');
      await tester.pumpAndSettle();
      expect(find.text('Opening MKPOS Plus\u2026'), findsNothing);
      expect(productReads, 2);
      expect(shellChanges, 0);
      c.add(c.products.items.first);
      expect(shellChanges, 1);
    },
  );

  test('refresh retains products and total until replacement and keeps rows on failure', () async {
    Completer<Object?>? pending;
    final list = PagedController(
      fetch: (_) async {
        if (pending != null) return await pending.future;
        return {
          'items': [
            {'id': 1},
          ],
          'total': 20,
        };
      },
    );
    addTearDown(list.dispose);
    await list.reload();
    pending = Completer<Object?>();
    final request = list.reload(preserveItems: true);
    expect(list.items.single['id'], 1);
    expect(list.total, 20);
    expect(list.refreshing, isTrue);
    pending.complete({
      'items': [
        {'id': 2},
      ],
      'total': 1,
    });
    await request;
    expect(list.error, isNull);
    expect(list.items.map((row) => row['id']), [2]);
    expect(list.refreshing, isFalse);
    pending = Completer<Object?>();
    final failed = list.reload(preserveItems: true);
    pending.completeError(Exception('offline'));
    await failed;
    expect(list.items.single['id'], 2);
    expect(list.error, isNotNull);
  });

  testWidgets(
    'initial loading shows one compact track and honors reduced motion',
    (tester) async {
      for (final reduced in [false, true]) {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: MediaQuery(
                data: MediaQueryData(disableAnimations: reduced),
                child: const MkLoadingState(),
              ),
            ),
          ),
        );
        final track = find.byType(LinearProgressIndicator);
        expect(track, findsOneWidget);
        expect(tester.getSize(track).height, 3);
        expect(
          tester.widget<LinearProgressIndicator>(track).value,
          reduced ? .6 : null,
        );
        expect(find.byType(MkSpinner), findsNothing);
      }
    },
  );

  testWidgets(
    'pull refresh overlays one track, keeps the rows and hides pagination',
    (tester) async {
      final pending = Completer<void>();
      final loading = ValueNotifier(false);
      addTearDown(loading.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MkRefreshIndicator(
              onRefresh: () async {
                loading.value = true;
                await pending.future;
                loading.value = false;
              },
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  const Text('Retained record'),
                  ValueListenableBuilder<bool>(
                    valueListenable: loading,
                    builder: (_, busy, _) => busy
                        ? const Column(
                            children: [
                              MkLoadingState(),
                              MkListFooter(status: MkListStatus.loading),
                            ],
                          )
                        : const SizedBox.shrink(),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      final row = find.text('Retained record');
      final before = tester.getTopLeft(row);
      final element = tester.element(row);
      await tester.drag(find.byType(ListView), const Offset(0, 400));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(loading.value, isTrue);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(find.byType(RefreshProgressIndicator), findsNothing);
      expect(find.byType(MkSpinner), findsNothing);
      expect(tester.element(row), same(element));
      expect(tester.getTopLeft(row), before);
      pending.complete();
      await tester.pumpAndSettle();
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(tester.getTopLeft(row), before);
    },
  );

  testWidgets(
    'pagination loading uses a compact footer instead of a page loading state',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: const MkListFooter(status: MkListStatus.loading),
          ),
        ),
      );
      expect(find.byType(MkLoadingState), findsNothing);
      expect(find.byType(MkSpinner), findsOneWidget);
    },
  );
}
