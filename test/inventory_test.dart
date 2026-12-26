import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;
import 'package:mkpos_mobile/core/ui/mk_ui.dart';
import 'package:mkpos_mobile/features/inventory/inventory_controller.dart';
import 'package:mkpos_mobile/features/inventory/inventory_index.dart';
import 'package:mkpos_mobile/features/inventory/inventory_form.dart';
import 'package:mkpos_mobile/features/inventory/inventory_record_screen.dart';
import 'package:mkpos_mobile/features/inventory/inventory_models.dart';
import 'package:mkpos_mobile/features/inventory/inventory_photo.dart';

import 'workspace_navigation_test.dart' as h;

Map<String, dynamic> product(int id) => {
  'id': id,
  'name': 'Product ${id.toString().padLeft(3, '0')}',
  'sku': 'SKU-$id',
  'barcode': '12345$id',
  'category': 'Food',
  'base_unit': 'Unit',
  'purchase_unit': null,
  'purchase_conversion_factor': 1,
  'stock': 12,
  'cost': 1000,
  'price': 1500,
  'low_stock_threshold': 2,
  'is_active': true,
  'marketplace_category_version': 0,
  'marketplace_category_id': null,
  'prices': [
    {'name': 'Retail', 'price': 1500, 'is_manual': true},
    {'name': 'Wholesale', 'price': 1200, 'is_manual': true},
    {'name': 'Credit', 'price': 1250, 'is_manual': false},
  ],
};

class InventoryFixture {
  late final h.Harness harness;
  final rows = <Map<String, dynamic>>[];
  final mutations = <http.Request>[];
  final movements = <Map<String, dynamic>>[];
  int photoStatus = 200, saveStatus = 200;
  bool pinRequired = false, reserved = false;
  Completer<http.Response>? pending;
  InventoryFixture({
    int count = 2,
    String role = 'owner',
    List<String> permissions = const [],
  }) {
    rows.addAll(List.generate(count, (i) => product(i + 1)));
    harness = h.Harness(
      role: role,
      permissions: permissions,
      sellHandler: (r) async {
        final path = r.url.path;
        if (path.endsWith('/settings')) {
          return h.response({
            'currency': 'Ks',
            'price_types': 'Retail,Wholesale,Credit',
            'payment_methods': 'Cash',
          });
        }
        if (path.endsWith('/categories')) return h.response(['Food', 'Drink']);
        if (path.endsWith('/price-types')) {
          return h.response({
            'items': ['Retail', 'Wholesale', 'Credit'],
            'rules': [
              {
                'name': 'Credit',
                'pricing_mode': 'automatic',
                'markup_percent': 20,
                'rounding': 50,
                'minimum_profit': 0,
              },
            ],
          });
        }
        if (path.endsWith('/products/summary')) {
          return h.response({
            'total_products': rows.length,
            'low_stock': 0,
            'total_stock_units': rows.fold<double>(
              0,
              (sum, r) => sum + (r['stock'] as num).toDouble(),
            ),
          });
        }
        if (path.endsWith('/products/marketplace-categories')) {
          return h.response({
            'items': [
              {'id': 1, 'path': 'Food / Rice', 'name_en': 'Rice', 'version': 9},
            ],
          });
        }
        if (path.endsWith('/products') && r.method == 'GET') {
          final q = r.url.queryParameters;
          var matches = rows
              .where(
                (r) =>
                    (q['q'] == null ||
                        r['name'].toString().toLowerCase().contains(
                          q['q']!.toLowerCase(),
                        )) &&
                    (q['category'] == null || r['category'] == q['category']),
              )
              .toList();
          if (q['stock_status'] == 'low_stock') {
            matches = matches
                .where(
                  (r) =>
                      (r['stock'] as num) > 0 &&
                      (r['stock'] as num) <= (r['low_stock_threshold'] as num),
                )
                .toList();
          }
          if (q['stock_status'] == 'out_of_stock') {
            matches = matches.where((r) => (r['stock'] as num) <= 0).toList();
          }
          matches.sort(
            (a, b) => a['name'].toString().compareTo(b['name'].toString()),
          );
          if (q['sort'] == 'name_desc') matches = matches.reversed.toList();
          return h.response({
            'items': matches
                .skip(int.tryParse(q['offset'] ?? '') ?? 0)
                .take(int.tryParse(q['limit'] ?? '') ?? 20)
                .toList(),
            'total': matches.length,
          });
        }
        if (path.endsWith('/stock-movements')) {
          return h.response({'items': movements, 'total': movements.length});
        }
        final ids = RegExp(r'/products/(\d+)').firstMatch(path);
        final id = ids == null ? null : int.parse(ids.group(1)!);
        if (r.method != 'GET') {
          mutations.add(r);
          if (path.endsWith('/photo')) {
            if (photoStatus != 200) {
              return h.response({
                'message': 'Photo rejected',
                'errors': {
                  'photo': ['Try photo again'],
                },
              }, photoStatus);
            }
            final row = rows.firstWhere((p) => p['id'] == id);
            row['photo_url'] = '/products/$id/photo?v=new';
            return h.response(row);
          }
          final body = r.body.isEmpty
              ? <String, dynamic>{}
              : jsonDecode(r.body) as Map<String, dynamic>;
          if (pinRequired && body['authorization_pin'] != '1234') {
            return h.response({
              'code': 'admin_pin_required',
              'message': 'Admin PIN required',
            }, 403);
          }
          if (saveStatus != 200) {
            return h.response({
              'message': 'Invalid product',
              'errors': {
                'name': ['Name already exists'],
              },
            }, saveStatus);
          }
          if (pending != null) return pending!.future;
          if (path.endsWith('/adjust-stock')) {
            if (reserved) {
              return h.response({
                'message': 'Stock is reserved by online orders.',
              }, 409);
            }
            final row = rows.firstWhere((p) => p['id'] == id);
            row['stock'] = (row['stock'] as num) + (body['quantity'] as num);
            movements.insert(0, {
              'id': movements.length + 1,
              'quantity_change': body['quantity'],
              'note': body['reason'],
              'created_at': '2026-12-10 10:00:00',
            });
            return h.response(row);
          }
          if (r.method == 'DELETE') {
            if (reserved) {
              return h.response({
                'message':
                    'Resolve online orders before archiving this product.',
              }, 409);
            }
            rows.removeWhere((r) => r['id'] == id);
            return h.response({'ok': true});
          }
          if (path.endsWith('/bulk-delete')) {
            final deleteIds = (body['ids'] as List).cast<int>();
            rows.removeWhere((r) => deleteIds.contains(r['id']));
            return h.response({
              'deleted_ids': deleteIds,
              'deleted_count': deleteIds.length,
              'skipped_count': 0,
            });
          }
          if (r.method == 'POST' && path.endsWith('/products')) {
            final row = {
              ...body,
              'id': rows.isEmpty
                  ? 1
                  : (rows
                            .map((r) => r['id'] as int)
                            .reduce((a, b) => a > b ? a : b) +
                        1),
            };
            rows.add(row);
            return h.response(row);
          }
          if (r.method == 'PUT') {
            final row = rows.firstWhere((p) => p['id'] == id);
            row.addAll(body);
            return h.response(row);
          }
        }
        if (id != null) {
          return h.response(rows.firstWhere((p) => p['id'] == id));
        }
        throw StateError('Unexpected inventory endpoint $path ${r.method}');
      },
    );
  }
  Future<InventoryController> launch(
    WidgetTester tester, {
    double width = 393,
    double scale = 1,
    bool dark = false,
    Uint8List? photo,
  }) async {
    await harness.launch(
      tester,
      width: width,
      scale: scale,
      dark: dark,
      photoPicker: photo == null ? null : (_, _) async => photo,
    );
    await h.bottomTo(tester, 'products');
    return tester
        .widget<InventoryIndex>(find.byType(InventoryIndex))
        .controller;
  }
}

Future<void> button(WidgetTester tester, String label) async {
  final target = find.widgetWithText(MkButton, label).last;
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> text(WidgetTester tester, String key, String value) async {
  final target = find.byKey(ValueKey('product-field-$key'));
  await tester.ensureVisible(target);
  await tester.enterText(target, value);
  await tester.pumpAndSettle();
}

Future<void> createWizard(
  WidgetTester tester, {
  String name = 'New Rice',
}) async {
  await tester.tap(find.byTooltip('Add product'));
  await tester.pumpAndSettle();
  await text(tester, 'name', name);
  await text(tester, 'category', 'Food');
  await button(tester, 'Continue');
  await text(tester, 'stock', '12');
  await text(tester, 'cost', '1000');
  await button(tester, 'Continue');
  final retail = find.byKey(const ValueKey('product-price-0'));
  await tester.ensureVisible(retail);
  await tester.enterText(retail, '1500');
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await (FontLoader(
      'MkPhosphor',
    )..addFont(rootBundle.load('assets/fonts/MkPhosphor.ttf'))).load();
    await (FontLoader(
      'Inter',
    )..addFont(rootBundle.load('assets/fonts/Inter.ttf'))).load();
    await (FontLoader(
      'NotoSansMyanmar',
    )..addFont(rootBundle.load('assets/fonts/NotoSansMyanmar.ttf'))).load();
    var sdkDirectory = File(Platform.resolvedExecutable).parent;
    while (!Directory('${sdkDirectory.path}/artifacts/material_fonts')
            .existsSync() &&
        sdkDirectory.parent.path != sdkDirectory.path) {
      sdkDirectory = sdkDirectory.parent;
    }
    final flutterCache = sdkDirectory.path;
    for (final font in [
      ('Roboto', 'roboto-regular.ttf'),
      ('MaterialIcons', 'materialicons-regular.otf'),
    ]) {
      await (FontLoader(font.$1)..addFont(
            Future.value(
              ByteData.sublistView(
                File('$flutterCache/artifacts/material_fonts/${font.$2}')
                    .readAsBytesSync(),
              ),
            ),
          ))
          .load();
    }
  });
  testWidgets('Products switches between table and cards without refetching', (
    t,
  ) async {
    final f = InventoryFixture();
    await f.launch(t, width: 768);
    final count = f.harness.businessRequests.length;
    expect(find.text('SKU'), findsOneWidget);
    expect(
      t.getCenter(find.text('SKU-1')).dx,
      greaterThan(t.getCenter(find.text('Product 001')).dx),
    );
    await t.tap(find.byTooltip('Select products'));
    await t.pumpAndSettle();
    await t.tap(find.byType(Checkbox).first);
    await t.pumpAndSettle();
    expect(find.text('1 selected'), findsOneWidget);
    t.platformDispatcher.textScaleFactorTestValue = 2;
    await t.pumpAndSettle();
    expect(find.text('SKU'), findsNothing);
    expect(find.text('SKU-1'), findsOneWidget);
    t.platformDispatcher.textScaleFactorTestValue = 1;
    await t.pumpAndSettle();
    expect(find.text('SKU'), findsOneWidget);
    expect(t.widget<Checkbox>(find.byType(Checkbox).first).value, isTrue);
    await t.tap(find.byTooltip('Done selecting'));
    await t.pumpAndSettle();
    expect(f.harness.businessRequests.length, count);
    await t.tap(find.text('Product 001'));
    await t.pumpAndSettle();
    expect(find.byType(InventoryRecordScreen), findsOneWidget);
    final after = f.harness.businessRequests.length;
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('SKU'), findsOneWidget);
    expect(f.harness.businessRequests.length, after);
  });
  testWidgets(
    'purchase-unit entry converts stock and cost and calculates automatic prices',
    (tester) async {
      final f = InventoryFixture();
      await f.launch(tester);
      final addProduct = find.byTooltip('Add product');
      expect(tester.getSize(addProduct), const Size.square(48));
      await tester.tap(addProduct);
      await tester.pumpAndSettle();
      await text(tester, 'name', 'Carton rice');
      await button(tester, 'Continue');
      final steps = find.byType(MkFormSteps);
      expect(tester.widget<MkFormSteps>(steps).step, 1);
      expect(
        find.descendant(of: steps, matching: find.byIcon(MkIcons.check)),
        findsOneWidget,
      );
      await tester.tap(
        find.descendant(of: steps, matching: find.text('Basic')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Carton rice'), findsOneWidget);
      await button(tester, 'Continue');
      await tester.tap(find.text('Buy in a different unit?'));
      await tester.pumpAndSettle();
      await text(tester, 'purchase_unit', 'Carton');
      await text(tester, 'factor', '12');
      Future<void> chooseUnit(String label) async {
        final select = find.widgetWithText(MkSelect<String>, label);
        await tester.ensureVisible(select);
        await tester.tap(select);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Carton').last);
        await tester.pumpAndSettle();
      }

      await chooseUnit('Stock entry unit');
      await text(tester, 'stock', '2');
      await chooseUnit('Cost entry unit');
      await text(tester, 'cost', '24000');
      await button(tester, 'Continue');
      await button(tester, 'Save product');
      final saved = f.rows.last;
      expect(saved['stock'], 24);
      expect(saved['cost'], 2000);
      expect(saved['purchase_conversion_factor'], 12);
      final credit = (saved['prices'] as List).firstWhere(
        (p) => p['name'] == 'Credit',
      );
      expect(credit['price'], 2400);
      expect(credit['is_manual'], false);
    },
  );

  testWidgets(
    'category, marketplace assignment and bulk-delete controls work',
    (tester) async {
      final f = InventoryFixture(), c = await f.launch(tester);
      await tester.tap(find.byTooltip('Add product'));
      await tester.pumpAndSettle();
      await text(tester, 'name', 'Assigned product');
      await tester.tap(find.byTooltip('Choose category'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Drink'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Choose marketplace category'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Food / Rice'));
      await tester.pumpAndSettle();
      await button(tester, 'Continue');
      await button(tester, 'Continue');
      await button(tester, 'Save product');
      final created = f.rows.last;
      expect(created['category'], 'Drink');
      expect(created['marketplace_category_id'], 1);
      expect(
        created['marketplace_category_version'],
        0,
        reason: 'Use merchant assignment version, not taxonomy version 9',
      );
      c.categories = [];
      await tester.tap(find.byTooltip('Filter products'));
      await tester.pumpAndSettle();
      expect(find.text('Drink'), findsNothing);
      await c.metadata();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Drink'));
      await button(tester, 'Apply');
      expect(c.category, 'Drink');
      expect(c.list.items.length, 1);
      await tester.tap(find.byTooltip('Filter products'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reset'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(
        ModalRoute.of(tester.element(find.text('Reset')))!.isCurrent,
        isFalse,
      );
      expect(
        c.category,
        'Drink',
        reason: 'Keep the list unchanged until the drawer closes',
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip('Close filters'), findsNothing);
      expect(find.byTooltip('Filter products'), findsOneWidget);
      expect(c.category, '');
      expect(c.list.items.length, 3);
      await tester.tap(find.byTooltip('Select products'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Select loaded'));
      await tester.pumpAndSettle();
      await button(tester, 'Delete selected');
      await button(tester, 'Delete');
      expect(f.rows, isEmpty);
      expect(c.list.items, isEmpty);
      expect(
        f.mutations.where((r) => r.url.path.endsWith('/bulk-delete')).length,
        1,
      );
    },
  );

  testWidgets(
    'Low stock summary opens adjustment and returns to the filtered list',
    (tester) async {
      final f = InventoryFixture();
      f.rows.first['stock'] = 1;
      final c = await f.launch(tester);
      final source = tester.element(find.byType(InventoryIndex));
      final router = GoRouter.of(source);
      await tester.enterText(find.byType(EditableText), 'Product 001');
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(c.list.items, hasLength(1));
      for (final close in [true, false]) {
        await tester.tap(find.text('Low stock items'));
        await tester.pumpAndSettle();
        expect(find.text('Low stock products'), findsOneWidget);
        if (close) {
          await tester.tap(find.byTooltip('Close low stock products'));
          await tester.pumpAndSettle();
        } else {
          await tester.tap(find.text('Product 001').last);
          await tester.pumpAndSettle();
          expect(router.state.uri.path, '/products/1/stock');
          final requests = f.harness.businessRequests.length;
          await tester.tap(find.byTooltip('Back'));
          await tester.pumpAndSettle();
          expect(f.harness.businessRequests.length, requests);
        }
        expect(router.state.uri.path, '/products');
        expect(tester.element(find.byType(InventoryIndex)), same(source));
        expect(c.search, 'Product 001');
        expect(c.list.items, hasLength(1));
      }
    },
  );

  testWidgets('compact product menu preserves the list and opens each route', (
    tester,
  ) async {
    final f = InventoryFixture();
    final controller = await f.launch(tester);
    final trigger = find.byKey(const ValueKey('inventory-actions-1'));
    final position = tester.getTopLeft(trigger);
    final router = GoRouter.of(tester.element(trigger));
    for (final entry in {
      'Close panel': '/products',
      'Stock': '/products/1/stock',
      'Edit product': '/products/1/edit',
      'Product details': '/products/1',
      'Print barcode': '/products/barcodes/1',
    }.entries) {
      await tester.tap(trigger);
      await tester.pumpAndSettle();
      final actions = find.byType(MkSheetAction<String>);
      expect(actions, findsNWidgets(5));
      for (var i = 0; i < 5; i++) {
        expect(tester.getSize(actions.at(i)).height, AppLayout.touchTarget);
      }
      await tester.tap(
        entry.key == 'Close panel'
            ? find.byTooltip(entry.key)
            : find.text(entry.key),
      );
      await tester.pumpAndSettle();
      expect(router.state.uri.path, entry.value);
      if (entry.value != '/products') {
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      }
      expect(tester.getTopLeft(trigger), position);
      expect(
        tester.widget<InventoryIndex>(find.byType(InventoryIndex)).controller,
        same(controller),
      );
    }
    expect(f.mutations, isEmpty);
  });

  testWidgets(
    'Product View and Edit leave Create, Delete and Stock adjustment disabled',
    (tester) async {
      final f = InventoryFixture(role: 'staff', permissions: ['products']);
      f.harness.metadata['action_permissions'] = [
        'products.view',
        'products.update',
      ];
      await f.launch(tester);
      expect(find.byTooltip('Add product'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('inventory-actions-1')));
      await tester.pumpAndSettle();
      expect(find.text('Edit product'), findsOneWidget);
      expect(find.text('Product details'), findsOneWidget);
      expect(find.text('Stock'), findsNothing);
      expect(find.text('Delete product'), findsNothing);
      expect(f.mutations, isEmpty);
    },
  );
  testWidgets(
    'read-only staff cannot create, edit, adjust or delete products',
    (tester) async {
      final f = InventoryFixture(role: 'staff', permissions: ['products']);
      await f.launch(tester);
      expect(find.byTooltip('Add product'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('inventory-actions-1')));
      await tester.pumpAndSettle();
      expect(find.text('Stock'), findsNothing);
      expect(find.text('Edit product'), findsNothing);
      expect(find.text('Delete product'), findsNothing);
      expect(find.text('Product details'), findsOneWidget);
      await tester.tap(find.text('Product details'));
      await tester.pumpAndSettle();
      expect(find.byType(InventoryRecordScreen), findsOneWidget);
      expect(f.mutations, isEmpty);
    },
  );

  test('automatic pricing and square JPEG photo preparation follow API constraints', () {
    final priced = inventoryPrices({
      'price': 10,
      'prices': [
        {'name': 'Credit', 'price': 30},
        {'name': 'Retail', 'price': 0},
        {'name': 'Wholesale', 'price': 20},
      ],
    });
    expect(priced.map((p) => p['name']), ['Wholesale', 'Credit']);
    expect(
      automaticInventoryPrice(1000, {
        'pricing_mode': 'automatic',
        'markup_percent': 20,
        'rounding': 50,
      }),
      1200,
    );
    expect(
      automaticInventoryPrice(1000, {
        'pricing_mode': 'automatic',
        'markup_percent': 10,
        'rounding': 100,
        'minimum_profit': 250,
      }),
      1300,
    );
    expect(inventoryStockStatus({'stock': 0}), 'Out of stock');
    final input = Uint8List.fromList(
      img.encodePng(img.Image(width: 800, height: 600)),
    );
    final compressed = compressInventoryPhoto({'bytes': input, 'zoom': 1.5});
    final output = img.decodeJpg(compressed)!;
    expect(output.width, output.height);
    expect(compressed.length, lessThanOrEqualTo(50 * 1024));
  });
  testWidgets(
    'create wizard saves one product and retains list search and draft on Back',
    (tester) async {
      final f = InventoryFixture(), c = await f.launch(tester);
      final source = tester.element(find.byType(InventoryIndex));
      await createWizard(tester);
      expect(find.byType(MkFormActions), findsOneWidget);
      await button(tester, 'Save product');
      expect(find.byType(InventoryIndex), findsOneWidget);
      expect(tester.element(find.byType(InventoryIndex)), same(source));
      final posted = f.mutations
          .where((r) => r.method == 'POST' && r.url.path.endsWith('/products'))
          .single;
      final body = jsonDecode(posted.body);
      expect(body['name'], 'New Rice');
      expect(body['stock'], 12);
      expect(body['cost'], 1000);
      expect(body['prices'][2]['is_manual'], false);
      expect(body['prices'][2]['price'], 1200);
      expect(f.rows.length, 3);
      await tester.enterText(
        find.byKey(const ValueKey('inventory-search')),
        'Product',
      );
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      final requests = f.harness.businessRequests.length;
      final router = GoRouter.of(tester.element(find.byType(InventoryIndex)));
      router.push('/products/1/edit');
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<MkTextField>(
              find.byKey(const ValueKey('product-field-name')),
            )
            .controller!
            .text,
        'Product 001',
      );
      expect(f.harness.businessRequests.length, greaterThanOrEqualTo(requests));
      final afterEdit = f.harness.businessRequests.length;
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(tester.element(find.byType(InventoryIndex)), same(source));
      expect(c.search, 'Product');
      expect(f.harness.businessRequests.length, afterEdit);
    },
  );
  testWidgets(
    'edit, cancel, PIN and server validation preserve the product draft',
    (tester) async {
      final f = InventoryFixture(), c = await f.launch(tester);
      final router = GoRouter.of(tester.element(find.byType(InventoryIndex)));
      router.push('/products/1/edit');
      await tester.pumpAndSettle();
      await text(tester, 'name', 'Changed product');
      await button(tester, 'Continue');
      expect(
        tester
            .widget<MkTextField>(
              find.byKey(const ValueKey('product-field-base_unit')),
            )
            .readOnly,
        isTrue,
      );
      await button(tester, 'Continue');
      f.saveStatus = 422;
      await button(tester, 'Save product');
      expect(find.byType(InventoryForm), findsOneWidget);
      expect(find.text('Name already exists'), findsWidgets);
      await text(tester, 'name', 'Changed product');
      await button(tester, 'Continue');
      await button(tester, 'Continue');
      f.saveStatus = 200;
      f.pinRequired = true;
      final save = find.widgetWithText(MkButton, 'Save product');
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 300));
      final pin = find.byType(MkPasswordField);
      expect(pin, findsOneWidget);
      await tester.enterText(
        find.descendant(of: pin, matching: find.byType(TextField)),
        '1234',
      );
      await button(tester, 'Authorize');
      expect(find.byType(InventoryIndex), findsOneWidget);
      expect(f.rows.first['name'], 'Changed product');
      expect(c.records[1]!['name'], 'Changed product');
      expect(f.mutations.where((r) => r.method == 'PUT').length, 3);
    },
  );
  testWidgets('photo retry updates saved record instead of creating it twice', (
    tester,
  ) async {
    final image = compressInventoryPhoto({
      'bytes': Uint8List.fromList(
        img.encodePng(img.Image(width: 100, height: 100)),
      ),
      'zoom': 1.0,
    });
    final f = InventoryFixture();
    await f.launch(tester, photo: image);
    await tester.tap(find.byTooltip('Add product'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add photo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Upload'));
    await tester.pumpAndSettle();
    await text(tester, 'name', 'Photo product');
    await button(tester, 'Continue');
    await button(tester, 'Continue');
    f.photoStatus = 422;
    await button(tester, 'Save product');
    expect(find.byType(InventoryForm), findsOneWidget);
    f.photoStatus = 200;
    await button(tester, 'Continue');
    await button(tester, 'Continue');
    await button(tester, 'Save product');
    expect(find.byType(InventoryIndex), findsOneWidget);
    expect(
      f.mutations
          .where((r) => r.method == 'POST' && r.url.path.endsWith('/products'))
          .length,
      1,
    );
    expect(f.mutations.where((r) => r.url.path.endsWith('/photo')).length, 2);
  });
  testWidgets(
    'stock adjustment validates remaining stock and preserves reservation failure',
    (tester) async {
      final f = InventoryFixture();
      await f.launch(tester);
      GoRouter.of(tester.element(find.byType(InventoryIndex)))
          .push('/products/1/stock');
      await tester.pumpAndSettle();
      final quantity = find.byKey(const ValueKey('stock-adjustment-quantity'));
      await tester.tap(find.text('Remove stock'));
      await tester.enterText(quantity, '20');
      await tester.pumpAndSettle();
      await button(tester, 'Save adjustment');
      expect(f.mutations, isEmpty);
      await tester.enterText(quantity, '2');
      await tester.pumpAndSettle();
      f.reserved = true;
      await button(tester, 'Save adjustment');
      expect(find.text('Stock is reserved by online orders.'), findsOneWidget);
      expect(f.rows.first['stock'], 12);
      f.reserved = false;
      await button(tester, 'Save adjustment');
      expect(f.rows.first['stock'], 10);
      expect(f.movements.length, 1);
      expect(find.byType(InventoryRecordScreen), findsOneWidget);
    },
  );
  testWidgets(
    'delete remains cancelable and requires successful authorization',
    (tester) async {
      final f = InventoryFixture();
      await f.launch(tester);
      Future<void> openDelete() async {
        await tester.tap(find.byKey(const ValueKey('inventory-actions-1')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete product'));
        await tester.pumpAndSettle();
      }

      await openDelete();
      await button(tester, 'Cancel');
      expect(f.mutations, isEmpty);
      f.pinRequired = true;
      await openDelete();
      await button(tester, 'Delete');
      await tester.enterText(
        find.descendant(
          of: find.byType(MkPasswordField),
          matching: find.byType(TextField),
        ),
        '1234',
      );
      await button(tester, 'Authorize');
      expect(f.rows.length, 1);
      expect(find.text('Product 001'), findsNothing);
      expect(f.mutations.where((r) => r.method == 'DELETE').length, 2);
    },
  );
  testWidgets(
    'pagination, filters, route Back and tenant reset preserve proper scope',
    (tester) async {
      final f = InventoryFixture(count: 65), c = await f.launch(tester);
      expect(c.list.items.length, 20);
      await c.list.loadMore();
      await tester.pumpAndSettle();
      expect(c.list.items.length, 40);
      final source = tester.element(find.byType(InventoryIndex));
      final count = f.harness.businessRequests.length;
      GoRouter.of(tester.element(find.byType(InventoryIndex)))
          .push('/products/1/edit');
      await tester.pumpAndSettle();
      final after = f.harness.businessRequests.length;
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(tester.element(find.byType(InventoryIndex)), same(source));
      expect(c.list.items.length, 40);
      expect(f.harness.businessRequests.length, after);
      expect(after, greaterThanOrEqualTo(count));
      await c.filters(text: 'Product 00', sort: 'name_desc');
      await tester.pumpAndSettle();
      expect(c.list.items.first['id'], 9);
      await c.workspace.auth.signOut();
      await tester.pumpAndSettle();
      expect(c.list.items, isEmpty);
      expect(c.records, isEmpty);
      expect(c.settings, isEmpty);
    },
  );
  for (final size in [
    (360.0, 1.0, false),
    (320.0, 2.0, true),
    (1366.0, 1.0, false),
  ]) {
    testWidgets('inventory layouts fit ${size.$1} at ${size.$2} text', (
      tester,
    ) async {
      final f = InventoryFixture();
      await f.launch(tester, width: size.$1, scale: size.$2, dark: size.$3);
      Future<void> capture(String name) async {
        expect(tester.takeException(), isNull);
        if (Platform.environment['MKPOS_UI_SCREENSHOTS'] != '1') return;
        final boundary = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(const ValueKey('ui-audit-root')),
        );
        await tester.runAsync(() async {
          final image = await boundary.toImage();
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          final file = File(
            '../artifacts/flutter-device-setup/ui-review/inventory-${size.$1.toInt()}-$name.png',
          );
          await file.parent.create(recursive: true);
          await file.writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }

      await capture('list');
      final badge = find.byType(MkBadge).first;
      final badgeText = find.descendant(of: badge, matching: find.byType(Text));
      expect(
        tester.getSize(badge).width,
        closeTo(tester.getSize(badgeText).width + 2 * MkSpace.sm, .1),
      );
      await tester.tap(find.byKey(const ValueKey('inventory-actions-1')));
      await tester.pumpAndSettle();
      await capture('actions');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Filter products'));
      await tester.pumpAndSettle();
      await capture('filters');
      final resetCenter = tester.getCenter(find.text('Reset'));
      final applyCenter = tester.getCenter(find.text('Apply'));
      expect(resetCenter.dx, lessThan(applyCenter.dx));
      expect(resetCenter.dy, closeTo(applyCenter.dy, 1));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Add product'));
      await tester.pumpAndSettle();
      await capture('basic');
      await text(tester, 'name', 'Layout product');
      if (size.$1 >= AppLayout.wide) {
        showMkSnackBar(
          tester.element(find.byType(InventoryForm)),
          'Test notice',
        );
        await tester.pumpAndSettle();
        expect(find.text('Test notice'), findsOneWidget);
        expect(
          find.widgetWithText(MkButton, 'Continue').hitTestable(),
          findsOneWidget,
        );
      } else {
        // Let the draft storage warning expire on the phone layout.
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
      }
      await button(tester, 'Continue');
      expect(
        find.byKey(const ValueKey('product-field-base_unit')),
        findsOneWidget,
      );
      await capture('inventory');
      await button(tester, 'Continue');
      expect(find.byKey(const ValueKey('product-price-0')), findsOneWidget);
      await capture('prices');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      GoRouter.of(tester.element(find.byType(InventoryIndex)))
          .push('/products/1/stock');
      await tester.pumpAndSettle();
      await capture('stock');
    });
  }
}
