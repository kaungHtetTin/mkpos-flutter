import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mkpos_mobile/core/ui/mk_ui.dart';
import 'package:mkpos_mobile/features/sell/sell_checkout_screen.dart';
import 'package:mkpos_mobile/features/sell/sell_controller.dart';
import 'package:mkpos_mobile/features/shop/shop_menu.dart';

import 'sell_test.dart' as s;
import 'inventory_test.dart' as i;
import 'purchase_test.dart' as p;
import 'workspace_navigation_test.dart' as h;

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  testWidgets(
    'Catalog reuses recent searches and removes filters independently',
    (t) async {
      final c = await i.InventoryFixture().launch(t);
      final input = find.byKey(const ValueKey('inventory-search'));
      await t.enterText(input, '001');
      await t.pump(const Duration(milliseconds: 350));
      await t.pumpAndSettle();
      await t.enterText(input, '');
      await t.pump(const Duration(milliseconds: 350));
      await t.pumpAndSettle();
      expect(find.text('001'), findsOneWidget);
      await p.tap(t, find.text('001'));
      expect(c.search, '001');
      await c.filters(category: 'Food', stock: 'in_stock');
      await t.pumpAndSettle();
      expect(find.byType(InputChip), findsNWidgets(2));
      await p.tap(t, find.widgetWithText(InputChip, 'Food'));
      expect(c.search, '001');
      expect(c.category, '');
      expect(c.stock, 'in_stock');
      addTearDown(t.view.resetViewInsets);
      t.view.viewInsets = const FakeViewPadding(bottom: 250);
      await t.pumpAndSettle();
      expect(find.byTooltip('Add product'), findsNothing);
    },
  );
  testWidgets(
    'Held stock changes must be acknowledged and unavailable items keep the hold',
    (t) async {
      final c = await s.SellFixture().launch(t);
      c.add(s.product(1));
      c.quantity(0, 15);
      expect(await c.hold(), isTrue);
      final saved = c.held.single;
      var asked = false;
      expect(
        await c.resumeHeld(saved, (lines) async {
          asked = lines.single.overStock;
          return false;
        }),
        isFalse,
      );
      expect(asked, isTrue);
      expect(c.cart, isEmpty);
      saved['items'][0]['product_id'] = 999;
      expect(await c.resumeHeld(saved, (_) async => true), isFalse);
      expect(c.held, hasLength(1));
      expect(c.cart, isEmpty);
      await t.pumpAndSettle();
    },
  );
  testWidgets('Sell removal keeps View cart immediately accessible', (t) async {
    final c = await s.SellFixture().launch(t, width: 360);
    await p.tap(t, find.byKey(const ValueKey('sell-product-1')));
    await p.tap(t, find.byTooltip('Increase quantity'));
    expect(c.cart.single.quantity, 2);
    final quantity = find.byKey(const ValueKey('sell-quantity-1'));
    expect(t.getSize(quantity).width, greaterThanOrEqualTo(48));
    expect(t.getSize(quantity).height, greaterThanOrEqualTo(48));
    await p.tap(t, quantity);
    await t.enterText(find.byType(TextField).last, '3.5');
    await p.tap(t, find.text('Apply'));
    expect(c.cart.single.quantity, 3.5);
    c.quantity(0, 1);
    c.add(s.product(2));
    await t.pumpAndSettle();
    await p.tap(t, find.byTooltip('Decrease quantity').first);
    expect(c.cart.single.id, 2);
    expect(find.byType(SnackBar), findsNothing);
    expect(h.route(t), '/sell');
    await t.tap(find.byTooltip('View cart'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('cart-stock-2')), findsOneWidget);
    await p.tap(t, find.text('Remove'));
    expect(c.cart, isEmpty);
    expect(find.byType(SnackBar), findsNothing);
    expect(find.text('Undo'), findsNothing);
  });
  testWidgets(
    'Cart removal keeps checkout accessible with the remaining item',
    (t) async {
      final c = await s.SellFixture().launch(t, width: 360);
      c.add(s.product(1));
      c.add(s.product(2));
      await t.pumpAndSettle();
      await p.tap(t, find.byTooltip('View cart'));
      await p.tap(t, find.text('Remove').first);
      expect(c.cart.single.id, 2);
      expect(find.byType(SnackBar), findsNothing);
      final checkout = find.text('Continue to checkout');
      expect(checkout.hitTestable(), findsOneWidget);
      await t.tap(checkout);
      await t.pumpAndSettle();
      expect(find.byType(SellCheckoutScreen), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('cart-stock-2')), findsOneWidget);
      expect(c.cart.single.id, 2);
    },
  );
  testWidgets(
    'Held sale survives reload, cannot overwrite work and checks price and stock',
    (t) async {
      final fixture = s.SellFixture();
      final c = await fixture.launch(t);
      c.add(s.product(1));
      c.quantity(0, 3);
      c.quantity(0, 2, free: true);
      c.payment(discount: '20', paid: '900');
      await t.pumpAndSettle();
      await p.tap(t, find.byTooltip('Held sales'));
      await p.tap(t, find.text('Hold current sale'));
      expect(c.cart, isEmpty);
      expect(c.held, hasLength(1));
      c.held.clear();
      await c.loadHeld();
      expect(c.held, hasLength(1));
      c.add(s.product(2));
      expect(await c.resumeHeld(c.held.single, (_) async => true), false);
      c.newSale();
      c.held.single['items'][0]['unit_price'] = 10;
      expect(await c.resumeHeld(c.held.single, (_) async => false), isFalse);
      expect(c.held, hasLength(1));
      expect(
        await c.resumeHeld(
          c.held.single,
          (lines) async => lines.single.unitPrice == 1500,
        ),
        isTrue,
      );
      expect(c.cart.single.free, 2);
      expect(c.cart.single.quantity, 3);
      expect(c.discount, '20');
      expect(c.paidAmount, '');
      expect(c.held, isEmpty);
      expect(fixture.posts, isEmpty);
      await t.pumpAndSettle();
    },
  );
  testWidgets(
    'Product saves, resumes and discards a draft without a server write',
    (t) async {
      final f = i.InventoryFixture();
      final inventory = await f.launch(t);
      await p.tap(t, find.byTooltip('Add product'));
      await i.text(t, 'name', 'Retain draft');
      await t.pump(const Duration(milliseconds: 600));
      final key = WorkStore.key(inventory.workspace.workScope, 'product');
      expect((await WorkStore.read(key))['fields']['name'], 'Retain draft');
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await p.tap(t, find.text('Save draft'));
      await p.tap(t, find.byTooltip('Add product'));
      await p.tap(t, find.text('Continue draft'));
      expect(find.text('Retain draft'), findsOneWidget);
      await i.button(t, 'Cancel');
      await p.tap(t, find.text('Discard'));
      await p.tap(t, find.byTooltip('Add product'));
      expect(await WorkStore.read(key), isNull);
      expect(find.text('Continue draft'), findsNothing);
      expect(f.mutations, isEmpty);
    },
  );
  testWidgets('Purchase undo restores the exact line and draft step', (
    t,
  ) async {
    await p.Fixture().launch(t);
    await p.tap(t, find.byTooltip('New purchase'));
    await p.button(t, 'Continue');
    await p.tap(t, find.text('Green tea'));
    await p.button(t, 'Continue');
    await t.enterText(find.byKey(const ValueKey('items.0.quantity')), '7');
    await p.tap(t, find.byTooltip('Remove Green tea'));
    await t.pump(const Duration(seconds: 2));
    await p.tap(t, find.text('Undo'));
    final input = find.byKey(const ValueKey('items.0.quantity'));
    expect(t.widget<MkTextField>(input).controller!.text, '7');
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await p.tap(t, find.text('Save draft'));
    await p.tap(t, find.byTooltip('New purchase'));
    await p.tap(t, find.text('Continue draft'));
    expect(t.widget<MkTextField>(input).controller!.text, '7');
  });
  testWidgets(
    'Purchase Undo closes after three seconds without restoring the item',
    (t) async {
      await p.Fixture().launch(t);
      await p.tap(t, find.byTooltip('New purchase'));
      await p.button(t, 'Continue');
      await p.tap(t, find.text('Green tea'));
      await p.button(t, 'Continue');
      await p.tap(t, find.byTooltip('Remove Green tea'));
      await t.pump(const Duration(seconds: 2));
      expect(find.text('Undo').hitTestable(), findsOneWidget);
      await t.pump(const Duration(seconds: 1));
      await t.pumpAndSettle();
      expect(find.byType(SnackBar), findsNothing);
      expect(find.byTooltip('Remove Green tea'), findsNothing);
    },
  );
  testWidgets('Long press and left swipe open actions without changing stock', (
    t,
  ) async {
    final f = i.InventoryFixture();
    await f.launch(t);
    final row = find.text('Product 001');
    await t.longPress(row);
    await t.pumpAndSettle();
    expect(find.text('Product details'), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await t.fling(row, const Offset(-180, 0), 800);
    await t.pumpAndSettle();
    expect(find.text('Product details'), findsOneWidget);
    expect(f.mutations, isEmpty);
  });
  testWidgets('Long product lists return to top by shortcut and active tab', (
    t,
  ) async {
    await i.InventoryFixture(count: 65).launch(t);
    final list = find.byKey(const PageStorageKey('inventory-list'));
    for (final shortcut in [true, false]) {
      for (var j = 0; j < 5; j++) {
        await t.drag(list, const Offset(0, -440));
        await t.pumpAndSettle();
      }
      expect(find.byTooltip('Scroll to top'), findsOneWidget);
      if (shortcut) {
        final button = find.byType(MkScrollTopButton);
        final ink = find.descendant(of: button, matching: find.byType(InkWell));
        expect(t.widget<InkWell>(ink).customBorder, isA<CircleBorder>());
        final surface = t.widget<Material>(
          find.descendant(of: button, matching: find.byType(Material)).first,
        );
        expect(surface.shape, isA<CircleBorder>());
        expect(surface.clipBehavior, Clip.antiAlias);
        await p.tap(t, find.byTooltip('Scroll to top'));
      } else {
        final tab = find.byKey(const ValueKey('bottom-products'));
        await t.tap(tab);
        await t.pump(const Duration(milliseconds: 100));
        await t.tap(tab);
        await t.pumpAndSettle();
      }
      expect(find.byTooltip('Scroll to top'), findsNothing);
      expect(find.text('Product 001'), findsOneWidget);
    }
  });
  testWidgets('My Shop attention counters open the matching filters', (
    t,
  ) async {
    final app = h.Harness(
      sellHandler: (r) async {
        final path = r.url.path;
        if (path.endsWith('/chat/unread')) {
          return h.response({'unread_count': 3});
        }
        if (path.endsWith('/chat/config')) return h.response({'enabled': true});
        if (path.endsWith('/order-notifications')) {
          return h.response({'action_required_count': 8});
        }
        return h.response({
          'items': [],
          'total': r.url.queryParameters['limit'] == '1' ? 2 : 0,
        });
      },
    );
    await app.launch(t, initialPath: '/shop');
    final menu = t.widget<ShopMenuPage>(find.byType(ShopMenuPage));
    for (final name in ['orders', 'reviews', 'chat']) {
      await p.tap(t, find.byKey(ValueKey('attention-$name')));
      if (name == 'orders') expect(menu.orders.filters['status'], 'pending');
      if (name == 'reviews') {
        expect(menu.insights.reviews.filters['reply_status'], 'unreplied');
      }
      if (name == 'chat') expect(menu.chat.inbox.filters['filter'], 'unread');
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(h.route(t), '/shop');
    }
  });
}
