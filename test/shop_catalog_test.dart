import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mkpos_mobile/core/ui/mk_ui.dart';
import 'package:mkpos_mobile/features/shop/orders.dart';
import 'package:mkpos_mobile/features/shop/catalog_model.dart';
import 'package:mkpos_mobile/features/shop/order_controller.dart';

import 'workspace_navigation_test.dart' as h;
import 'shop_menu_test.dart' show capture, path;
import 'shop_orders_test.dart' show back;
import 'shop_customers_test.dart' show search;
import 'purchase_test.dart' show tap, button;
import 'ui_fonts.dart';

OrderData product(int id) => {
  'id': id,
  'name': switch (id) {
    1 => 'Premium Jasmine Rice',
    2 => 'Sunflower Cooking Oil',
    3 => 'Green Tea Original',
    _ => 'Product $id',
  },
  'category': 'Groceries',
  'stock': id == 3 ? 0 : 47 + id,
  'base_unit': 'bag',
  'purchase_unit': 'box',
  'purchase_conversion_factor': 10,
  'base_price': 18500,
  'purchase_price': 185000,
  'currency': 'MMK',
  'price_type': 'Retail',
  'published': id == 1 ? 1 : 0,
  'description': 'Fresh stock, ready for your shop.',
  'unit': 'base',
};
OrderData promotion(int id) => {
  'id': id,
  'type': id == 2 ? 'flash_sale' : 'coupon',
  'code': 'WELCOME10',
  'name': id == 2 ? 'WEEKEND' : 'Welcome offer',
  'discount_type': 'percentage',
  'discount_value': 10,
  'minimum_subtotal': 0,
  'enabled': true,
  'status': id == 2 ? 'scheduled' : 'active',
  'usage_limit': 100,
  'used_count': 12,
  'starts_at': '2026-10-14T17:30:00Z',
  'ends_at': '2026-10-30T17:30:00Z',
  if (id == 2) ...{
    'product_id': 1,
    'product_name': 'Rice',
    'used_quantity': 3,
    'quantity_limit': 20,
  },
};

class ShopApi {
  final writes =
      <
        ({
          String method,
          String path,
          OrderData body,
          Map<String, String> query,
        })
      >[];
  final reads = <Uri>[];
  bool fail = false, conflict = false, pin = false;
  final contacts = <OrderData>[
    {
      'id': 1,
      'platform': 'phone',
      'label': 'Main shop',
      'value': '09 1234 5678',
    },
    {
      'id': 2,
      'platform': 'email',
      'label': 'Support',
      'value': 'hello@example.com',
    },
    {
      'id': 3,
      'platform': 'facebook',
      'label': 'Evergreen Market',
      'value': 'https://facebook.com/evergreenmarket',
    },
  ];
  h.Harness app({String lang = 'en', List<String>? actions}) {
    final app = h.Harness(
      language: lang,
      role: actions == null ? 'owner' : 'staff',
      permissions: actions == null
          ? []
          : ['shop', 'ecommerce_settings', 'ecommerce_catalog'],
      sellHandler: (r) async {
        final u = r.url, q = u.queryParameters, p = u.path;
        if (r.method != 'GET') {
          final body = r.body.isEmpty
              ? <String, dynamic>{}
              : jsonDecode(r.body) as OrderData;
          writes.add((method: r.method, path: p, body: body, query: q));
          if (pin && body['admin_pin'] != '1234') {
            return h.response({
              'code': 'admin_pin_required',
              'message': 'Authorization required',
            }, 403);
          }
          if (fail) {
            return h.response({
              'message': 'Save failed',
              'errors': {
                'name': ['Invalid name'],
              },
            }, 422);
          }
          if (p.contains(publicContacts)) {
            final id = int.tryParse(p.split('/').last) ?? 4;
            contacts.removeWhere((r) => r['id'] == id);
            if (r.method != 'DELETE') {
              contacts.add({'id': id, ...body});
            }
          }
          return h.response({'ok': true, 'id': 4});
        }
        reads.add(u);
        if (p.endsWith(publicContacts)) {
          return h.response({'items': contacts});
        }
        if (p.endsWith('$publications/filters')) {
          return h.response({
            'categories': ['Groceries', 'Tea'],
          });
        }
        if (p.endsWith(publications)) {
          final limit = int.parse(q['limit']!),
              offset = int.parse(q['offset'] ?? '0');
          final picker = q['flash_sale_picker'] == '1',
              ids = u.queryParametersAll['flash_sale_product_ids[]'];
          final total = q['q'] == 'none'
              ? 0
              : picker
              ? 3
              : 45;
          return h.response({
            'items': [
              for (int i = offset + 1; i <= total && i <= offset + limit; i++)
                if (ids == null || ids.contains('$i'))
                  {
                    ...product(i),
                    if (picker && (i == 2 || conflict && i == 1))
                      'flash_sale_conflict': {'name': 'Weekend offer'},
                  },
            ],
            'total': total,
            'published_count': 8,
          });
        }
        if (p.contains('$publications/')) {
          return h.response(product(int.parse(p.split('/').last)));
        }
        if (p.endsWith(promotions)) {
          return h.response({
            'items': [promotion(1), promotion(2)],
            'total': 2,
            'timezone': 'Asia/Yangon',
          });
        }
        if (p.contains('$promotions/')) {
          return h.response({
            'promotion': promotion(int.parse(p.split('/').last)),
            'timezone': 'Asia/Yangon',
          });
        }
        return h.response({'unread_count': 0, 'action_required_count': 0});
      },
    );
    if (actions != null) {
      app.metadata['action_permissions'] = actions;
    }
    return app;
  }
}

Future<void> enter(WidgetTester t, String key, String text) async {
  final field = find.byKey(ValueKey(key));
  await Scrollable.ensureVisible(t.element(field), alignment: .4);
  await t.enterText(field, text);
  await t.pumpAndSettle();
}

void main() {
  useUiFonts();
  for (final entry in {
    'contacts': 'Platform',
    'promotions': 'Promotion',
    'catalog': 'Online price',
  }.entries) {
    testWidgets(
      'Wide shop ${entry.key} table returns to cards without refetching',
      (t) async {
        final api = ShopApi();
        await api.app().launch(
          t,
          initialPath: '/shop/${entry.key}',
          width: 1240,
        );
        expect(find.text(entry.value), findsOneWidget);
        await capture(t, '${entry.key}-wide');
        final count = api.reads.length;
        t.view.physicalSize = const Size(393, 850);
        await t.pumpAndSettle();
        expect(find.text(entry.value), findsNothing);
        expect(api.reads.length, count);
      },
    );
  }
  testWidgets(
    'Catalog loads further pages, keeps query, selection and scroll through editor Back and saves online units',
    (t) async {
      final api = ShopApi();
      await api.app().launch(t, initialPath: '/shop/catalog');
      await capture(t, 'catalog');
      await search(t, 'Rice');
      await tap(t, find.bySemanticsLabel('Select Premium Jasmine Rice'));
      final origin = t.element(find.byType(ShopCatalogPage));
      final target = find.text('Product 23');
      await t.scrollUntilVisible(
        target,
        360,
        scrollable: find
            .descendant(
              of: find.byType(MkSearchList).last,
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await t.pumpAndSettle();
      await tap(t, target);
      await capture(t, 'publication');
      expect(path(t), '/shop/catalog/23/edit');
      final count = api.reads.length;
      await back(t);
      expect(api.reads, hasLength(count));
      expect(t.element(find.byType(ShopCatalogPage)), same(origin));
      expect(target.hitTestable(), findsOneWidget);
      expect(find.text('Rice', skipOffstage: false), findsOneWidget);
      expect(find.text('1 selected products'), findsOneWidget);
      final top = t.getTopLeft(target);
      await t.tap(target);
      await t.pumpAndSettle();
      await button(t, 'Cancel');
      expect(t.getTopLeft(target), top);
      await tap(t, target);
      await tap(t, find.byKey(const ValueKey('unit')));
      await tap(t, find.text('box').last);
      await enter(t, 'description', 'Ready to order');
      await tap(t, find.text('Publish online'));
      await button(t, 'Save publication');
      expect(api.writes.single.body, {
        'unit': 'purchase',
        'description': 'Ready to order',
        'published': true,
      });
      expect(path(t), '/shop/catalog');
      expect(target, findsOneWidget);
    },
  );
  testWidgets(
    'Filtered and selected publication actions have distinct scopes and can be cancelled and retried',
    (t) async {
      final api = ShopApi();
      await api.app().launch(t, initialPath: '/shop/catalog');
      await tap(t, find.byType(MkFilterButton));
      await tap(t, find.text('Groceries'));
      await tap(t, find.text('Healthy stock'));
      await button(t, 'Apply');
      await button(t, 'Publish all filtered');
      await capture(t, 'catalog-confirm');
      await button(t, 'Cancel');
      expect(api.writes, isEmpty);
      await button(t, 'Unpublish all filtered');
      api.fail = true;
      await button(t, 'Unpublish all');
      expect(find.text('Save failed'), findsOneWidget);
      api.fail = false;
      await button(t, 'Unpublish all');
      expect(api.writes.last.query['category'], 'Groceries');
      expect(api.writes.last.query['stock_status'], 'in_stock');
      expect(api.writes.last.body, {'published': false});
      await tap(t, find.text('Select loaded products'));
      await tap(t, find.text('Clear selection'));
      await tap(t, find.bySemanticsLabel('Select Premium Jasmine Rice'));
      await tap(t, find.byType(MkFilterButton));
      await button(t, 'Reset');
      await button(t, 'Publish selected');
      await button(t, 'Publish selected');
      expect(api.writes.last.body, {
        'published': true,
        'product_ids': [1],
      });
      expect(api.writes.last.query, isEmpty);
      await search(t, 'none');
      await button(t, 'Clear search and filters');
      expect(find.text('Premium Jasmine Rice'), findsOneWidget);
    },
  );
  testWidgets(
    'Public contacts validate by platform, create, edit and delete with confirmation',
    (t) async {
      final api = ShopApi();
      await api.app().launch(t, initialPath: '/shop/contacts');
      await capture(t, 'public-contacts');
      await tap(t, find.byTooltip('Add contact'));
      await capture(t, 'public-contact-new');
      await enter(t, 'value', 'wrong');
      await button(t, 'Save contact');
      expect(api.writes, isEmpty);
      await tap(t, find.byKey(const ValueKey('platform')));
      await tap(t, find.text('Email').last);
      expect(find.text('wrong'), findsNothing);
      await enter(t, 'label', ' Enquiries ');
      await enter(t, 'value', 'team@example.org');
      await button(t, 'Save contact');
      expect(api.writes.single.body, {
        'platform': 'email',
        'value': 'team@example.org',
        'label': 'Enquiries',
      });
      await tap(t, find.byTooltip('Edit Main shop'));
      await enter(t, 'label', 'Store');
      await button(t, 'Save contact');
      expect(api.writes.last.method, 'PUT');
      await tap(t, find.byTooltip('Delete Store'));
      await button(t, 'Cancel');
      expect(api.writes, hasLength(2));
      await tap(t, find.byTooltip('Delete Store'));
      await button(t, 'Delete');
      expect(api.writes.last.method, 'DELETE');
      expect(find.text('Store'), findsNothing);
    },
  );
  testWidgets(
    'Promotion filters, menu, edit and delete respect current selection',
    (t) async {
      final api = ShopApi();
      await api.app().launch(t, initialPath: '/shop/promotions');
      await tap(t, find.byType(MkFilterButton));
      await tap(t, find.text('Coupon'));
      await tap(t, find.text('Active'));
      await tap(t, find.text('Last 7 days'));
      await button(t, 'Apply');
      final filters = api.reads
          .lastWhere((u) => u.path.endsWith(promotions))
          .queryParameters;
      expect(filters['type'], 'coupon', reason: api.reads.toString());
      expect(filters['date_from'], isNotEmpty);
      await tap(t, find.byType(MkFilterButton));
      await button(t, 'Reset');
      await tap(t, find.byType(Checkbox).first);
      await capture(t, 'promotions');
      await tap(t, find.byTooltip('Actions for Welcome offer'));
      await tap(t, find.text('Edit Welcome offer'));
      await capture(t, 'coupon-edit');
      await enter(t, 'name', 'Test');
      api.fail = true;
      await button(t, 'Save changes');
      expect(find.text('Test'), findsOneWidget);
      api.fail = false;
      await button(t, 'Save changes');
      expect(api.writes.last.body['starts_at'], '2026-10-15T00:00');
      expect(api.writes.last.method, 'PUT');
      await tap(t, find.text('Select loaded promotions'));
      await tap(t, find.byTooltip('Delete selected (2)'));
      await button(t, 'Delete');
      expect(api.writes.last.body['ids'], [1, 2]);
      await tap(t, find.byTooltip('Actions for WEEKEND'));
      await tap(t, find.text('Edit WEEKEND'));
      expect(
        t
            .widget<MkButton>(find.widgetWithText(MkButton, 'Change product'))
            .onPressed,
        isNull,
      );
      await back(t);
      await tap(t, find.byTooltip('Actions for WEEKEND'));
      await tap(t, find.text('Delete WEEKEND'));
      await button(t, 'Cancel');
    },
  );
  testWidgets(
    'New coupon validates, uppercases code and sends optional limits',
    (t) async {
      final api = ShopApi();
      await api.app().launch(t, initialPath: '/shop/promotions');
      await tap(t, find.byTooltip('Add promotion'));
      await tap(t, find.text('New coupon'));
      await button(t, 'Save coupon');
      expect(api.writes, isEmpty);
      await enter(t, 'name', 'Welcome offer');
      await enter(t, 'code', 'welcome10');
      await capture(t, 'coupon');
      await enter(t, 'discount_value', '100');
      await button(t, 'Save coupon');
      expect(api.writes, isEmpty);
      await tap(t, find.text('Fixed amount'));
      await enter(t, 'usage_limit', '500');
      await button(t, 'Save coupon');
      expect(api.writes.single.body['code'], 'WELCOME10');
      expect(api.writes.single.body['discount_type'], 'fixed');
      expect(api.writes.single.body['usage_limit'], 500);
    },
  );
  testWidgets(
    'Flash sale picker rechecks product eligibility and sends individual discounts',
    (t) async {
      final api = ShopApi();
      await api.app().launch(t, initialPath: '/shop/promotions');
      await tap(t, find.byTooltip('Add promotion'));
      await tap(t, find.text('New flash sale'));
      await enter(t, 'name', 'Weekend');
      await tap(t, find.byTooltip('Default product discount'));
      await t.enterText(find.byType(EditableText).last, '15');
      await button(t, 'Done');
      await button(t, 'Save flash sale');
      expect(api.writes, isEmpty);
      await button(t, 'Choose products');
      await capture(t, 'promotion-picker');
      await button(t, 'Select all filtered products');
      await button(t, 'Clear all');
      await button(t, 'Select all filtered products');
      api.conflict = true;
      await button(t, 'Add 2 products');
      expect(
        find.text('Unavailable products were removed from this selection.'),
        findsOneWidget,
      );
      await button(t, 'Add 1 product');
      await capture(t, 'flash-sale');
      await enter(t, '3.quantity_limit', '2.75');
      await button(t, 'Save flash sale');
      final items = api.writes.single.body['items'] as List;
      expect(items.single, {
        'product_id': 3,
        'discount_type': 'percentage',
        'discount_value': 15,
        'quantity_limit': 2.75,
      });
    },
  );
  for (final section in ['catalog', 'promotions', 'contacts']) {
    testWidgets(
      'View-only $section works without Orders access and rejects edits',
      (t) async {
        final api = ShopApi();
        final app = api.app(
          actions: [
            'publications.view',
            'promotions.view',
            'shop_contacts.view',
          ],
        );
        await app.launch(t, initialPath: '/shop/$section/1/edit');
        expect(
          find.text('This action is unavailable for your account.'),
          findsOneWidget,
        );
        await back(t);
        expect(find.byType(ShopCatalogPage), findsOneWidget);
        expect(find.byType(FloatingActionButton), findsNothing);
        expect(find.byType(Checkbox), findsNothing);
        expect(api.writes, isEmpty);
        expect(api.reads.where((u) => u.path.endsWith('/1')), isEmpty);
      },
    );
    testWidgets('Narrow dark Myanmar $section', (t) async {
      await ShopApi()
          .app(lang: 'my')
          .launch(
            t,
            initialPath: '/shop/$section',
            width: 320,
            scale: 1.3,
            dark: true,
          );
      await capture(t, '$section-my');
      expect(t.takeException(), isNull);
    });
  }
  for (final route in [
    'catalog/1/edit',
    'contacts/new',
    'promotions/new/coupon',
    'promotions/new/flash_sale',
  ]) {
    testWidgets('Scaled Myanmar form $route', (t) async {
      final api = ShopApi();
      await api
          .app(lang: 'my')
          .launch(
            t,
            initialPath: '/shop/$route',
            width: 320,
            scale: 1.3,
            dark: true,
          );
      expect(find.byType(CatalogEditor), findsOneWidget);
      await capture(t, 'form-${route.replaceAll('/', '-')}-my');
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(path(t), '/shop/${route.split('/').first}');
      expect(api.writes, isEmpty);
    });
  }
  testWidgets('The contacts list pages locally and enforces capacity', (
    t,
  ) async {
    final api = ShopApi();
    api.contacts.addAll([
      for (int i = 4; i <= 100; i++)
        {
          'id': i,
          'platform': 'phone',
          'value': '1234567',
          'label': 'Branch $i',
        },
    ]);
    await api.app().launch(t, initialPath: '/shop/contacts');
    expect(
      t
          .widget<FloatingActionButton>(find.byType(FloatingActionButton))
          .onPressed,
      isNull,
    );
    await t.scrollUntilVisible(
      find.text('Branch 32'),
      420,
      scrollable: find
          .descendant(
            of: find.byType(MkSearchList).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await t.pumpAndSettle();
    expect(
      api.reads.where((u) => u.path.endsWith(publicContacts)),
      hasLength(1),
    );
    final reads = api.reads.length;
    await tap(t, find.byTooltip('Edit Branch 32'));
    await button(t, 'Cancel');
    expect(api.reads, hasLength(reads + 1));
    expect(find.text('Branch 32'), findsOneWidget);
  });
  testWidgets(
    'PIN cancellation keeps the publication draft and retry authorizes the same scope',
    (t) async {
      Future<void> duringApproval(String label) async {
        await t.tap(find.widgetWithText(MkButton, label).last);
        await t.pump();
        await t.pump(const Duration(milliseconds: 450));
      }

      final api = ShopApi()..pin = true;
      await api.app().launch(t, initialPath: '/shop/catalog/1/edit');
      await enter(t, 'description', 'Draft details');
      await duringApproval('Save publication');
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text('Draft details'), findsWidgets);
      expect(api.writes, hasLength(1));
      await duringApproval('Save publication');
      await t.enterText(find.byType(EditableText).last, '1234');
      await duringApproval('Authorize');
      await t.pumpAndSettle();
      expect(path(t), '/shop/catalog');
      expect(api.writes.last.body['description'], 'Draft details');
      expect(api.writes.last.body['admin_pin'], '1234');
      await button(t, 'Publish all filtered');
      await duringApproval('Publish all');
      await t.enterText(find.byType(EditableText).last, '1234');
      await duringApproval('Authorize');
      await t.pumpAndSettle();
      expect(api.writes.last.body['published'], isTrue);
      expect(find.text('Publish all filtered products'), findsNothing);
    },
  );
  testWidgets(
    'Promotion schedule rejects equal dates and preserves the draft when dismissing the picker',
    (t) async {
      final api = ShopApi();
      await api.app().launch(t, initialPath: '/shop/promotions/new/flash_sale');
      await enter(t, 'name', 'Sale');
      for (final key in ['starts_at', 'ends_at']) {
        await tap(t, find.byKey(ValueKey(key)));
        await tap(t, find.text('OK'));
      }
      await button(t, 'Choose products');
      expect(
        find.text('End time must be later than start time.'),
        findsWidgets,
      );
      await tap(t, find.byTooltip('Clear Ends at (optional)'));
      await button(t, 'Choose products');
      await button(t, 'Cancel');
      expect(find.text('Sale'), findsOneWidget);
      await button(t, 'Choose products');
      await tap(t, find.text('Premium Jasmine Rice'));
      await button(t, 'Add 1 product');
      await tap(t, find.byTooltip('Remove Premium Jasmine Rice'));
      expect(find.text('Premium Jasmine Rice'), findsNothing);
      expect(api.writes, isEmpty);
    },
  );
  test('Shop contact formats', () {
    expect(contactValidation('phone', '+95 (9) 123-456'), isNull);
    expect(contactValidation('whatsapp', '091234567'), isNotNull);
    expect(contactValidation('viber', '+9591234567'), isNull);
    expect(contactValidation('facebook', 'https://example.com/shop'), isNull);
    expect(contactValidation('telegram', 'javascript:bad'), isNotNull);
  });
}
