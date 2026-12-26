import 'package:mkpos_mobile/features/shop/orders.dart';
import 'package:mkpos_mobile/features/shop/shop_configuration.dart';

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mkpos_mobile/features/shop/shop_menu.dart';
import 'package:mkpos_mobile/features/shop/shop_section.dart';
import 'package:mkpos_mobile/features/workspace/module_placeholder.dart';
import 'package:mkpos_mobile/features/workspace/workspace_shell.dart';

import 'workspace_navigation_test.dart' as h;
import 'ui_fonts.dart';

Finder entry(String id) => find.byKey(ValueKey('shop-$id'));
String path(WidgetTester t) =>
    t.widget<WorkspaceShell>(find.byType(WorkspaceShell)).path;

Future<void> capture(WidgetTester t, String name) async {
  if (Platform.environment['MKPOS_UI_SCREENSHOTS'] != '1') return;
  final root = t.renderObject<RenderRepaintBoundary>(
    find.byKey(const ValueKey('ui-audit-root')),
  );
  await t.runAsync(() async {
    final image = await root.toImage();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    await File('../artifacts/flutter-device-setup/ui-review/shop-$name.png')
        .writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

void main() {
  useUiFonts();
  testWidgets(
    'Every shop entry opens the right page and Back retains its position and data',
    (t) async {
      final app = h.Harness(
        sellHandler: (request) async {
          if (request.url.path.endsWith('/chat/unread')) {
            return h.response({'unread_count': 0});
          }
          if (request.url.path.endsWith('/chat/config')) {
            return h.response({'enabled': true});
          }
          if (request.url.path.endsWith('/shop-admin/report')) {
            return h.response({
              'summary': {},
              'date_from': '2026-10-01',
              'date_to': '2026-10-07',
              'currency': 'MMK',
            });
          }
          if (request.url.path.endsWith('/shop-admin/publications') ||
              request.url.path.endsWith('/shop-admin/promotions') ||
              request.url.path.endsWith('/shop-admin/contacts') ||
              request.url.path.endsWith('/shop-admin/reviews') ||
              request.url.path.endsWith('/shop-admin/chat') ||
              request.url.path.endsWith('/shop-admin/orders') ||
              request.url.path.endsWith('/shop-admin/customers')) {
            return h.response({'items': [], 'total': 0});
          }
          if ([
            'settings',
            'sales-ai',
            'delivery-zones',
            'payment-methods',
            'owner-location',
          ].contains(request.url.pathSegments.last)) {
            return h.response({'items': [], 'settings': {}, 'wallet': {}});
          }
          expect(request.url.path, endsWith('/shop-admin/order-notifications'));
          return h.response({'action_required_count': 108});
        },
      );
      await app.launch(t, initialPath: '/shop');
      final source = t.element(find.byType(ShopMenuPage));
      expect(find.text('99+'), findsOneWidget);
      expect(find.text('Evergreen Market'), findsOneWidget);
      expect(ShopSection.values, hasLength(16));
      await capture(t, 'menu');
      final targets = [
        'identity',
        for (final section in ShopSection.values) section.id,
      ];
      for (final (i, id) in targets.indexed) {
        final target = entry(id);
        await Scrollable.ensureVisible(t.element(target), alignment: .5);
        await t.pumpAndSettle();
        final offset = t.getTopLeft(target);
        if (id == 'location') await capture(t, 'configuration');
        await t.tap(target);
        await t.pumpAndSettle();
        final expected = id == 'identity' ? 'storefront' : id;
        expect(path(t), '/shop/$expected');
        if (id == 'orders') {
          expect(find.byType(ShopOrdersPage), findsOneWidget);
        } else if (id == 'customers') {
          expect(find.byType(ShopCustomersPage), findsOneWidget);
        } else if (id == 'reviews') {
          expect(find.byType(ShopReviewsPage), findsOneWidget);
        } else if (id == 'report') {
          expect(find.byType(ShopReportPage), findsOneWidget);
        } else if (['catalog', 'promotions', 'contacts'].contains(id)) {
          expect(find.byType(ShopCatalogPage), findsOneWidget);
        } else if (id == 'chat') {
          expect(find.byType(ShopChatInbox), findsOneWidget);
        } else {
          expect(
            t
                .widget<ShopConfigurationPage>(
                  find.byType(ShopConfigurationPage),
                )
                .section
                .id,
            expected,
          );
        }
        final reads = app.businessRequests.length;
        if (i.isEven) {
          await t.tap(
            find.byTooltip(id == 'chat' ? 'Back to workspace' : 'Back'),
          );
        } else {
          await t.binding.handlePopRoute();
        }
        await t.pumpAndSettle();
        expect(path(t), '/shop');
        expect(t.element(find.byType(ShopMenuPage)), same(source));
        expect(t.getTopLeft(target), offset, reason: id);
        expect(app.businessRequests, hasLength(reads));
        expect(app.requests, hasLength(2));
      }
      await h.openDrawer(t);
      expect(h.scaffold(t).isDrawerOpen, isTrue);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(h.scaffold(t).isDrawerOpen, isFalse);
      expect(t.element(find.byType(ShopMenuPage)), same(source));
    },
  );
  testWidgets(
    'Staff only see authorized actions, without owner shortcuts or order calls',
    (t) async {
      final app = h.Harness(
        role: 'staff',
        permissions: ['shop', 'ecommerce_settings', 'ecommerce_catalog'],
      );
      app.metadata['action_permissions'] = [
        'promotions.view',
        'shop_contacts.view',
        'delivery_zones.view',
      ];
      await app.launch(t, initialPath: '/shop');
      for (final section in ShopSection.values) {
        final visible = {
          'promotions',
          'contacts',
          'delivery',
        }.contains(section.id);
        expect(entry(section.id), visible ? findsOneWidget : findsNothing);
        expect(
          t
              .widget<ShopMenuPage>(find.byType(ShopMenuPage))
              .workspace
              .allowed(section.path),
          visible,
        );
      }
      expect(t.widget<InkWell>(entry('identity')).onTap, isNull);
      expect(find.text('Operations'), findsNothing);
      expect(app.businessRequests, isEmpty);
    },
  );
  testWidgets('Legacy staff grants, permission refresh and empty shop state', (
    t,
  ) async {
    final app = h.Harness(
      role: 'staff',
      permissions: ['shop', 'ecommerce_catalog', 'ecommerce_settings'],
    );
    await app.launch(t, initialPath: '/shop');
    expect(entry('catalog'), findsOneWidget);
    expect(entry('cover'), findsOneWidget);
    expect(t.widget<InkWell>(entry('identity')).onTap, isNotNull);
    app.metadata['permissions'] = ['shop'];
    await t.drag(
      find.byType(SingleChildScrollView).first,
      const Offset(0, 390),
    );
    await t.pumpAndSettle();
    expect(
      find.text('This shop page is unavailable for your account.'),
      findsOneWidget,
    );
    expect(entry('catalog'), findsNothing);
  });
  testWidgets(
    'An expired subscription keeps operations and owner shortcuts only',
    (t) async {
      final app = h.Harness(valid: false);
      await app.launch(t, initialPath: '/shop');
      for (final s in ShopSection.values) {
        expect(
          entry(s.id),
          s.group == ShopGroup.operations || s.permission == 'owner'
              ? findsOneWidget
              : findsNothing,
        );
      }
      expect(t.widget<InkWell>(entry('identity')).onTap, isNull);
    },
  );
  testWidgets('Staff cannot deep link into owner pages', (t) async {
    final app = h.Harness(
      role: 'staff',
      permissions: ['shop', 'ecommerce_orders'],
    );
    await app.launch(t, initialPath: '/shop/sales-ai');
    expect(path(t), isNot('/shop/sales-ai'));
    expect(find.byType(ModulePlaceholder), findsNothing);
  });
  testWidgets(
    'Burmese text wraps in a narrow dark menu and order count refreshes',
    (t) async {
      var count = 3;
      final app = h.Harness(
        language: 'my',
        sellHandler: (r) async => h.response({'action_required_count': count}),
      );
      await app.launch(
        t,
        initialPath: '/shop',
        width: 320,
        scale: 1.6,
        dark: true,
      );
      expect(find.text('အော်ဒါများ'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
      await capture(t, 'myanmar');
      count = 0;
      await t.drag(
        find.byType(SingleChildScrollView).first,
        const Offset(0, 395),
      );
      await t.pumpAndSettle();
      expect(find.text('3'), findsNothing);
      for (final endpoint in ['order-notifications', 'owner-location']) {
        expect(
          app.businessRequests.where((r) => r.url.path.endsWith(endpoint)),
          hasLength(2),
        );
      }
      expect(t.takeException(), isNull);
    },
  );
}
