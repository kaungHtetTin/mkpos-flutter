import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:mkpos_mobile/core/network/paged_controller.dart';
import 'package:mkpos_mobile/features/sell/sale_models.dart';
import 'package:mkpos_mobile/features/sell/sell_controller.dart';
import 'package:mkpos_mobile/features/sell/sell_products_screen.dart';
import 'package:mkpos_mobile/features/sell/sell_cart_screen.dart';
import 'package:mkpos_mobile/features/sell/sell_checkout_screen.dart';
import 'package:mkpos_mobile/features/sell/sell_customer_screen.dart';
import 'package:mkpos_mobile/features/workspace/workspace_bottom_bar.dart';
import 'package:mkpos_mobile/features/sell/cash_entry.dart';
import 'package:mkpos_mobile/core/ui/mk_ui.dart';
import 'package:mkpos_mobile/core/theme/sell_theme.dart';

import 'workspace_navigation_test.dart' as h;

Map<String, dynamic> product(int id, {bool wholesale = true}) => {
  'id': id,
  'name': 'Product $id',
  'sku': 'SKU-$id',
  'price': 1500,
  'base_unit': 'Bottle',
  'stock': 12,
  'cost': 900,
  'prices': [
    {'name': 'Retail', 'price': 1500},
    if (wholesale) {'name': 'Wholesale', 'price': 1200},
  ],
  'purchase_unit': 'Box',
  'purchase_conversion_factor': 6,
};

class SellFixture {
  late final h.Harness harness;
  final posts = <http.Request>[];
  int status = 200;
  int customerCount = 1;
  bool receiptFails = false, failNetwork = false;
  Completer<http.Response>? pending;
  SellFixture() {
    harness = h.Harness(
      sellHandler: (r) async {
        final path = r.url.path;
        if (path.contains('/operation-status/')) {
          final latest = jsonDecode(posts.last.body);
          expect(path.endsWith('/${latest['operation_uuid']}'), isTrue);
          return h.response({'confirmed': true, 'id': 22});
        }
        if (path.endsWith('/products/1')) return h.response(product(1));
        if (path.endsWith('/products/summary')) {
          return h.response({'total_products': 2, 'low_stock': 0});
        }
        if (path.endsWith('/price-types')) {
          return h.response({
            'items': ['Retail', 'Wholesale', 'Credit'],
            'rules': [],
          });
        }
        if (path.endsWith('/settings')) {
          return h.response({
            'currency': 'Ks',
            'payment_methods': 'Cash,KPay,Credit',
          });
        }
        if (path.endsWith('/categories')) return h.response(['Drinks', 'Food']);
        if (path.endsWith('/products')) {
          return h.response({
            'items': [product(1), product(2, wholesale: false)],
            'total': 2,
          });
        }
        if (path.contains('/products/barcode/')) return h.response(product(1));
        if (path.endsWith('/customers')) {
          if (r.method == 'POST') {
            posts.add(r);
            return h.response({'id': 8, ...jsonDecode(r.body)});
          }
          return h.response({
            'items':
                List.generate(
                      customerCount,
                      (index) => {
                        'id': 8 + index,
                        'name': index == 0 ? 'Customer One' : 'Customer $index',
                        'phone': '09123456789',
                      },
                    )
                    .skip(
                      int.tryParse(r.url.queryParameters['offset'] ?? '') ?? 0,
                    )
                    .take(
                      int.tryParse(r.url.queryParameters['limit'] ?? '') ?? 50,
                    )
                    .toList(),
            'total': customerCount,
          });
        }
        if (path.endsWith('/sales') && r.method == 'POST') {
          posts.add(r);
          if (pending != null) return pending!.future;
          if (failNetwork) throw http.ClientException('offline');
          if (status == 403) {
            return h.response({
              'code': 'admin_pin_required',
              'message': 'Admin PIN required',
            }, 403);
          }
          if (status == 422) {
            return h.response({
              'message': 'Invalid sale',
              'errors': {
                'items.0.quantity': ['Not enough stock'],
              },
            }, 422);
          }
          if (status != 200) {
            return h.response({'message': 'Subscription required'}, status);
          }
          return h.response({
            'id': 22,
            'receipt_no': 'S-22',
            'total': 1500,
            'paid_amount': 1500,
          });
        }
        if (path.endsWith('/receipt')) {
          return receiptFails
              ? h.response({'message': 'Receipt unavailable'}, 503)
              : h.response({
                  'sale': {'id': 22, 'receipt_no': 'S-22', 'total': 1500},
                  'text': 'S-22\nProduct 1 1500 Ks',
                });
        }
        throw StateError('Unexpected endpoint $path');
      },
    );
  }
  Future<SellController> launch(
    WidgetTester tester, {
    double width = 393,
    double scale = 1,
    bool dark = false,
  }) async {
    await harness.launch(tester, width: width, scale: scale, dark: dark);
    return tester
        .widget<SellProductsScreen>(find.byType(SellProductsScreen))
        .controller;
  }
}

Future<void> button(WidgetTester tester, String text) async {
  final f = find.widgetWithText(MkButton, text).last;
  await tester.ensureVisible(f);
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Future<void> go(WidgetTester tester, String path) async {
  GoRouter.of(tester.element(find.byType(SellProductsScreen))).push(path);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  testWidgets(
    'Sell reflows with the same cart and returns directly from tablet checkout',
    (t) async {
      final c = await SellFixture().launch(t, width: 639);
      final productCard = find.byKey(const ValueKey('sell-product-1'));
      final cartLine = find.byKey(const ValueKey('cart-product-name-1'));
      await t.tap(productCard);
      await t.pumpAndSettle();
      expect(cartLine, findsNothing);
      t.view.physicalSize = const Size(840, 700);
      await t.pumpAndSettle();
      expect(
        t.getTopLeft(cartLine).dx,
        greaterThan(t.getTopRight(productCard).dx),
      );
      await t.tap(find.byTooltip('Increase Product 1 quantity'));
      await t.pumpAndSettle();
      expect(c.soldUnits, 2);
      await t.tap(find.byTooltip('Increase Product 1 free quantity'));
      await t.pumpAndSettle();
      expect(c.cart.single.free, 1);
      await button(t, 'Continue to checkout');
      expect(
        find.byKey(const ValueKey('checkout-order-column')),
        findsOneWidget,
      );
      await t.tap(find.byTooltip('Back'));
      await t.pumpAndSettle();
      expect(productCard, findsOneWidget);
      expect(cartLine, findsOneWidget);
      expect(c.soldUnits, 2);
      expect(c.cart.single.free, 1);
      await t.tap(find.text('Remove'));
      await t.pumpAndSettle();
      expect(c.cart, isEmpty);
      expect(find.text('Cart is empty'), findsOneWidget);
      await t.tap(productCard);
      await t.pumpAndSettle();
      t.view.physicalSize = const Size(393, 850);
      await t.pumpAndSettle();
      expect(cartLine, findsNothing);
      await button(t, 'View cart');
      expect(cartLine, findsOneWidget);
    },
  );

  testWidgets(
    'Fast product taps share one flight and never delay cart updates',
    (t) async {
      final fixture = SellFixture();
      final c = await fixture.launch(t);
      final first = find.byKey(const ValueKey('sell-product-1'));
      await t.ensureVisible(first);
      await t.pumpAndSettle();
      final cart = find.descendant(
        of: find.byTooltip('View cart'),
        matching: find.byType(MkNavigationIcon),
      );
      expect(t.widget<MkNavigationIcon>(cart).selected, isFalse);
      expect(t.getSize(cart), const Size.square(26));
      for (var i = 0; i < 2; i++) {
        await t.tap(first);
        await t.pump();
        expect(c.soldUnits, i + 1);
        final glyph = t.widget<MkNavigationIcon>(cart);
        expect(glyph.glyph, MkNavGlyph.cart);
        expect(glyph.selected, isTrue);
        expect(glyph.color, Theme.of(t.element(cart)).colorScheme.primary);
        expect(find.byKey(const ValueKey('sell-cart-flight')), findsOneWidget);
        await t.pump(const Duration(milliseconds: 50));
      }
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('sell-cart-flight')), findsNothing);
      await c.workspace.preferences.update(animate: false);
      await t.pumpAndSettle();
      await t.tap(first);
      await t.pump();
      expect(c.soldUnits, 3);
      expect(find.byKey(const ValueKey('sell-cart-flight')), findsNothing);
      expect(fixture.posts, isEmpty);
    },
  );
  testWidgets(
    'Cart removal keeps a second price tier and drops outgoing controls',
    (t) async {
      final fixture = SellFixture();
      final c = await fixture.launch(t);
      c.add(product(1));
      c.cart = [
        ...c.cart,
        c.cart.single.copyWith(type: 'Wholesale', price: 1000),
      ];
      await go(t, '/sell/cart');
      expect(
        find.byKey(const ValueKey('cart-product-name-1')),
        findsNWidgets(2),
      );
      c.remove(0);
      await t.pump();
      expect(c.cart.single.priceType, 'Wholesale');
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('cart-product-name-1')), findsOneWidget);
      c.remove(0);
      await t.pumpAndSettle();
      expect(find.text('Cart is empty'), findsOneWidget);
      expect(find.text('Undo'), findsNothing);
      expect(fixture.posts, isEmpty);
    },
  );
  testWidgets('Global search shows matching results across allowed modules', (
    t,
  ) async {
    final fixture = SellFixture();
    await fixture.launch(t);
    await t.tap(find.byTooltip('Open app menu'));
    await t.pumpAndSettle();
    await t.tap(find.text('Search everywhere'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(EditableText).last, 'Product');
    await t.pump(const Duration(milliseconds: 400));
    await t.pumpAndSettle();
    expect(find.text('Product 1'), findsWidgets);
    expect(
      fixture.harness.businessRequests.any(
        (r) =>
            r.url.path.endsWith('/products') &&
            r.url.queryParameters['q'] == 'Product',
      ),
      true,
    );
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(fixture.posts, isEmpty);
  });
  testWidgets(
    'Digital tender fills an empty amount and respects manual entry',
    (t) async {
      final fixture = SellFixture();
      final c = await fixture.launch(t);
      c.add(product(1));
      await go(t, '/sell/checkout');
      final wallet = find.byKey(const ValueKey('sale-method-KPay'));
      await t.ensureVisible(wallet);
      await t.tap(wallet);
      await t.pumpAndSettle();
      expect(c.paidAmount, '1500');
      await t.enterText(find.byKey(const ValueKey('sale-paid')), '1200');
      await t.pumpAndSettle();
      await t.ensureVisible(wallet);
      await t.tap(wallet);
      await t.pumpAndSettle();
      expect(c.paidAmount, '1200');
      expect(find.text('Select customer for balance'), findsOneWidget);
      expect(fixture.posts, isEmpty);
    },
  );
  testWidgets('Lost response checks only this checkout and never posts twice', (
    t,
  ) async {
    final fixture = SellFixture()..failNetwork = true;
    final c = await fixture.launch(t);
    c.add(product(1));
    c.payment(paid: '1500');
    expect(await c.submit(), isFalse);
    expect(c.uncertain, isTrue);
    expect(await c.checkSale(), isTrue);
    expect(c.completed, isTrue);
    expect(c.receipt?['sale']['id'], 22);
    expect(fixture.posts, hasLength(1));
    expect(
      fixture.harness.businessRequests.where(
        (r) => r.url.path.endsWith('/last/receipt'),
      ),
      isEmpty,
    );
    await t.pumpAndSettle();
  });
  testWidgets(
    'An interrupted cart is offered once, rechecked and resumed without tender',
    (t) async {
      final fixture = SellFixture();
      final c = await fixture.launch(t);
      c.add(product(1));
      c.quantity(0, 3);
      c.payment(discount: '30', paid: '1200');
      await t.pumpAndSettle();
      final next = SellController(c.workspace);
      addTearDown(next.dispose);
      await next.ensureLoaded();
      await t.pumpAndSettle();
      expect(next.held.single['auto'], true);
      expect(await next.resumeHeld(next.held.single, (_) async => true), true);
      expect(next.cart.single.quantity, 3);
      expect(next.paidAmount, isEmpty);
      expect(next.discount, '30');
      expect(fixture.posts, isEmpty);
      await t.pumpAndSettle();
    },
  );
  testWidgets(
    'Category chips keep the sale and frequent picks resolve a fresh price',
    (t) async {
      final fixture = SellFixture();
      final c = await fixture.launch(t, width: 360);
      c.add(product(2));
      c.shortcuts['1'] = {
        'id': 1,
        'name': 'Previously sold',
        'time': 20,
        'count': 3,
      };
      await t.pumpAndSettle();
      await t.ensureVisible(find.byKey(const ValueKey('sell-category-Drinks')));
      await t.pumpAndSettle();
      final first = find.byKey(const ValueKey('sell-product-1'));
      final before = t.getTopLeft(first).dy;
      expect(find.text('Frequent sales'), findsNothing);
      await t.tap(find.byKey(const ValueKey('sell-category-Drinks')));
      await t.pumpAndSettle();
      expect(c.category, 'Drinks');
      expect(c.cart.single.id, 2);
      expect(t.getTopLeft(first).dy, before);
      expect(find.text('Drinks'), findsOneWidget);
      expect(
        t
            .widget<ChoiceChip>(
              find.byKey(const ValueKey('sell-category-Drinks')),
            )
            .selected,
        isTrue,
      );
      await t.tap(find.byTooltip('Quick products'));
      await t.pumpAndSettle();
      await t.tap(find.text('Frequent sales'));
      await t.pumpAndSettle();
      await t.tap(find.text('Previously sold'));
      await t.pumpAndSettle();
      expect(c.cart.last.id, 1);
      expect(c.category, 'Drinks');
      expect(c.cart.last.unitPrice, 1500);
      await t.tap(find.byKey(const ValueKey('sell-category-')));
      await t.pumpAndSettle();
      expect(c.category, isEmpty);
      expect(c.cart, hasLength(2));
      expect(fixture.posts, isEmpty);
    },
  );
  testWidgets(
    'Overlapping Sell metadata refreshes share one pair of requests',
    (t) async {
      final fixture = SellFixture();
      final c = await fixture.launch(t);
      int count(String path) => fixture.harness.businessRequests
          .where((r) => r.url.path.endsWith(path))
          .length;
      final settings = count('/settings'), categories = count('/categories');
      await Future.wait([c.loadMeta(), c.loadMeta(), c.loadMeta()]);
      await t.pumpAndSettle();
      expect(count('/settings'), settings + 1);
      expect(count('/categories'), categories + 1);
    },
  );

  testWidgets('Quick product choices stay separated on narrow screens', (
    t,
  ) async {
    await SellFixture().launch(t, width: 320);
    await t.tap(find.byTooltip('Quick products'));
    await t.pumpAndSettle();
    final chips = [
      for (final label in ['Favourites', 'Recent sales', 'Frequent sales'])
        t.getRect(find.widgetWithText(ChoiceChip, label)),
    ];
    for (final (i, a) in chips.indexed) {
      for (final b in chips.skip(i + 1)) {
        expect(a.inflate(MkSpace.sm - .01).overlaps(b), isFalse);
      }
    }
    await t.tap(find.text('Recent sales'));
    await t.pumpAndSettle();
    expect(
      t
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Recent sales'))
          .selected,
      isTrue,
    );
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
  });
  testWidgets('Favourites use current prices and preserve the sale', (t) async {
    final fixture = SellFixture();
    final c = await fixture.launch(t);
    await t.longPress(find.byKey(const ValueKey('sell-product-1')));
    await t.pumpAndSettle();
    expect(c.shortcuts['1']?['star'], true);
    await t.tap(find.byTooltip('Quick products'));
    await t.pumpAndSettle();
    await t.tap(find.text('Product 1').last);
    await t.pumpAndSettle();
    expect(c.cart.single.unitPrice, 1500);
    expect(fixture.posts, isEmpty);
  });
  test(
    'cash keypad edits selections and derives shortcuts from the real total',
    () {
      expect(editCashEntry('', '00'), '0');
      expect(editCashEntry('0', '7'), '7');
      expect(editCashEntry('700', '00'), '70000');
      expect(editCashEntry('70000', 'backspace'), '7000');
      expect(editCashEntry('12345', '9', start: 1, end: 4), '195');
      expect(editCashEntry('12345', 'backspace', start: 1, end: 4), '15');
      expect(editCashEntry('', '.'), '0.');
      expect(editCashEntry('1.5', '.'), '1.5');
      expect(cashSuggestions(65000), [70000, 100000]);
      expect(cashSuggestions(100000), [110000, 150000]);
      expect(cashSuggestions(0), isEmpty);
    },
  );

  testWidgets(
    'system keyboard, inline radio methods, credit validation and Exact preserve payment rules',
    (tester) async {
      final f = SellFixture(), c = await f.launch(tester);
      c.add(product(1));
      await go(tester, '/sell/checkout');
      expect(find.text('Amount due'), findsOneWidget);
      expect(find.byType(WorkspaceBottomBar), findsOneWidget);
      expect(find.byTooltip('MKPOS AI assistant'), findsNothing);
      expect(find.byTooltip('Open app menu'), findsOneWidget);
      expect(
        tester
            .widget<TextField>(
              find.descendant(
                of: find.byKey(const ValueKey('sale-paid')),
                matching: find.byType(TextField),
              ),
            )
            .readOnly,
        isFalse,
      );
      final paid = find.byKey(const ValueKey('sale-paid'));
      expect(find.byKey(const ValueKey('keypad-1')), findsNothing);
      await tester.enterText(paid, '2000');
      await tester.pumpAndSettle();
      expect(c.paidAmount, '2000');
      expect(c.totals.change, 500);
      expect(tester.testTextInput.isVisible, isTrue);
      await tester.enterText(paid, '1000');
      await tester.pumpAndSettle();
      expect(c.totals.unpaid, 500);
      expect(
        find.text('Customer required for remaining balance'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('complete-sale')));
      await tester.pumpAndSettle();
      expect(c.fieldErrors['customer_id'], isNotNull);
      expect(find.text('Change').hitTestable(), findsOneWidget);
      expect(f.posts, isEmpty);
      final method = find.byKey(const ValueKey('sale-method-KPay'));
      await tester.ensureVisible(method);
      await tester.tap(method);
      await tester.pumpAndSettle();
      expect(c.paymentMethod, 'KPay');
      final exact = find.byKey(const ValueKey('cash-exact'));
      await tester.ensureVisible(exact);
      await tester.tap(exact);
      await tester.pumpAndSettle();
      expect(c.paidAmount, '1500');
      expect(c.totals.unpaid, 0);
      expect(
        find.text('Customer required for remaining balance'),
        findsNothing,
      );
      expect(f.posts, isEmpty);
    },
  );

  testWidgets('cash shortcuts remain editable with the system keyboard', (
    tester,
  ) async {
    final c = await SellFixture().launch(tester);
    c.add({
      ...product(1),
      'price': 65000,
      'prices': [
        {'name': 'Retail', 'price': 65000},
      ],
    });
    await go(tester, '/sell/checkout');
    final shortcut = find.widgetWithText(OutlinedButton, '70,000');
    await tester.ensureVisible(shortcut);
    await tester.tap(shortcut);
    await tester.pumpAndSettle();
    expect(c.paidAmount, '70000');
    expect(c.totals.change, 5000);
    await tester.enterText(find.byKey(const ValueKey('sale-paid')), '7000');
    await tester.pumpAndSettle();
    expect(c.paidAmount, '7000');
  });

  testWidgets('FOC checkout omits payment and customer entry', (tester) async {
    final f = SellFixture(), c = await f.launch(tester);
    c.add(product(1));
    c.quantity(0, 0);
    c.quantity(0, 1, free: true);
    await go(tester, '/sell/checkout');
    expect(find.text('Amount due'), findsOneWidget);
    expect(find.byKey(const ValueKey('sale-paid')), findsNothing);
    expect(find.text('Change'), findsNothing);
    expect(find.text('No payment or customer is required.'), findsOneWidget);
    expect(f.posts, isEmpty);
  });

  testWidgets('formatted tender keeps the caret when inserting and deleting', (
    tester,
  ) async {
    final c = await SellFixture().launch(tester);
    c.add(product(1));
    c.payment(paid: '12345');
    await go(tester, '/sell/checkout');
    final field = tester.widget<TextField>(
      find.descendant(
        of: find.byKey(const ValueKey('sale-paid')),
        matching: find.byType(TextField),
      ),
    );
    final controller = field.controller!;
    await tester.showKeyboard(find.byKey(const ValueKey('sale-paid')));
    tester.testTextInput.updateEditingValue(
      const TextEditingValue(
        text: '1985',
        selection: TextSelection.collapsed(offset: 3),
      ),
    );
    await tester.pumpAndSettle();
    expect(c.paidAmount, '1985');
    expect(controller.text, '1,985');
    expect(controller.selection.extentOffset, 4);
    tester.testTextInput.updateEditingValue(
      const TextEditingValue(
        text: '1,95',
        selection: TextSelection.collapsed(offset: 3),
      ),
    );
    await tester.pumpAndSettle();
    expect(c.paidAmount, '195');
    expect(controller.selection.extentOffset, 2);
    await tester.enterText(find.byKey(const ValueKey('sale-paid')), 'invalid');
    await tester.pumpAndSettle();
    expect(c.paidAmount, '195');
  });

  testWidgets('discount and tender use native input independently', (
    tester,
  ) async {
    final f = SellFixture(), c = await f.launch(tester);
    c.add(product(1));
    await go(tester, '/sell/checkout');
    final toggle = find.byKey(const ValueKey('checkout-discount-toggle'));
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    final discount = find.byKey(const ValueKey('sale-discount'));
    await tester.enterText(discount, '100');
    await tester.pumpAndSettle();
    expect(c.totals.total, 1400);
    expect(find.byKey(const ValueKey('keypad-1')), findsNothing);
    await tester.enterText(find.byKey(const ValueKey('sale-paid')), '2');
    await tester.pumpAndSettle();
    expect(c.paidAmount, '2');
    expect(c.discount, '100');
    expect(tester.testTextInput.isVisible, isTrue);
    expect(f.posts, isEmpty);
  });

  testWidgets(
    'order details and inline method changes retain the checkout draft',
    (tester) async {
      final f = SellFixture(), c = await f.launch(tester);
      c.add(product(1));
      c.payment(paid: '2000', discount: '100');
      await go(tester, '/sell/checkout');
      final requests = f.harness.businessRequests.length;
      final details = find.byKey(const ValueKey('checkout-order-details'));
      for (final closeWithBack in [false, true]) {
        await tester.ensureVisible(details);
        await tester.tap(details);
        await tester.pumpAndSettle();
        expect(find.text('Product 1'), findsWidgets);
        expect(find.text('Subtotal'), findsOneWidget);
        expect(find.byTooltip('Close panel'), findsOneWidget);
        if (closeWithBack) {
          await tester.binding.handlePopRoute();
        } else {
          await tester.tap(find.byTooltip('Close panel'));
        }
        await tester.pumpAndSettle();
        expect(find.byTooltip('Close panel'), findsNothing);
      }
      for (final name in ['KPay', 'Cash']) {
        final method = find.byKey(ValueKey('sale-method-$name'));
        await tester.ensureVisible(method);
        await tester.tap(method);
        await tester.pumpAndSettle();
      }
      expect(c.paymentMethod, 'Cash');
      expect(c.paidAmount, '2000');
      expect(c.discount, '100');
      expect(c.cart.single.quantity, 1);
      expect(f.harness.businessRequests.length, requests);
      expect(f.posts, isEmpty);
    },
  );
  testWidgets('checkout common navigation preserves the sale draft on Back', (
    tester,
  ) async {
    final f = SellFixture(), c = await f.launch(tester);
    c.add(product(1));
    c.payment(paid: '2000', discount: '100');
    await go(tester, '/sell/checkout');

    await h.openDrawer(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(SellCheckoutScreen), findsOneWidget);
    expect(h.scaffold(tester).isDrawerOpen, isFalse);
    await h.drawerTo(tester, 'reports');
    expect(h.route(tester), '/reports');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(SellCheckoutScreen), findsOneWidget);
    await h.bottomTo(tester, 'products');
    expect(h.route(tester), '/products');
    final requests = f.harness.businessRequests.length;
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(SellCheckoutScreen), findsOneWidget);
    expect(c.cart.single.quantity, 1);
    expect(c.paidAmount, '2000');
    expect(c.discount, '100');
    expect(f.harness.businessRequests.length, requests);
    expect(f.posts, isEmpty);
  });

  testWidgets('long customer lists keep actions visible while paginating', (
    tester,
  ) async {
    final f = SellFixture()..customerCount = 120;
    final c = await f.launch(tester);
    c.add(product(1));
    await go(tester, '/sell/checkout');
    await tester.tap(find.text('Change'));
    await tester.pumpAndSettle();
    final create = find.widgetWithText(MkButton, 'New customer');
    final walkIn = find.widgetWithText(MkButton, 'Walk-in customer');
    expect(find.widgetWithText(MkButton, 'Confirm selection'), findsNothing);
    void visible() {
      expect(create.hitTestable(), findsOneWidget);
      expect(walkIn.hitTestable(), findsOneWidget);
    }

    visible();
    final list = find.byKey(const ValueKey('customer-picker-list'));
    expect(tester.getSize(list).height, greaterThan(400));
    expect(
      tester.getRect(list).bottom,
      lessThanOrEqualTo(tester.getRect(create).top),
    );
    for (var step = 0; step < 8; step++) {
      await tester.drag(list, const Offset(0, -600));
      await tester.pumpAndSettle();
    }
    visible();
    expect(
      f.harness.businessRequests
          .where(
            (r) =>
                r.url.path.endsWith('/customers') &&
                r.url.queryParameters['offset'] != '0',
          )
          .length,
      greaterThan(0),
    );
    await tester.tap(walkIn);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Close customer picker'), findsNothing);
    await tester.tap(find.text('Change'));
    await tester.pumpAndSettle();
    await tester.tap(create);
    await tester.pumpAndSettle();
    expect(find.byType(SellCustomerScreen), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(SellCheckoutScreen), findsOneWidget);
    expect(c.customer, isNull);
    expect(c.cart.length, 1);
    expect(f.posts, isEmpty);
  });

  testWidgets(
    'main customer form keeps common navigation and allows optional phone',
    (tester) async {
      final f = SellFixture(), c = await f.launch(tester);
      c.add(product(1));
      c.payment(paid: '2000');
      await go(tester, '/sell/checkout');
      await tester.tap(find.text('Change'));
      await tester.pumpAndSettle();
      await button(tester, 'New customer');
      expect(find.byType(WorkspaceBottomBar), findsOneWidget);
      expect(find.text('Contact information'), findsOneWidget);
      expect(find.text('Additional details'), findsOneWidget);
      final name = find.byKey(const ValueKey('new-sale-customer-name'));
      await tester.enterText(name, 'Form draft');
      await h.openDrawer(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(SellCustomerScreen), findsOneWidget);
      await h.bottomTo(tester, 'products');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(SellCustomerScreen), findsOneWidget);
      expect(tester.widget<MkTextField>(name).controller!.text, 'Form draft');
      await button(tester, 'Cancel');
      expect(find.byType(SellCheckoutScreen), findsOneWidget);
      expect(c.customer, isNull);
      expect(c.paidAmount, '2000');
      expect(f.posts, isEmpty);
      await tester.tap(find.text('Change'));
      await tester.pumpAndSettle();
      await button(tester, 'New customer');
      await tester.enterText(name, 'Name only');
      await button(tester, 'Create customer');
      expect(find.byType(SellCheckoutScreen), findsOneWidget);
      expect(c.customer!['name'], 'Name only');
      expect(jsonDecode(f.posts.single.body)['phone'], '');
      expect(c.cart.length, 1);
      expect(c.paidAmount, '2000');
    },
  );

  for (final width in [393.0, 1366.0]) {
    testWidgets(
      'app-bar action slots and margins match all Sell pages at $width',
      (tester) async {
        final c = await SellFixture().launch(tester, width: width);
        c.add(product(1));
        final router = GoRouter.of(
          tester.element(find.byType(SellProductsScreen)),
        );
        final sidebar = find.byKey(const ValueKey('workspace-sidebar'));
        expect(sidebar, findsNothing);
        expect(find.byType(WorkspaceBottomBar), findsOneWidget);
        void checkToolbar() {
          final inset = sidebar.evaluate().isEmpty
              ? 0.0
              : tester.getSize(sidebar).width;
          final action = find.byTooltip(
            inset > 0 ? 'Shop chat' : 'Open app menu',
          );
          final rect = tester.getRect(action);
          expect(rect.size, const Size(48, 48));
          expect(rect.right, closeTo(width - MkAppBarStyle.edge, .01));
        }

        checkToolbar();
        for (final path in [
          '/sell/cart',
          '/sell/checkout',
          '/sell/customer/new',
        ]) {
          router.push(path);
          await tester.pumpAndSettle();
          checkToolbar();
          expect(tester.getSize(find.byTooltip('Back')), const Size(48, 48));
        }
        await h.bottomTo(tester, 'products');
        checkToolbar();
      },
    );
  }

  testWidgets(
    'inline price choices reprice the cart and reject missing prices',
    (tester) async {
      final c = await SellFixture().launch(tester);
      expect(find.text('2 products'), findsNothing);
      c.add(product(1));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('sell-price-Wholesale')));
      await tester.pumpAndSettle();
      expect(c.priceType, 'Wholesale');
      expect(c.cart.single.unitPrice, 1200);
      await tester.tap(find.byKey(const ValueKey('sell-price-Retail')));
      await tester.pumpAndSettle();
      c.add(product(2, wholesale: false));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('sell-price-Wholesale')));
      await tester.pumpAndSettle();
      expect(c.priceType, 'Retail');
      expect(c.cart.first.unitPrice, 1500);
      expect(c.notice, isNotNull);
    },
  );

  testWidgets('Android predictive Back is advertised for nested Sell routes', (
    tester,
  ) async {
    final flags = <bool>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'SystemNavigator.setFrameworkHandlesBack') {
          flags.add(call.arguments as bool);
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    final lifecycle = tester.binding.lifecycleState;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    addTearDown(
      () => tester.binding.handleAppLifecycleStateChanged(
        lifecycle ?? AppLifecycleState.detached,
      ),
    );
    final c = await SellFixture().launch(tester);
    expect(flags.last, isFalse);
    c.add(product(1));
    await go(tester, '/sell/cart');
    expect(flags.last, isTrue);
    await button(tester, 'Continue to checkout');
    expect(flags.last, isTrue);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(SellCartScreen), findsOneWidget);
    expect(flags.last, isTrue);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(SellProductsScreen), findsOneWidget);
    expect(flags.last, isFalse);
  });
  test('Sell typography retains readable foregrounds in both themes', () {
    for (final base in [AppTheme.light, AppTheme.dark]) {
      final theme = MkSellStyle.theme(base);
      expect(theme.textTheme.bodyMedium!.color, theme.colorScheme.onSurface);
      expect(theme.textTheme.bodyLarge!.color, theme.colorScheme.onSurface);
    }
  });
  test(
    'money, FOC and decimal totals follow Capacitor rounding and clamps',
    () {
      final line = SaleLine(
        product: product(1),
        priceType: 'Retail',
        unitPrice: 1500,
        quantity: 1.25,
        free: 3,
      );
      final totals = SaleTotals([line], 75, 2000);
      expect(totals.subtotal, 1875);
      expect(totals.total, 1800);
      expect(totals.paid, 1800);
      expect(totals.unpaid, 0);
      expect(totals.change, 200);
      expect(SaleTotals([line], 99999, 0).total, 0);
      expect(quantityLabel(1.125), '1.125');
      expect(saleMoney(1500000, 'Ks'), '1,500,000 Ks');
      expect(productPrice(product(1), 'wholesale'), 1200);
      expect(productPrice(product(2, wholesale: false), 'Wholesale'), 0);
      expect(
        productPrice({
          'price': 123,
          'prices': [
            {'name': 'Retail', 'price': 0},
          ],
        }, 'Retail'),
        0,
      );
    },
  );

  test('bounded pagination deduplicates, retains rows on failure and retries offset', () async {
    var fail = true;
    final queries = <Map<String, String>>[];
    final list = PagedController(
      pageSize: 2,
      fetch: (q) async {
        queries.add(q);
        if (q['offset'] == '0') {
          return {
            'items': [
              {'id': 1},
              {'id': 2},
            ],
            'total': 4,
          };
        }
        if (fail) throw Exception('offline');
        return {
          'items': [
            {'id': 2},
            {'id': 3},
          ],
          'total': 4,
        };
      },
    );
    addTearDown(list.dispose);
    await list.reload(parameters: {'q': 'drink'});
    await list.loadMore();
    expect(list.items.length, 2);
    expect(list.error, isNotNull);
    fail = false;
    await list.loadMore();
    expect(list.items.map((p) => p['id']), [1, 2, 3]);
    expect(list.exhausted, isTrue);
    expect(queries.last, {
      'q': 'drink',
      'with_total': 'true',
      'limit': '2',
      'offset': '2',
    });
  });

  test(
    'old list responses cannot replace a newer search or a reset account',
    () async {
      final old = Completer<Object?>();
      final list = PagedController(
        fetch: (q) async => q['q'] == 'old'
            ? old.future
            : {
                'items': [
                  {'id': 2},
                ],
                'total': 1,
              },
      );
      final request = list.reload(parameters: {'q': 'old'});
      await list.reload(parameters: {'q': 'new'});
      old.complete({
        'items': [
          {'id': 1},
        ],
        'total': 1,
      });
      await request;
      expect(list.items.single['id'], 2);
      list.reset();
      expect(list.items, isEmpty);
      list.dispose();
    },
  );

  testWidgets(
    'cart merges quantities and atomic repricing rejects missing prices',
    (tester) async {
      final c = await SellFixture().launch(tester);
      c.add(product(1));
      c.add(product(1));
      c.add(product(2, wholesale: false));
      expect(c.cart.length, 2);
      expect(c.cart.first.quantity, 2);
      expect(await c.reprice('Wholesale'), isFalse);
      expect(c.priceType, 'Retail');
      expect(c.cart.first.unitPrice, 1500);
      c.remove(1);
      expect(await c.reprice('Wholesale'), isTrue);
      expect(c.cart.first.unitPrice, 1200);
      c.quantity(0, 1.23456);
      c.quantity(0, 2, free: true);
      expect(c.cart.first.quantity, 1.235);
      expect(c.payload['items'][0]['foc_quantity'], 2);
      expect(await c.barcode('SKU-1'), isTrue);
      expect(c.cart.first.quantity, 2.235);
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'unpaid requires a customer; full credit and FOC payloads match API',
    (tester) async {
      final f = SellFixture(), c = await f.launch(tester);
      c.add(product(1));
      expect(await c.submit(), isFalse);
      expect(c.fieldErrors['customer_id'], isNotNull);
      expect(f.posts, isEmpty);
      c.chooseCustomer({'id': 8});
      expect(c.payload['payment_type'], 'credit');
      expect(c.payload['payment_method'], 'Credit');
      c.quantity(0, 0);
      c.quantity(0, 2, free: true);
      expect(c.payload['payment_method'], 'FOC');
      expect(c.payload['customer_id'], isNull);
      expect(await c.submit(), isTrue);
      expect(f.posts.length, 1);
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'receipt failure preserves success and receipt retry never posts twice',
    (tester) async {
      final f = SellFixture()..receiptFails = true;
      final c = await f.launch(tester);
      c.add(product(1));
      c.payment(paid: '2000');
      expect(await c.submit(), isTrue);
      expect(c.completed, isTrue);
      expect(c.receipt!['sale']['change'], 500);
      expect(c.notice, contains('Sale saved'));
      f.receiptFails = false;
      await c.loadReceipt();
      expect(c.receipt!['sale']['change'], 500);
      expect(f.posts.length, 1);
      expect(await c.submit(), isFalse);
      expect(f.posts.length, 1);
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'PIN and validation failures preserve draft; uncertain requests prevent repost',
    (tester) async {
      final f = SellFixture()..status = 403;
      final c = await f.launch(tester);
      c.add(product(1));
      c.payment(paid: '1500');
      expect(await c.submit(), isFalse);
      expect(c.fieldErrors['admin_pin_required'], isTrue);
      expect(c.cart.length, 1);
      f.status = 422;
      expect(await c.submit(pin: '1234'), isFalse);
      expect(jsonDecode(f.posts.last.body)['authorization_pin'], '1234');
      expect(c.fieldErrors['items.0.quantity'], 'Not enough stock');
      expect(c.payload.containsKey('authorization_pin'), isFalse);
      f.status = 402;
      await c.submit();
      expect(c.fieldErrors['subscription_blocked'], isTrue);
      f.failNetwork = true;
      await c.submit();
      expect(c.uncertain, isTrue);
      final count = f.posts.length;
      expect(await c.submit(), isFalse);
      expect(f.posts.length, count);
      await tester.pumpAndSettle();
    },
  );

  testWidgets('pending submission freezes cart and ignores double taps', (
    tester,
  ) async {
    final f = SellFixture();
    final c = await f.launch(tester);
    f.pending = Completer<http.Response>();
    c.add(product(1));
    c.payment(paid: '1500');
    final request = c.submit();
    c.add(product(2));
    c.remove(0);
    c.quantity(0, 10);
    expect(c.cart.single.quantity, 1);
    expect(await c.submit(), isFalse);
    await tester.pump();
    f.pending!.complete(h.response({'id': 22}));
    expect(await request, isTrue);
    expect(f.posts.length, 1);
    await tester.pumpAndSettle();
  });

  testWidgets(
    'Products to Cart to Checkout and Back preserves search, cart and tender',
    (tester) async {
      final f = SellFixture(), c = await f.launch(tester);
      final search = find.byKey(const ValueKey('sell-search'));
      if (search.evaluate().isNotEmpty) {
        await tester.enterText(search, 'Product');
        await tester.pump(const Duration(milliseconds: 350));
      }
      final card = tester.getRect(find.byKey(const ValueKey('sell-product-1')));
      await tester.tapAt(Offset(card.right - 28, card.center.dy));
      await tester.pumpAndSettle();
      expect(c.cart.single.quantity, 1);
      final catalogRequests = f.harness.businessRequests
          .where((r) => r.url.path.endsWith('/products'))
          .length;
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('View cart'));
      await tester.pumpAndSettle();
      expect(find.byType(SellCartScreen), findsOneWidget);
      expect(
        tester.getRect(find.byKey(const ValueKey('cart-stock-1'))).left -
            tester
                .getRect(find.byKey(const ValueKey('cart-product-name-1')))
                .right,
        closeTo(7, .01),
      );
      await tester.tap(find.byTooltip('Increase Product 1 quantity'));
      await tester.pumpAndSettle();
      expect(c.cart.single.quantity, 2);
      await button(tester, 'Continue to checkout');
      expect(find.byType(SellCheckoutScreen), findsOneWidget);
      c.payment(paid: '1000');
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(SellCartScreen), findsOneWidget);
      expect(c.paidAmount, '1000');
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.byType(SellProductsScreen), findsOneWidget);
      expect(c.cart.single.quantity, 2);
      expect(c.search, 'Product');
      expect(
        f.harness.businessRequests
            .where((r) => r.url.path.endsWith('/products'))
            .length,
        catalogRequests,
      );
      expect(f.posts, isEmpty);
    },
  );

  testWidgets(
    'customer selection applies immediately and new customer returns to retained checkout',
    (tester) async {
      final f = SellFixture(), c = await f.launch(tester);
      c.add(product(1));
      await go(tester, '/sell/cart');
      await button(tester, 'Continue to checkout');
      await tester.tap(find.text('Change'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('sale-customer-8')));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Close customer picker'), findsNothing);
      expect(c.customer!['id'], 8);
      await tester.tap(find.text('Change'));
      await tester.pumpAndSettle();
      await button(tester, 'Walk-in customer');
      expect(find.byTooltip('Close customer picker'), findsNothing);
      expect(c.customer, isNull);
      await tester.tap(find.text('Change'));
      await tester.pumpAndSettle();
      await button(tester, 'New customer');
      expect(find.byType(SellCustomerScreen), findsOneWidget);
      await button(tester, 'Create customer');
      expect(f.posts, isEmpty);
      final fields = tester
          .widgetList<MkTextField>(find.byType(MkTextField))
          .where((f) => f.controller != null)
          .toList();
      final values = [
        ' New Customer ',
        '09123456789',
        'OWNER@EXAMPLE.COM',
        'Address',
        'Note',
      ];
      for (var i = 0; i < fields.length; i++) {
        fields[i].controller!.text = values[i];
      }
      await button(tester, 'Create customer');
      expect(find.byType(SellCheckoutScreen), findsOneWidget);
      expect(c.customer!['name'], 'New Customer');
      expect(jsonDecode(f.posts.single.body)['email'], 'owner@example.com');
      expect(c.cart.length, 1);
      expect(c.cart.single.quantity, 1);
    },
  );

  testWidgets(
    'filter Apply and Reset close the drawer and preserve debounced search',
    (tester) async {
      final f = SellFixture(), c = await f.launch(tester);
      final initial = f.harness.businessRequests
          .where((r) => r.url.path.endsWith('/products'))
          .length;
      await tester.enterText(find.byKey(const ValueKey('sell-search')), 'rice');
      await tester.pump(const Duration(milliseconds: 200));
      expect(
        f.harness.businessRequests
            .where((r) => r.url.path.endsWith('/products'))
            .length,
        initial,
      );
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pumpAndSettle();
      expect(c.search, 'rice');
      await tester.tap(find.byKey(const ValueKey('sell-filters')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Drinks').hitTestable());
      await tester.pumpAndSettle();
      await button(tester, 'Apply filters');
      expect(c.category, 'Drinks');
      await tester.tap(find.byKey(const ValueKey('sell-filters')));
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
        'Drinks',
        reason: 'Keep the list unchanged until the drawer closes',
      );
      await tester.pumpAndSettle();
      expect(c.category, '');
      expect(find.text('Apply filters'), findsNothing);
      expect(find.byKey(const ValueKey('sell-filters')), findsOneWidget);
      expect(c.search, 'rice');
    },
  );

  testWidgets(
    'checkout Exact and Complete sale uses one intercepted sale request',
    (tester) async {
      final f = SellFixture(), c = await f.launch(tester, width: 1366);
      for (final (index, price) in [164000, 180000, 3000, 75000].indexed) {
        c.add({...product(index + 1), 'price': price, 'prices': []});
      }
      await go(tester, '/sell/cart');
      await button(tester, 'Continue to checkout');
      await tester.ensureVisible(find.byKey(const ValueKey('cash-exact')));
      await tester.tap(find.byKey(const ValueKey('cash-exact')));
      await tester.pumpAndSettle();
      expect(c.paidAmount, '422000');
      expect(find.text('Fully paid'), findsOneWidget);
      expect(
        find.text('Customer required for remaining balance'),
        findsNothing,
      );
      await tester.tap(find.byKey(const ValueKey('complete-sale')));
      await tester.pumpAndSettle();
      expect(c.completed, isTrue);
      expect(find.text('Sale complete'), findsWidgets);
      expect(f.posts.length, 1);
      expect(jsonDecode(f.posts.single.body)['paid_amount'], 422000);
      await button(tester, 'Start new sale');
      expect(find.byType(SellProductsScreen), findsOneWidget);
      expect(c.cart, isEmpty);
    },
  );

  testWidgets(
    'native Back closes drawer before nested route, then returns cart and products',
    (tester) async {
      final f = SellFixture(), c = await f.launch(tester);
      c.add(product(1));
      await go(tester, '/sell/cart');
      await h.openDrawer(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(SellCartScreen), findsOneWidget);
      expect(h.scaffold(tester).isDrawerOpen, isFalse);
      await button(tester, 'Continue to checkout');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(SellCartScreen), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(SellProductsScreen), findsOneWidget);
      expect(c.cart.length, 1);
      expect(f.posts, isEmpty);
    },
  );

  testWidgets('logout discards cart and cannot restore late sale response', (
    tester,
  ) async {
    final f = SellFixture(), c = await f.launch(tester);
    c.add(product(1));
    c.payment(paid: '1500');
    f.pending = Completer<http.Response>();
    final result = c.submit();
    await tester.pump();
    await c.workspace.auth.signOut();
    f.pending!.complete(h.response({'id': 22}));
    expect(await result, isFalse);
    expect(c.cart, isEmpty);
    expect(c.receipt, isNull);
    expect(c.products.items, isEmpty);
    await tester.pumpAndSettle();
  });

  for (final width in [320.0, 393.0, 768.0, 1366.0]) {
    testWidgets('Sell layouts fit $width at 2x text with cart and checkout', (
      tester,
    ) async {
      final c = await SellFixture().launch(
        tester,
        width: width,
        scale: 2,
        dark: width == 768,
      );
      c.add(product(1));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('View cart'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await button(tester, 'Continue to checkout');
      expect(tester.takeException(), isNull);
      GoRouter.of(tester.element(find.byType(SellCheckoutScreen)))
          .push('/sell/customer/new');
      await tester.pumpAndSettle();
      expect(find.byType(SellCustomerScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
