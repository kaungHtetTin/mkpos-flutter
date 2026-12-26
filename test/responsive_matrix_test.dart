import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mkpos_mobile/features/setup/setup_page.dart';
import 'package:mkpos_mobile/features/auth/account_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mkpos_mobile/core/ui/mk_ui.dart';
import 'package:mkpos_mobile/features/auth/auth_controller.dart';
import 'package:mkpos_mobile/features/auth/auth_screen.dart';
import 'package:mkpos_mobile/features/auth/password_reset_screen.dart';

import 'assistant_test.dart' as ai;
import 'design_system_test.dart' show host;
import 'inventory_test.dart' as inventory;
import 'purchase_test.dart' as purchase;
import 'sales_test.dart' as sales;
import 'sell_test.dart' as sell;
import 'setup_test.dart' as setup;
import 'shop_catalog_test.dart' as catalog;
import 'shop_chat_test.dart' as chat;
import 'shop_configuration_test.dart' as config;
import 'shop_customers_test.dart' as buyers;
import 'shop_insights_test.dart' as insights;
import 'shop_menu_test.dart' show capture;
import 'shop_orders_test.dart' as orders;
import 'ui_fonts.dart';
import 'workspace_navigation_test.dart' as h;

void main() {
  useUiFonts();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  final language = Platform.environment['MKPOS_MATRIX_LANGUAGE'] ?? 'en';
  Future<void> resizeFlow(WidgetTester t, String name) async {
    for (final size in const [
      Size(320, 568),
      Size(640, 360),
      Size(768, 1024),
      Size(1024, 768),
      Size(1920, 1080),
      Size(393, 852),
    ]) {
      t.view.physicalSize = size;
      await t.pumpAndSettle();
      expect(t.takeException(), isNull, reason: '$name $size');
      if (size.width == 640 || size.width == 1920) {
        await capture(t, 'flow-$name-${size.width.toInt()}');
      }
    }
  }

  for (final route in ['login', 'signup', 'forgot-password']) {
    testWidgets('Standalone authentication adapts on /$route', (t) async {
      final controller = AuthController(h.Harness().api)..setLanguage(language);
      addTearDown(controller.dispose);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetDevicePixelRatio);
      addTearDown(t.view.resetPhysicalSize);
      await t.pumpWidget(
        host(
          RepaintBoundary(
            key: const ValueKey('ui-audit-root'),
            child: route == 'forgot-password'
                ? PasswordResetScreen(auth: controller)
                : AuthScreen(auth: controller, signup: route == 'signup'),
          ),
        ),
      );
      await t.pumpAndSettle();
      await resizeFlow(t, route);
      await capture(t, 'auth-$language-$route-phone');
      final input = find.byType(EditableText).last;
      await t.ensureVisible(input);
      await t.enterText(input, 'draft@example.com');
      addTearDown(t.view.resetViewInsets);
      for (final size in [
        const Size(393, 852),
        const Size(640, 360),
        const Size(1024, 768),
      ]) {
        t.view.physicalSize = size;
        t.view.viewInsets = FakeViewPadding(
          bottom: size.height < 400 ? 150 : 280,
        );
        await t.pumpAndSettle();
        expect(
          t.widget<EditableText>(input).controller.text,
          'draft@example.com',
        );
        expect(
          t.getRect(input).bottom,
          lessThanOrEqualTo(size.height - t.view.viewInsets.bottom + 1),
          reason: '$route $size',
        );
        expect(t.takeException(), isNull);
      }
      t.view.resetViewInsets();
      await t.pumpAndSettle();
      await capture(t, 'auth-$language-$route-tablet');
    });
  }
  testWidgets('Responsive flow with a sale and product picker', (t) async {
    final f = sales.SalesFixture();
    await f.launch(t);
    await purchase.tap(t, find.byTooltip('Actions for sale INV-008'));
    await purchase.tap(t, find.text('Edit sale'));
    await resizeFlow(t, 'edit-sale');
    await purchase.button(t, 'Add product');
    await resizeFlow(t, 'product-picker');
    await purchase.tap(t, find.byTooltip('Close panel'));
    await purchase.button(t, 'Continue');
    await resizeFlow(t, 'sale-payment');
    expect(f.writes, isEmpty);
  });
  testWidgets('Responsive flow with a purchase, editor and supplier picker', (
    t,
  ) async {
    final f = purchase.Fixture();
    await f.launch(t);
    await purchase.tap(t, find.text('Farm'));
    await resizeFlow(t, 'purchase-detail');
    await purchase.button(t, 'Edit');
    await resizeFlow(t, 'edit-purchase');
    await purchase.button(t, 'Cancel');
    await purchase.tap(t, find.byTooltip('Back'));
    await purchase.tap(t, find.byTooltip('New purchase'));
    await purchase.tap(t, find.byTooltip('Choose supplier'));
    await resizeFlow(t, 'supplier-picker');
    await purchase.tap(t, find.text('Farm'));
    expect(find.text('Sample contact'), findsOneWidget);
    expect(f.writes, isEmpty);
  });
  testWidgets('Responsive flow with live cart state and checkout', (t) async {
    final c = await sell.SellFixture().launch(t, width: 840);
    await purchase.tap(t, find.byKey(const ValueKey('sell-product-1')));
    await sell.button(t, 'Continue to checkout');
    await resizeFlow(t, 'checkout');
    expect(c.soldUnits, 1);
  });
  testWidgets('Responsive flow with shop conversation', (t) async {
    await chat.open(t, chat.ChatApi(), language: language);
    await resizeFlow(t, 'chat');
    expect(find.text('Hello shop'), findsOneWidget);
  });
  for (final route in [
    'customers/new',
    'products/new',
    'suppliers/new',
    'expenses/new',
    'settings/account',
    'access/staff/new',
    'settings/prices/new',
    'shop/contacts/1/edit',
  ]) {
    testWidgets('Keyboard and rotation preserve the draft on /$route', (
      t,
    ) async {
      final app = route.startsWith('shop/')
          ? catalog.ShopApi().app(lang: language)
          : h.Harness(language: language);
      await app.launch(t, initialPath: '/$route', width: 1024, height: 768);
      addTearDown(t.view.resetViewInsets);
      final field = find
          .descendant(
            of: route == 'settings/account'
                ? find.byType(Scaffold).last
                : find.byKey(const ValueKey('workspace-editor')).last,
            matching: find.byType(EditableText),
          )
          .first;
      if (route == 'customers/new' ||
          route == 'suppliers/new' ||
          route == 'settings/prices/new') {
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('workspace-editor')),
            matching: find.text('New product'),
          ),
          findsNothing,
        );
      }
      await t.enterText(field, 'Draft 123');
      await t.pumpAndSettle();
      for (final (w, h, k) in [
        (1024, 768, 340),
        (640, 360, 155),
        (568, 320, 140),
        (320, 568, 260),
        (1366, 768, 0),
      ]) {
        t.view.physicalSize = Size(w.toDouble(), h.toDouble());
        t.view.viewInsets = FakeViewPadding(bottom: k.toDouble());
        await t.pumpAndSettle();
        expect(t.takeException(), isNull, reason: '$route $w');
        expect(t.widget<EditableText>(field).controller.text, 'Draft 123');
        final footer = find.byType(MkFormActions).last;
        expect(t.getBottomLeft(footer).dy, lessThanOrEqualTo(h - k + 1));
        expect(t.getTopLeft(footer).dy, greaterThanOrEqualTo(48));
        if (k > 0) {
          expect(
            t.getCenter(field).dy,
            lessThan(t.getTopLeft(footer).dy),
            reason: '$route $w',
          );
          expect(t.getCenter(field).dy, greaterThan(48), reason: '$route $w');
        }
        if (w == 640) {
          await capture(t, 'keyboard-$language-${route.replaceAll('/', '-')}');
        }
      }
    });
  }
  for (final size in [
    const Size(320, 568),
    const Size(640, 320),
    const Size(1024, 768),
    const Size(1920, 1080),
  ]) {
    testWidgets('Overlays remain usable at $size', (t) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      addTearDown(t.view.resetViewInsets);
      await t.pumpWidget(host(const Scaffold(body: Text('Home')), scale: 1.6));
      final context = t.element(find.text('Home'));
      for (final mode in MkSheetLayout.values) {
        showMkSheet<void>(
          context,
          title: 'Choose a payment method or a different account',
          layout: mode,
          child: mode == MkSheetLayout.picker
              ? ListView.builder(
                  itemCount: 50,
                  itemBuilder: (_, i) => Text('Choice $i'),
                )
              : Column(
                  children: [for (var i = 0; i < 20; i++) Text('Choice $i')],
                ),
        );
        await t.pumpAndSettle();
        final bounds = t.getRect(find.byType(BottomSheet));
        final limit = switch (mode) {
          MkSheetLayout.menu => AppLayout.fieldWidth,
          MkSheetLayout.content => AppLayout.maxSheet,
          MkSheetLayout.picker => AppLayout.tablet,
        };
        expect(
          t
              .getSize(
                find
                    .descendant(
                      of: find.byType(BottomSheet),
                      matching: find.byType(Material),
                    )
                    .first,
              )
              .width,
          lessThanOrEqualTo(limit),
        );
        expect(bounds.width, lessThanOrEqualTo(size.width));
        t.view.viewInsets = FakeViewPadding(bottom: size.height * .53);
        await t.pumpAndSettle();
        expect(find.byTooltip('Close panel').hitTestable(), findsOneWidget);
        await t.tap(find.byTooltip('Close panel'));
        await t.pumpAndSettle();
        t.view.resetViewInsets();
        await t.pumpAndSettle();
      }
      final result = showMkConfirmation(
        context,
        title: 'Discard all unsaved changes?',
        message: List.filled(
          10,
          'Review this choice before leaving.',
        ).join(' '),
      );
      await t.pumpAndSettle();
      expect(
        t
            .getSize(
              find
                  .descendant(
                    of: find.byType(AlertDialog),
                    matching: find.byType(Material),
                  )
                  .first,
            )
            .width,
        lessThanOrEqualTo(AppLayout.maxDialog),
      );
      await t.ensureVisible(find.text('Cancel'));
      await t.pumpAndSettle();
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(await result, false);
    });
  }
  for (final route in [
    'barcodes',
    'products',
    'sell',
    'purchases',
    'sales',
    'customers',
    'suppliers',
    'expenses',
    'transactions',
    'reports',
    'reports/product-sales',
    'access',
    'billing',
    'settings',
    'shop',
    'shop/orders',
    'shop/storefront',
    'shop/sales-ai',
    'sell/offline-sales',
    'assistant',
    'products/new',
    'purchases/new',
    'customers/new',
    'suppliers/new',
    'expenses/new',
    'settings/language',
    'settings/printer',
    'settings/prices',
    'settings/prices/new',
    'settings/receipt',
    'settings/barcode',
    'settings/security',
    'settings/data',
    'settings/payments',
    'settings/timezone',
    'settings/about',
    'access/roles/new',
    'access/staff/new',
    'sell/customer/new',
    'shop/delivery',
    'shop/customers',
    'shop/promotions',
    'shop/catalog',
    'shop/reviews',
    'shop/report',
    'shop/reviews/1/edit',
    'shop/orders/1',
    'shop/orders/1/action/confirm',
    'shop/contacts',
    'shop/contacts/1/edit',
    'shop/promotions/1/edit',
    'shop/catalog/1/edit',
    'shop/cover',
    'shop/logo',
    'shop/location',
    'shop/fulfillment',
    'shop/methods',
    'shop/sales-ai/telegram',
    'shop/sales-ai/topups',
    'settings/account',
    'settings/shop',
    'settings/appearance',
    'settings/data/reset',
    'settings/data/restore',
    'reports/overview',
    'products/import',
    'products/1',
    'products/1/edit',
    'products/1/stock',
    'shop/customers/account%3A1',
    'shop/contacts/new',
    'shop/promotions/new/coupon',
    'shop/promotions/new/flash_sale',
    'shop/methods/new',
    'shop/delivery/new',
    'shop/sales-ai/configure',
    'shop/sales-ai/wallet',
    'shop/sales-ai/topups/4',
    'shop/sales-ai/telegram/groups/new',
    'shop/orders/1/action/accepted',
    'shop/customers/account%3A1/action/block',
    'shop/customers/account%3A1/action/credit',
    'products/barcodes/1',
    'purchases/supplier/new',
    'account',
    'setup',
    'shop/setup',
  ]) {
    testWidgets('Responsive layout on /$route', (t) async {
      final app = switch (route.split('/').take(2).join('/')) {
        'setup' || 'shop/setup' => h.Harness(
          language: language,
          setupHandler: (r) async =>
              h.response(switch (r.url.path.split('/').last) {
                'business-setup' => {
                  ...setup.business(),
                  if (route == 'setup')
                    'progress': {'status': 'pending', 'step': 1},
                },
                'owner-location' => {
                  'submitted': true,
                  'setup': {'status': 'pending', 'step': 1},
                },
                _ => setup.settings(),
              }),
        ),
        'assistant' => ai.Fixture(language: language).app,
        'shop/catalog' ||
        'shop/promotions' ||
        'shop/contacts' => catalog.ShopApi().app(lang: language),
        'shop/reviews' ||
        'shop/report' => insights.Api().app(language: language),
        'shop/orders' => orders.OrdersApi().app(),
        'shop/customers' => buyers.Api().harness(language: language),
        'shop/storefront' ||
        'shop/sales-ai' ||
        'shop/methods' ||
        'shop/fulfillment' ||
        'shop/logo' ||
        'shop/cover' ||
        'shop/location' ||
        'shop/delivery' => config.Fixture().app(my: language == 'my'),
        'products' ||
        'products/1' ||
        'products/new' ||
        'products/import' ||
        'barcodes' => inventory.InventoryFixture(count: 6).harness,
        _ => h.Harness(
          language: language,
          sellHandler: route == 'access/roles/new'
              ? (request) async => h.response({
                  'items': [],
                  'modules': [
                    {'id': 'products', 'label': 'Products'},
                    {'id': 'sales', 'label': 'Sales'},
                  ],
                })
              : null,
        ),
      };
      app.metadata['language'] = language;
      await app.launch(
        t,
        initialPath: switch (route) {
          'setup' => '/sell',
          'shop/setup' => '/shop',
          _ => '/$route',
        },
        width: 393,
      );

      for (final (width, height, scale) in [
        (320, 568, 1.3),
        (360, 720, 2.0),
        (599, 400, 1.0),
        (1023, 540, 1.3),
        (568, 320, 1.0),
        (600, 800, 1.0),
        (640, 360, 1.0),
        (768, 1024, 1.0),
        (840, 500, 1.0),
        (1024, 768, 1.0),
        (1366, 768, 1.0),
        (1920, 1080, 1.0),
        (393, 852, 1.0),
      ]) {
        t.view.physicalSize = Size(width.toDouble(), height.toDouble());
        t.platformDispatcher.textScaleFactorTestValue = scale;
        await t.pumpAndSettle();
        if (route == 'setup' || route == 'shop/setup') {
          expect(
            t.widget<SetupPage>(find.byType(SetupPage)).shop,
            route == 'shop/setup',
          );
        } else if (route == 'account') {
          expect(find.byType(AccountScreen), findsOneWidget);
        } else {
          expect(
            Uri.decodeComponent(h.route(t)),
            Uri.decodeComponent('/$route'),
            reason: '$width x $height',
          );
        }
        expect(t.takeException(), isNull, reason: '$route at $width x $height');
        if (width == 1366 || width == 320 || width == 640) {
          await capture(
            t,
            'audit-$language-$width-${route.replaceAll('/', '-')}',
          );
        }
      }
    });
  }
}
