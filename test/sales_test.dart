import 'ui_fonts.dart';

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mkpos_mobile/core/ui/mk_ui.dart';
import 'package:mkpos_mobile/features/printing/receipt_printer.dart';
import 'package:mkpos_mobile/features/purchases/purchase_documents.dart';
import 'package:mkpos_mobile/features/transactions/transactions.dart';

import 'workspace_navigation_test.dart' as h;
import 'purchase_test.dart' show tap, button, product;

const sale = {
  'id': 8,
  'receipt_no': 'INV-008',
  'customer_id': 4,
  'customer_name': 'Mya',
  'created_at': '2026-12-04 12:15:00',
  'subtotal': 24000,
  'discount': 1000,
  'total': 23000,
  'paid_amount': 15000,
  'credit_amount': 8000,
  'payment_method': 'Cash',
  'item_count': 1,
  'items': [
    {
      'product_name': 'Green tea',
      'product_id': 7,
      'quantity': 2,
      'foc_quantity': 1,
      'unit_price': 12000,
      'unit_name': 'Box',
      'price_type': 'Retail',
      'line_total': 24000,
    },
  ],
};

class SalesFixture {
  final queries = <Map>[], writes = <Map>[];
  Map<String, dynamic>? receipt;
  bool online = false, pin = false, paged = false;
  Future<void> launch(
    WidgetTester t, {
    double width = 393,
    double scale = 1,
    bool staff = false,
  }) async {
    final harn = h.Harness(
      role: staff ? 'staff' : 'owner',
      permissions: staff ? ['sales', 'sell'] : [],
      sellHandler: (r) async {
        final path = r.url.path;
        final row = {...sale, if (online) 'source': 'ecommerce'};
        if (r.method != 'GET') {
          final body = jsonDecode(r.body) as Map;
          if (pin && body['admin_pin'] != '1234') {
            return h.response({
              'code': 'admin_pin_required',
              'message': 'Enter PIN',
            }, 403);
          }
          writes.add(body);
          return h.response(row);
        }
        if (path.endsWith('/sales')) {
          queries.add(r.url.queryParameters);
          if (paged) {
            if (r.url.queryParameters.containsKey('q')) {
              return h.response({'items': [], 'total': 0});
            }
            if (r.url.queryParameters['offset'] == '0') {
              return h.response({
                'items': [
                  for (var i = 0; i < 20; i++)
                    {...row, 'id': i, 'receipt_no': 'Order-$i'},
                ],
                'total': 22,
              });
            }
            if (queries.length == 2) {
              return h.response({'message': 'Page unavailable'}, 500);
            }
            return h.response({
              'items': [
                {...row, 'id': 19, 'receipt_no': 'Order-19'},
                {...row, 'id': 20, 'receipt_no': 'Order-20'},
              ],
              'total': 22,
            });
          }
          return h.response({
            'items': [row],
            'total': 1,
          });
        }
        if (path.endsWith('/sales/8')) return h.response(row);
        if (path.endsWith('/sales/8/receipt')) {
          if (receipt != null) return h.response(receipt!);
          return h.response({'message': 'Receipt unavailable'}, 422);
        }
        if (path.endsWith('/products')) {
          return h.response({
            'items': [product],
            'total': 1,
          });
        }
        if (path.endsWith('/categories')) return h.response(['Tea']);
        if (path.endsWith('/settings')) return h.response({'currency': 'Ks'});
        if (path.endsWith('/customers')) {
          return h.response({
            'items': [
              {'id': 4, 'name': 'Mya'},
            ],
            'total': 1,
          });
        }
        return h.response({'items': [], 'total': 0});
      },
    );
    await harn.launch(t, width: width, scale: scale);
    await h.bottomTo(t, 'sales');
  }
}

Future<void> capture(WidgetTester t, String name) async {
  expect(t.takeException(), isNull);
  if (Platform.environment['MKPOS_UI_SCREENSHOTS'] != '1') return;
  final root = t.renderObject<RenderRepaintBoundary>(
    find.byKey(const ValueKey('ui-audit-root')),
  );
  await t.runAsync(() async {
    final image = await root.toImage();
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    await File('${Directory.systemTemp.path}/sales-$name.png')
        .writeAsBytes(data!.buffer.asUint8List());
    image.dispose();
  });
}

void main() {
  useUiFonts();
  testWidgets('Sale reprint uses saved A5 and keeps details on cancellation', (
    t,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    await ReceiptPrinter.save({'paper': 'a5'});
    final calls = <MethodCall>[];
    final messenger = t.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(ReceiptPrinter.channel, (call) async {
      calls.add(call);
      return 'cancelled';
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(ReceiptPrinter.channel, null),
    );
    final f = SalesFixture()
      ..receipt = {'sale': sale, 'paper_size': '80mm', 'text': 'Green tea'};
    await f.launch(t);
    await tap(t, find.text('INV-008'));
    await button(t, 'Print receipt');
    expect(calls.single.method, 'print');
    expect(calls.single.arguments['title'], 'INV-008');
    expect(calls.single.arguments['paper'], 'a5');
    expect(calls.single.arguments['html'], contains('size: A5;'));
    expect(find.byType(SaleRecord), findsOneWidget);
    expect(f.queries, hasLength(1));
    expect(f.writes, isEmpty);
  });
  testWidgets(
    'Tablet product picker fits both edges without sideways scrolling',
    (t) async {
      final f = SalesFixture();
      await f.launch(t, width: 1024);
      await tap(t, find.byTooltip('Actions for sale INV-008'));
      await tap(t, find.text('Edit sale'));
      await button(t, 'Add product');
      expect(find.text('SKU'), findsNothing);
      final price = find.text('Price').hitTestable();
      final product = find.text('Product').hitTestable();
      expect(price, findsOneWidget);
      expect(product, findsOneWidget);
      final left = t.getTopLeft(product);
      await t.drag(price, const Offset(-160, 0));
      await t.pumpAndSettle();
      expect(t.getTopLeft(product), left);
      expect(find.byType(Checkbox).first.hitTestable(), findsOneWidget);
      await capture(t, 'picker-wide');
      await t.tap(find.byType(Checkbox).first);
      await t.pumpAndSettle();
      await button(t, 'Add 1 product');
      await button(t, 'Continue');
      expect(
        t.getCenter(find.text('Discount')).dx,
        lessThan(t.getCenter(find.text('Amount paid now')).dx),
      );
    },
  );
  for (final size in [
    (393.0, 1.0),
    (360.0, 1.0),
    (320.0, 1.5),
    (768.0, 1.0),
    (1024.0, 1.0),
  ]) {
    testWidgets('sales layout and edit $size', (t) async {
      final f = SalesFixture();
      await f.launch(t, width: size.$1, scale: size.$2);
      await capture(t, '${size.$1}-history');
      expect(find.byTooltip('Export CSV'), findsOneWidget);
      await tap(t, find.text('INV-008'));
      await capture(t, '${size.$1}-detail');
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('workspace-header')),
          matching: find.text('INV-008'),
        ),
        findsOneWidget,
      );
      expect(t.widget<SaleRecord>(find.byType(SaleRecord)).editing, isFalse);
      final printAction = find.widgetWithText(MkButton, 'Print receipt');
      final editAction = find.widgetWithText(MkButton, 'Edit sale');
      final position = t.getRect(printAction);
      expect(position.right, lessThan(t.getRect(editAction).left));
      if (size.$2 == 1) {
        expect(
          t.getTopLeft(find.text('Paid Amount')).dx,
          lessThan(t.getTopLeft(find.text('Balance Due')).dx),
        );
        expect(
          t
              .getTopLeft(
                find.descendant(
                  of: find.byType(SaleRecord),
                  matching: find.text('Customer'),
                ),
              )
              .dx,
          lessThan(t.getTopLeft(find.text('Sale Date')).dx),
        );
        expect(
          t.getTopLeft(find.text('Payment Method')).dx,
          t
              .getTopLeft(
                find.descendant(
                  of: find.byType(SaleRecord),
                  matching: find.text('Customer'),
                ),
              )
              .dx,
        );
      }
      await t.drag(
        find.byKey(const PageStorageKey('sale-detail')),
        const Offset(0, -460),
      );
      await t.pumpAndSettle();
      expect(t.getRect(printAction), position);
      await tap(t, find.byTooltip('Print receipt'));
      expect(find.text('Receipt unavailable'), findsOneWidget);
      await button(t, 'Retry print');
      expect(find.text('Receipt unavailable'), findsOneWidget);
      await button(t, 'Close');
      await t.pumpAndSettle();
      await button(t, 'Edit sale');
      await capture(t, '${size.$1}-cart');
      await tap(t, find.byTooltip('Increase Green tea'));
      await button(t, 'Continue');
      await capture(t, '${size.$1}-checkout');
      await button(t, 'Previous');
      await button(t, 'Continue');
      await button(t, 'Pay full');
      await button(t, 'Save changes');
      expect(f.writes.single['paid_amount'], 35000);
      expect(f.writes.single['items'][0]['foc_quantity'], 1);
      expect(t.widget<SaleRecord>(find.byType(SaleRecord)).editing, isFalse);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(h.route(t), '/sales');
    });
  }
  testWidgets('sales filter, search, detail Back and protected deletion', (
    t,
  ) async {
    final f = SalesFixture();
    await f.launch(t);
    await tap(t, find.byTooltip('Filter sales'));
    expect(find.widgetWithText(ChoiceChip, 'Today'), findsOneWidget);
    expect(
      find.widgetWithText(MkFilterChoices, 'Payment method'),
      findsOneWidget,
    );
    await tap(t, find.text('Today'));
    await tap(t, find.text('Cash').last);
    await tap(t, find.text('POS sales'));
    await button(t, 'Apply');
    final input = find.descendant(
      of: find.byType(MkSearchField),
      matching: find.byType(TextField),
    );
    await t.enterText(input, 'Mya');
    await t.pump(const Duration(milliseconds: 350));
    await t.pumpAndSettle();
    expect(f.queries.last, containsPair('q', 'Mya'));
    expect(f.queries.last['start'], isNotNull);
    expect(f.queries.last['sale_channel'], 'pos');
    expect(f.queries.last['payment_method'], 'Cash');
    final calls = f.queries.length;
    await tap(t, find.byTooltip('Actions for sale INV-008'));
    await tap(t, find.text('View details'));
    await tap(t, find.byTooltip('Back'));
    expect(f.queries.length, calls);
    expect(t.widget<TextField>(input).controller!.text, 'Mya');
    await tap(t, find.byTooltip('Clear search'));
    expect(f.queries.last['q'], isNull);
    await tap(t, find.byTooltip('Filter sales'));
    await button(t, 'Reset');
    expect(f.queries.last['start'], isNull);
    await tap(t, find.byTooltip('Actions for sale INV-008'));
    await tap(t, find.text('Delete sale'));
    await button(t, 'Cancel');
    expect(f.writes, isEmpty);
    f.pin = true;
    await tap(t, find.byTooltip('Actions for sale INV-008'));
    await tap(t, find.text('Delete sale'));
    await button(t, 'Delete sale');
    await t.enterText(find.byType(TextField).last, '1234');
    await t.pumpAndSettle();
    await button(t, 'Authorize');
    expect(f.writes.single['admin_pin'], '1234');
  });
  testWidgets(
    'sale cart product picker, walk-in credit validation and cancel',
    (t) async {
      final f = SalesFixture();
      await f.launch(t);
      await tap(t, find.byTooltip('Actions for sale INV-008'));
      await tap(t, find.text('Edit sale'));
      await button(t, 'Add product');
      await tap(t, find.text('Green tea'));
      await button(t, 'Add 1 product');
      expect(find.byTooltip('Remove Green tea'), findsNWidgets(2));
      await tap(t, find.byTooltip('Remove Green tea'));
      await button(t, 'Continue');
      await tap(t, find.text('Mya'));
      await button(t, 'Walk-in customer');
      await button(t, 'Save changes');
      expect(
        find.text('Select a customer for the unpaid balance.'),
        findsOneWidget,
      );
      await button(t, 'Previous');
      await button(t, 'Cancel');
      expect(f.writes, isEmpty);
      expect(h.route(t), '/sales');
    },
  );
  testWidgets('online sales cannot be edited', (t) async {
    final f = SalesFixture()..online = true;
    await f.launch(t);
    await tap(t, find.byTooltip('Actions for sale INV-008'));
    expect(find.text('Edit sale'), findsNothing);
    expect(find.text('Delete sale'), findsOneWidget);
  });
  testWidgets('staff can only view details without action permissions', (
    t,
  ) async {
    await SalesFixture().launch(t, staff: true);
    await tap(t, find.byTooltip('Actions for sale INV-008'));
    expect(find.text('View details'), findsOneWidget);
    expect(find.text('Delete sale'), findsNothing);
    expect(find.text('Edit sale'), findsNothing);
  });
  testWidgets(
    'sales pagination retains data on failure, retries and resets on search',
    (t) async {
      final f = SalesFixture()..paged = true;
      await f.launch(t);
      final history = t
          .widget<SalesHistory>(find.byType(SalesHistory))
          .controller
          .history;
      expect(history.items.length, 20);
      expect(find.text('Loaded sales'), findsOneWidget);
      await history.loadMore();
      await t.pumpAndSettle();
      expect(history.error, isNotNull);
      expect(history.items.length, 20);
      await history.loadMore();
      await t.pumpAndSettle();
      expect(history.items.length, 21);
      expect(history.exhausted, isTrue);
      expect(f.queries.last['offset'], '20');
      await t.enterText(find.byType(TextField), 'none');
      await t.pump(const Duration(milliseconds: 350));
      await t.pumpAndSettle();
      expect(f.queries.last['offset'], '0');
      expect(find.text('No sales found'), findsOneWidget);
    },
  );
  test('sales CSV keeps filters and line quantities', () async {
    final file = await transactionCsv(
      'sales',
      {'status': 'completed', 'sale_channel': 'online'},
      (path) async {
        expect(path, contains('sale_channel=online'));
        return {
          'items': [sale],
          'total': 1,
        };
      },
    );
    expect(
      utf8.decode(file.bytes),
      contains('INV-008,Mya,Green tea,7,Retail,2,1,3,12000'),
    );
    expect(file.filename, startsWith('mkpos-sales-'));
  });
}
