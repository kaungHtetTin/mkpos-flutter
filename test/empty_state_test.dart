import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mkpos_mobile/core/ui/mk_ui.dart';

import 'workspace_navigation_test.dart' as h;
import 'shop_menu_test.dart' show path, capture;
import 'purchase_test.dart' show tap;
import 'ui_fonts.dart';

Finder action(String label) =>
    find.descendant(of: find.byType(MkEmptyState), matching: find.text(label));

void main() {
  useUiFonts();
  for (final route in [
    'sell',
    'products',
    'purchases',
    'sales',
    'customers',
    'suppliers',
    'expenses',
    'transactions',
    'reports/product-sales',
    'shop/orders',
    'shop/chat',
    'shop/customers',
    'shop/reviews',
    'shop/catalog',
    'shop/promotions',
    'shop/contacts',
    'access',
  ]) {
    testWidgets('One empty list result for /$route with contextual actions', (
      t,
    ) async {
      final app = h.Harness(
        sellHandler: route == 'shop/chat'
            ? (r) async => h.response(
                r.url.path.endsWith('/chat/config')
                    ? {'enabled': true}
                    : {'items': [], 'total': 0},
              )
            : null,
      );
      await app.launch(t, initialPath: '/$route');
      expect(path(t), '/$route');
      expect(find.byType(MkEmptyState), findsOneWidget);
      expect(find.textContaining('caught up'), findsNothing);
      expect(find.text('No records found.'), findsNothing);
      expect(find.byType(MkSpinner), findsNothing);
      final originalSize = t.view.physicalSize;
      final beforeResize = app.businessRequests.length;
      for (final size in [
        const Size(600, 960),
        const Size(1024, 768),
        const Size(1440, 900),
      ]) {
        t.view.physicalSize = size;
        await t.pumpAndSettle();
        expect(t.takeException(), isNull, reason: '$route at $size');
        final header = find.byKey(const ValueKey('workspace-header'));
        if (route == 'access' || route == 'shop/contacts') {
          expect(
            find.descendant(of: header, matching: find.byType(MkAddButton)),
            findsOneWidget,
          );
        } else {
          expect(
            find.descendant(of: header, matching: find.byType(EditableText)),
            findsOneWidget,
            reason: '$route at $size',
          );
        }
        // Wide Sell has separate empty states for the catalog and cart.
        expect(
          find.byType(MkEmptyState),
          findsNWidgets(route == 'sell' && size.width >= 640 ? 2 : 1),
        );
      }
      t.view.physicalSize = originalSize;
      await t.pumpAndSettle();
      expect(app.businessRequests.length, beforeResize);
      if ([
        'products',
        'shop/reviews',
        'shop/contacts',
        'shop/promotions',
        'expenses',
      ].contains(route)) {
        await capture(t, 'empty-${route.replaceAll('/', '-')}');
      }
      if (route == 'shop/contacts') {
        await tap(t, action('Add contact'));
        expect(path(t), '/shop/contacts/new');
        await t.binding.handlePopRoute();
        await t.pumpAndSettle();
        expect(path(t), '/shop/contacts');
      } else if (route == 'access') {
        await tap(t, action('New role'));
        expect(path(t), '/access/roles/new');
        await t.binding.handlePopRoute();
        await t.pumpAndSettle();
        expect(path(t), '/access');
        await tap(t, find.text('Staff'));
        expect(find.text('No staff yet'), findsOneWidget);
        expect(action('New staff'), findsNothing);
      } else {
        if (route == 'reports/product-sales') {
          await tap(t, action('Change dates'));
          expect(find.text('Apply'), findsOneWidget);
          await t.binding.handlePopRoute();
          await t.pumpAndSettle();
          expect(path(t), '/reports/product-sales');
        }
        if (route == 'transactions') {
          await tap(t, find.text('Suppliers'));
          expect(find.text('No payments yet'), findsOneWidget);
        }
        final input = find.byType(EditableText).first;
        await t.enterText(input, 'nothing');
        await t.pump(const Duration(milliseconds: 360));
        await t.pumpAndSettle();
        expect(action('Clear search and filters'), findsOneWidget);
        if (route == 'shop/orders') {
          await capture(t, 'empty-filtered');
        }
        await tap(t, action('Clear search and filters'));
        expect(t.widget<EditableText>(input).controller.text, isEmpty);
        expect(action('Clear search and filters'), findsNothing);
        expect(find.byType(MkEmptyState), findsOneWidget);
        if (route == 'shop/promotions') {
          await tap(t, action('Add promotion'));
          expect(find.text('New coupon'), findsOneWidget);
          expect(find.text('New flash sale'), findsOneWidget);
          await t.binding.handlePopRoute();
          await t.pumpAndSettle();
          expect(path(t), '/shop/promotions');
        }
        final add = const {
          'products': 'Add product',
          'customers': 'New customer',
          'suppliers': 'New supplier',
          'purchases': 'New purchase',
          'expenses': 'New expense',
        }[route];
        if (add != null) {
          final before = app.businessRequests
              .where((r) => r.url.path.endsWith('/$route'))
              .length;
          final source = t.element(find.byType(MkEmptyState));
          await tap(t, action(add));
          expect(path(t), '/$route/new');
          await t.binding.handlePopRoute();
          await t.pumpAndSettle();
          expect(path(t), '/$route');
          expect(t.element(find.byType(MkEmptyState)), same(source));
          expect(
            app.businessRequests.where((r) => r.url.path.endsWith('/$route')),
            hasLength(before),
          );
        }
      }
    });
  }
  testWidgets('Empty price settings open the price type form and return', (
    t,
  ) async {
    final app = h.Harness(
      sellHandler: (r) async => h.response({'items': [], 'rules': []}),
    );
    await app.launch(t, initialPath: '/settings/prices');
    await tap(t, action('New price type'));
    expect(path(t), '/settings/prices/new');
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(path(t), '/settings/prices');
    expect(action('New price type'), findsOneWidget);
  });
  testWidgets(
    'Inventory shows one retry when metadata and products both fail',
    (t) async {
      bool failed = true;
      final app = h.Harness(
        sellHandler: (r) async {
          if (failed &&
              (r.url.path.endsWith('/products') ||
                  r.url.path.endsWith('/categories'))) {
            return h.response({'message': 'Please try again.'}, 503);
          }
          if (r.url.path.endsWith('/categories')) return h.response([]);
          return h.response({'items': [], 'total': 0});
        },
      );
      await app.launch(t, initialPath: '/products');
      expect(find.byType(MkEmptyState), findsOneWidget);
      expect(find.text('No products yet'), findsNothing);
      failed = false;
      await tap(t, action('Retry inventory'));
      expect(find.text('No products yet'), findsOneWidget);
      expect(action('Retry inventory'), findsNothing);
    },
  );
  testWidgets('A failed list replaces the placeholder, Retry recovers once', (
    t,
  ) async {
    int reads = 0;
    final app = h.Harness(
      sellHandler: (r) async {
        if (r.url.path.endsWith('/shop-admin/reviews') && ++reads == 1) {
          return h.response({'message': 'Try again later.'}, 503);
        }
        return h.response({'items': [], 'total': 0});
      },
    );
    await app.launch(t, initialPath: '/shop/reviews');
    expect(find.byType(MkEmptyState), findsOneWidget);
    expect(find.text('No reviews yet'), findsNothing);
    await capture(t, 'empty-error');
    await tap(t, action('Retry reviews'));
    expect(reads, 2);
    expect(find.text('No reviews yet'), findsOneWidget);
  });
  testWidgets('Read-only staff see the empty list without a create action', (
    t,
  ) async {
    final app = h.Harness(
      role: 'staff',
      permissions: ['shop', 'ecommerce_settings'],
      language: 'my',
    );
    app.metadata['action_permissions'] = ['shop_contacts.view'];
    await app.launch(
      t,
      initialPath: '/shop/contacts',
      dark: true,
      width: 320,
      scale: 1.4,
    );
    expect(find.byType(MkEmptyState), findsOneWidget);
    expect(t.widget<MkEmptyState>(find.byType(MkEmptyState)).action, isNull);
    await capture(t, 'empty-my');
  });
}
