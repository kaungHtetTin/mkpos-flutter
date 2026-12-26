import 'package:mkpos_mobile/core/ui/mk_icons.dart';

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mkpos_mobile/features/setup/setup_check.dart';
import 'package:mkpos_mobile/features/setup/setup_page.dart';
import 'package:mkpos_mobile/features/shop/shop_configuration.dart';

import 'purchase_test.dart' show tap, button;
import 'workspace_navigation_test.dart' as h;
import 'ui_fonts.dart';
import 'shop_menu_test.dart' show capture;

Map<String, dynamic> business() => {
  'basics': {'name': 'Demo', 'currency': 'Ks', 'timezone': 'Asia/Yangon'},
  'can_products': true,
  'payment_methods': ['Cash'],
  'product_count': 0,
};
Map<String, dynamic> settings() => {
  'display_name': 'Demo',
  'slug': 'demo',
  'price_type': 'Retail',
  'delivery_zones': [
    {'id': 'a', 'fee': 100, 'name': 'A'},
  ],
  'payment_methods': [
    {
      'id': 'cash',
      'type': 'cash',
      'name': 'Cash on delivery',
      'is_active': true,
    },
  ],
  'storefront_enabled': false,
  'accepting_orders': false,
  'marketplace_enabled': false,
};
void main() {
  useUiFonts();
  testWidgets('Staff never query owner setup', (t) async {
    int calls = 0;
    final app = h.Harness(
      role: 'staff',
      permissions: ['sell'],
      setupHandler: (r) async {
        calls++;
        return h.response({});
      },
    );
    await app.launch(t, initialPath: '/sell');
    expect(find.byType(SetupPage), findsNothing);
    expect(calls, 0);
  });
  testWidgets(
    'A missing payment reopens a completed business at Payments in Myanmar',
    (t) async {
      final data = business()
        ..['payment_methods'] = []
        ..['progress'] = {'status': 'complete', 'step': 4};
      final app = h.Harness(
        language: 'my',
        setupHandler: (r) async => h.response(data),
      );
      await app.launch(t, initialPath: '/sell', width: 320, scale: 1.6);
      await capture(t, 'setup-my');
      expect(find.byKey(const ValueKey('setup-other')), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('setup-name')), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
  test(
    'Missing essentials override completion, optional choices stay optional',
    () {
      final d = business()..['progress'] = {'status': 'complete', 'step': 4};
      expect(businessStep(d), isNull);
      expect(businessStep({...d, 'payment_methods': []}), 2);
      expect(businessStep({...d, 'basics': {}}), 1);
      final loc = {
        'submitted': true,
        'setup': {'status': 'complete'},
      };
      expect(shopStep(loc, settings()), isNull);
      expect(shopStep(loc, settings()..['slug'] = ''), 1);
      expect(shopStep(loc, settings()..['payment_methods'] = []), 2);
      expect(shopStep({'submitted': false}, null), 0);
      for (final (i, n) in shopStages.indexed) {
        expect(
          shopStep({
            'submitted': true,
            'setup': {'status': 'pending', 'step': n},
          }, settings()),
          i + 1,
        );
      }
    },
  );
  testWidgets(
    'Owner can defer, resume, save and retry completion without duplicate products',
    (t) async {
      final d = business()..['progress'] = {'status': 'pending', 'step': 1};
      int creates = 0, finishes = 0;
      final app = h.Harness(
        setupHandler: (r) async {
          if (r.method == 'POST') {
            creates++;
            d['product_count'] = 1;
          } else if (r.method == 'PUT') {
            final action = jsonDecode(r.body)['action'];
            if (action == 'finish' && ++finishes == 1) {
              return h.response({'message': 'Please retry'}, 422);
            }
            d['progress'] = {
              'status': action == 'finish' ? 'complete' : 'pending',
              'step': action == 'basics'
                  ? 2
                  : action == 'payments'
                  ? 3
                  : 4,
            };
          }
          return h.response(d);
        },
      );
      await app.launch(t, initialPath: '/sell', width: 320, scale: 1.15);
      expect(find.byType(SetupPage), findsOneWidget);
      await capture(t, 'setup-business');
      await button(t, 'Finish later');
      await tap(t, find.text('Resume setup'));
      await button(t, 'Save & continue');
      await button(t, 'Save & continue');
      for (final k in ['product', 'price']) {
        await t.enterText(
          find.descendant(
            of: find.byKey(ValueKey('setup-$k')),
            matching: find.byType(EditableText),
          ),
          k == 'price' ? '100' : 'Tea',
        );
      }
      await button(t, 'Finish setup');
      expect(creates, 1);
      await button(t, 'Finish setup');
      expect(creates, 1);
      await button(t, 'Back to workspace');
      expect(find.byType(SetupPage), findsNothing);
      expect(find.text('Resume setup'), findsNothing);
    },
  );
  testWidgets('My Shop requests location only after an explicit tap', (
    t,
  ) async {
    final app = h.Harness(
      setupHandler: (r) async {
        expect(r.method, 'GET');
        return h.response(
          r.url.path.endsWith('/business-setup')
              ? business()
              : {'submitted': false},
        );
      },
    );
    await app.launch(t, initialPath: '/shop');
    expect(find.byType(ShopConfigurationPage), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.byType(SetupPage), findsNothing);
    expect(find.text('Set your shop location'), findsWidgets);
  });
  testWidgets(
    'Shop wizard preserves delivery, AI and product unit, saves v2 stages',
    (t) async {
      final shop = settings();
      final steps = <int>[];
      bool published = false;
      final app = h.Harness(
        setupHandler: (r) async {
          final path = r.url.path;
          final b = r.method == 'GET' ? {} : jsonDecode(r.body);
          if (path.endsWith('/business-setup')) return h.response(business());
          if (path.endsWith('/owner-location')) {
            return h.response({
              'submitted': true,
              'setup': {
                'status': steps.length == 5 ? 'complete' : 'pending',
                'step': steps.lastOrNull ?? 1,
              },
            });
          }
          if (path.endsWith('/settings')) {
            if (r.method == 'PUT') {
              expect(b['delivery_zones'], settings()['delivery_zones']);
              shop.addAll(b);
            }
            return h.response(shop);
          }
          if (path.endsWith('/setup')) {
            expect(b['version'], 2);
            steps.add(b['step']);
            return h.response({'setup': b});
          }
          if (path.endsWith('/publications')) {
            return h.response({
              'items': [
                {
                  'id': 7,
                  'name': 'Tea',
                  'unit': 'purchase',
                  'published': published,
                },
              ],
              'total': 1,
            });
          }
          if (path.endsWith('/publications/bulk')) {
            expect(r.url.queryParameters['q'], 'Tea');
            published = b['published'];
            return h.response({});
          }
          if (path.endsWith('/publications/7')) {
            expect(b['unit'], 'purchase');
            published = b['published'];
            return h.response({});
          }
          if (path.endsWith('/sales-ai')) {
            if (r.method == 'PUT') expect(b['instructions'], 'Leave intact');
            return h.response({
              'settings': {
                'name': 'Assistant',
                'enabled': false,
                'instructions': 'Leave intact',
                'version': 1,
              },
            });
          }
          throw StateError(path);
        },
      );
      await app.launch(t, initialPath: '/shop');
      await button(t, 'Save & continue');
      await button(t, 'Save & continue');
      await tap(t, find.byIcon(MkIcons.close).first);
      await tap(t, find.text('Resume setup'));
      await tap(t, find.text('Tea'));
      expect(published, isTrue);
      await capture(t, 'setup-catalog');
      await t.enterText(find.byType(EditableText).first, 'Tea');
      await t.pump(const Duration(milliseconds: 400));
      await t.pumpAndSettle();
      await tap(t, find.text('Unpublish all'));
      expect(published, isFalse);
      await tap(t, find.text('Publish all'));
      expect(published, isTrue);
      await button(t, 'Continue');
      await button(t, 'Save & continue');
      await capture(t, 'setup-review');
      await button(t, 'Save shop setup');
      expect(steps, [4, 5, 6, 7, 7]);
      await button(t, 'Back to workspace');
      expect(find.byType(SetupPage), findsNothing);
    },
  );
}
