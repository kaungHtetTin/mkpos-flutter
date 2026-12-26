import 'package:flutter/services.dart' show MethodCall;
import 'package:mkpos_mobile/features/printing/receipt_printer.dart';

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:mkpos_mobile/features/offline/native_store.dart';
import 'package:mkpos_mobile/features/offline/offline_store.dart' hide Row;

import 'package:mkpos_mobile/features/sell/sell_products_screen.dart';
import 'package:mkpos_mobile/features/sell/sell_controller.dart';
import 'package:mkpos_mobile/features/auth/auth_session.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart'
    show FlutterSecureStorage;

import 'workspace_navigation_test.dart' as h;
import 'purchase_test.dart' show tap, button;
import 'sell_test.dart' show product, go;
import 'ui_fonts.dart';

typedef Data = Map<String, dynamic>;

class Store extends OfflineStore {
  int catalogReads = 0;
  String? grant;
  final data = <String, String>{};
  bool full = false;
  @override
  Future<String?> readGrant() async => grant;
  @override
  Future<void> saveGrant(String? value) async {
    grant = value;
  }

  @override
  Future<Data?> read(String scope, String name) async {
    if (name == 'catalog') catalogReads++;
    final v = data['$scope/$name'];
    return v == null ? null : jsonDecode(v);
  }

  @override
  Future<void> write(String scope, String name, Data value) async {
    if (full) throw const FileSystemException();
    data['$scope/$name'] = jsonEncode(value);
  }

  @override
  Future<List<Data>> invoices(String scope) async => [
    for (final e in data.entries)
      if (e.key.startsWith('$scope/sale-')) jsonDecode(e.value) as Data,
  ];
}

class Fixture {
  late final h.Harness app;
  final store = Store();
  int settingsReads = 0, categoriesReads = 0;
  final posts = <Data>[];
  int status = 200;
  bool throwAfter = false, requirePin = false;
  Fixture() {
    app = h.Harness(
      sellHandler: (r) async {
        final path = r.url.path;
        if (path.endsWith('/settings')) {
          settingsReads++;
          return h.response({
            'shop_name': 'Market & Co',
            'currency': 'Ks',
            'payment_methods': 'Cash,KPay,Credit',
            'admin_pin_set': '1',
          });
        }
        if (path.endsWith('/categories')) {
          categoriesReads++;
          return h.response(['Tea']);
        }
        if (path.endsWith('/products')) {
          return h.response({
            'items': [
              {...product(1), 'barcode': 'ABC', 'category': 'Tea'},
              product(2),
            ],
            'total': 2,
          });
        }
        if (path.endsWith('/sales/offline-sync')) {
          posts.add(jsonDecode(r.body));
          if (requirePin && posts.last['authorization_pin'] != '1234') {
            return h.response({
              'code': 'admin_pin_required',
              'message': 'PIN required',
            }, 403);
          }
          if (throwAfter) throw http.ClientException('connection lost');
          return status != 200
              ? h.response({'message': 'Check stock'}, status)
              : h.response({
                  'id': 11,
                  'receipt_no': 'INV-11',
                  'already_synced': true,
                });
        }
        throw StateError('Unexpected $path');
      },
    );
  }
  Future<SellController> launch(
    WidgetTester t, {
    double width = 360,
    double scale = 1,
  }) async {
    await app.launch(t, offlineStore: store, width: width, scale: scale);
    return t
        .widget<SellProductsScreen>(find.byType(SellProductsScreen))
        .controller;
  }
}

Future<void> close(WidgetTester t) async {
  await t.pumpWidget(const SizedBox.shrink());
  await t.pumpAndSettle();
}

Future<void> capture(WidgetTester t, String name) async {
  if (Platform.environment['MKPOS_UI_SCREENSHOTS'] != '1') return;
  final boundary = t.renderObject<RenderRepaintBoundary>(
    find.byKey(const ValueKey('ui-audit-root')),
  );
  await t.runAsync(() async {
    final image = await boundary.toImage();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    await File('../artifacts/flutter-device-setup/ui-review/offline-$name.png')
        .writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

void main() {
  test(
    'Account deletion erases only this device account journal and catalog',
    () async {
      final root = await Directory.systemTemp.createTemp('mk-offline-delete');
      addTearDown(() => root.delete(recursive: true));
      final store = DeviceOfflineStore(directory: root);
      final first = 'a' * 64, second = 'b' * 64;
      await store.write(first, 'catalog', {'version': 1});
      await store.write(first, 'sale-1', {'id': 1});
      await store.write(second, 'sale-2', {'id': 2});
      await store.eraseAccount(first);
      expect(await store.read(first, 'catalog'), isNull);
      expect(await store.invoices(first), isEmpty);
      expect((await store.invoices(second)).single['id'], 2);
      await expectLater(store.eraseAccount('..'), throwsArgumentError);
    },
  );

  useUiFonts();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  test('Native catalog and independent invoices survive a restart and scope change', () async {
    final root = await Directory.systemTemp.createTemp('mk-offline');
    addTearDown(() => root.delete(recursive: true));
    final store = DeviceOfflineStore(directory: root);
    await store.write('shop', 'catalog', {
      'products': [product(1)],
    });
    await store.write('shop', 'sale-1', {'id': 1, 'status': 'pending'});
    await store.write('shop', 'sale-2', {'id': 2, 'status': 'pending'});
    await store.write('shop', 'sale-1', {'id': 1, 'status': 'synced'});
    final fresh = DeviceOfflineStore(directory: root);
    expect((await fresh.read('shop', 'catalog'))!['products'], hasLength(1));
    expect((await fresh.invoices('shop')).map((s) => s['status']), [
      'synced',
      'pending',
    ]);
    expect(await fresh.invoices('other'), isEmpty);
  });
  testWidgets(
    'Cached checkout, search, barcode, queue, Back and local receipt survive restart',
    (t) async {
      final f = Fixture(), c = await f.launch(t);
      expect(c.local!.ready, isTrue);
      expect(f.settingsReads, 1);
      expect(f.categoriesReads, 1);
      expect(c.local!.page({'sort': 'name_desc'})['items'].first['id'], 2);
      expect(c.local!.page({'sort': 'name_asc'})['items'].first['id'], 1);
      f.app.networkDown = true;
      await c.setSearch('sku-1');
      await t.pumpAndSettle();
      expect(c.offline, isTrue);
      expect(c.products.items, hasLength(1));
      expect(await c.barcode('abc'), isTrue);
      c.quantity(0, 2);
      c.payment(discount: '100', method: 'KPay');
      await go(t, '/sell/checkout');
      expect(c.totals.paid, 2900);
      expect(c.paymentMethods, ['Cash', 'KPay']);
      await tap(t, find.byKey(const ValueKey('complete-sale')));
      expect(c.completed, isTrue);
      expect(c.receipt!['html'], contains('Market &amp; Co'));
      expect(c.receipt!['sale']['receipt_no'], 'OFF-000001');
      expect(f.posts, isEmpty);
      await close(t);
      final before = f.store.catalogReads;
      final restored = await f.launch(t);
      expect(f.store.catalogReads - before, 1);
      expect(restored.offline, isTrue);
      expect(find.byTooltip('Shop chat'), findsNothing);
      expect(find.byTooltip('MKPOS AI assistant'), findsNothing);
      expect(restored.products.items.first['stock'], 10);
      restored.add(restored.products.items.first);
      await tap(t, find.byTooltip('Offline invoices'));
      await capture(t, 'pending');
      expect(find.text('OFF-000001'), findsOneWidget);
      // The native preview can remain pending in the widget harness. Wait for
      // the sheet transition, then verify it can close during the animation.
      final viewReceipt = find.text('View local receipt');
      await t.ensureVisible(viewReceipt);
      await t.pumpAndSettle();
      await t.tap(viewReceipt);
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      expect(find.text('Local receipt'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      await t.tap(find.byTooltip('Close panel'));
      await t.pumpAndSettle();
      await tap(t, find.byTooltip('Actions for OFF-000001'));
      expect(find.text('Print receipt'), findsWidgets);
      await tap(t, find.byTooltip('Close panel'));
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(h.route(t), '/sell');
      expect(restored.cart, hasLength(1));
      f.app.networkDown = false;
      await restored.local!.reconnect();
      await t.pumpAndSettle();
      expect(f.posts.single['paid_amount'], 2900);
      expect(f.posts.single['customer_id'], isNull);
      expect(restored.local!.sales.single['receipt_no'], 'INV-11');
      expect(restored.offline, isFalse);
      await close(t);
    },
  );
  testWidgets(
    'Ambiguous sync retries the same UUID, conflicts are isolated and explicitly retried',
    (t) async {
      final f = Fixture(), c = await f.launch(t);
      final pos = c.local!;
      pos.disconnect();
      for (var i = 0; i < 2; i++) {
        c.add(product(1));
        expect(await c.submit(), isTrue);
      }
      f.throwAfter = true;
      await pos.reconnect();
      expect(pos.count('pending'), 2);
      f.throwAfter = false;
      f.status = 409;
      await pos.reconnect();
      expect(pos.count('failed'), 2);
      expect(f.posts[0]['offline_sale_uuid'], f.posts[1]['offline_sale_uuid']);
      expect(
        f.posts[1]['offline_sale_uuid'],
        isNot(f.posts[2]['offline_sale_uuid']),
      );
      await t.pumpAndSettle();
      await h.drawerTo(t, 'offline');
      await capture(t, 'conflict');
      expect(find.text('Check stock'), findsWidgets);
      await button(t, 'Latest first');
      await tap(t, find.text('Oldest first'));
      expect(
        t.getTopLeft(find.text('OFF-000001')).dy,
        lessThan(t.getTopLeft(find.text('OFF-000002')).dy),
      );
      f.status = 200;
      await button(t, 'Retry');
      expect(pos.count('synced'), 1);
      expect(pos.count('failed'), 1);
      await pos.sync();
      expect(f.posts, hasLength(4));
      await close(t);
    },
  );
  testWidgets(
    'Below cost, named customer, lost storage and duplicate pay preserve a safe draft',
    (t) async {
      final f = Fixture(), c = await f.launch(t);
      c.add(product(1));
      c.payment(paid: '1500');
      f.app.networkDown = true;
      expect(await c.submit(), isFalse);
      expect(c.uncertain, isFalse);
      expect(c.offline, isTrue);
      c.chooseCustomer({'id': 3});
      expect(await c.submit(), isFalse);
      c.chooseCustomer(null);
      c.payment(discount: '800');
      expect(await c.submit(), isFalse);
      c.payment(discount: '0');
      f.store.full = true;
      expect(await c.submit(), isFalse);
      expect(c.cart, hasLength(1));
      expect(c.local!.sales, isEmpty);
      f.store.full = false;
      expect(await Future.wait([c.submit(), c.submit()]), [true, false]);
      expect(c.local!.sales, hasLength(1));
      expect(await f.store.restore(f.app.api, 'another-token'), isNull);
      expect(
        offlineAuthorized(AuthSession.fromPayload(h.session(valid: false)), {}),
        isFalse,
      );
      expect(
        offlineAuthorized(
          AuthSession.fromPayload(
            h.session(role: 'staff', permissions: ['products']),
          ),
          {},
        ),
        isFalse,
      );
      await close(t);
    },
  );
  testWidgets('Narrow large type fits connection controls and empty state', (
    t,
  ) async {
    final f = Fixture();
    await f.launch(t, width: 320, scale: 1.6);
    await h.drawerTo(t, 'offline');
    expect(find.text('No offline invoices'), findsOneWidget);
    expect(t.takeException(), isNull);
    await close(t);
  });

  testWidgets(
    'Manual sync processes only waiting invoices and refreshes the source',
    (t) async {
      final f = Fixture(), c = await f.launch(t);
      c.local!.disconnect();
      c.add(product(1));
      await c.submit();
      f.status = 429;
      await c.local!.reconnect();
      await t.pumpAndSettle();
      expect(c.local!.count('pending'), 1);
      await h.drawerTo(t, 'offline');
      f.status = 200;
      await tap(t, find.text('Sync now').first);
      expect(c.local!.count('synced'), 1);
      expect(f.posts, hasLength(2));
      expect(find.text('INV-11'), findsOneWidget);
      final calls = <MethodCall>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(ReceiptPrinter.channel, (call) async {
        calls.add(call);
        return 'sent';
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(ReceiptPrinter.channel, null),
      );
      await t.runAsync(
        () => ReceiptPrinter.document(
          c.receipt!,
          {},
          ReceiptPrinter.defaults,
        ).build(),
      );
      await tap(t, find.byTooltip('Actions for OFF-000001'));
      await tap(t, find.text('Print receipt'));
      expect(calls.single.method, 'print');
      expect(calls.single.arguments['html'], contains('OFF-000001'));
      expect(calls.single.arguments['html'], contains('INV-11'));
      await tap(t, find.byTooltip('Back to workspace'));
      expect(h.route(t), '/sell');
      await close(t);
    },
  );
  testWidgets(
    'Sign out removes offline access and preserves the original pending queue',
    (t) async {
      final f = Fixture(), c = await f.launch(t);
      final scope = c.local!.scope;
      c.local!.disconnect();
      c.add(product(1));
      await c.submit();
      await c.workspace.auth.signOut();
      await t.pumpAndSettle();
      expect(f.store.grant, isNull);
      expect(c.local, isNull);
      expect((await f.store.invoices(scope)).single['status'], 'pending');
      expect(f.posts, isEmpty);
      await close(t);
    },
  );
  testWidgets(
    'Narrow pending card and offline printer navigation retain the cart',
    (t) async {
      final f = Fixture(), c = await f.launch(t, width: 320, scale: 1.5);
      c.local!.disconnect();
      c.add(product(1));
      await c.submit();
      c.add(product(2));
      await t.pumpAndSettle();
      await h.drawerTo(t, 'settings');
      expect(h.route(t), '/settings/printer');
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(h.route(t), '/sell');
      expect(c.cart.single.id, 2);
      await h.drawerTo(t, 'offline');
      await t.drag(find.byType(ListView).last, const Offset(0, -430));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await close(t);
    },
  );

  testWidgets(
    'Background sync never prompts, interactive approval is not persisted',
    (t) async {
      final f = Fixture(), c = await f.launch(t);
      final pos = c.local!;
      pos.disconnect();
      c.add(product(1));
      await c.submit();
      f.requirePin = true;
      await pos.reconnect();
      expect(pos.count('failed'), 1);
      await pos.sync(retry: pos.sales.single, authorize: (_) async => '1234');
      expect(pos.count('synced'), 1);
      expect(f.posts.last['authorization_pin'], '1234');
      expect(f.store.data.values.join(), isNot(contains('authorization_pin')));
      await close(t);
    },
  );
}
