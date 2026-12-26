import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mkpos_mobile/core/ui/mk_ui.dart';
import 'package:mkpos_mobile/features/shop/shop_configuration.dart';

import 'workspace_navigation_test.dart' as h;
import 'shop_menu_test.dart' show capture, path;
import 'purchase_test.dart' show tap, button;
import 'ui_fonts.dart';

typedef Row = Map<String, dynamic>;

class Fixture {
  final writes = <String>[], reads = <String>[];
  final payloads = <Row>[];
  bool fail = false, withImage = false;
  final zone = {'id': 'old-zone', 'name': 'Downtown', 'fee': 0};
  final method = {
    'id': 'cash',
    'name': 'At pickup',
    'type': 'cash',
    'is_active': true,
  };
  final wallet = {'available': '462.1542', 'reserved': 0};
  final settings = {
    'version': 1,
    'enabled': false,
    'name': 'May',
    'instructions': 'Be helpful',
    'soul': 'Friendly',
    'tool_permissions': ['search_products'],
    'sales_policies': [],
  };
  final bot = {
    'version': 1,
    'enabled': true,
    'groups_enabled': true,
    'token_configured': true,
    'daily_limit': 200,
    'per_user_limit': 50,
  };
  final group = {
    'id': 7,
    'title': 'Shop team',
    'chat_id': -12345,
    'status': 'approved',
    'version': 1,
    'daily_limit': 100,
    'per_user_limit': 30,
    'reply_mentions': true,
    'reply_to_bot': true,
  };
  final topup = {
    'id': 4,
    'version': 2,
    'amount': '12000',
    'status': 'pending',
    'payment_account': {'bank': 'KBZ', 'account_no': '1234'},
  };
  h.Harness app({bool staff = false, bool my = false}) {
    final a = h.Harness(
      language: my ? 'my' : 'en',
      role: staff ? 'staff' : 'owner',
      permissions: staff ? ['shop', 'ecommerce_settings'] : [],
      sellHandler: (r) async {
        final p = r.url.path.split('/shop-admin/').last;
        if (r.method != 'GET') {
          final b = r.body.isEmpty
              ? <String, dynamic>{}
              : jsonDecode(r.body) as Row;
          writes.add('${r.method} $p');
          payloads.add(b);
          if (fail) {
            return h.response({
              'message': 'Please review the form.',
              'errors': {
                'name': ['Name unavailable.'],
              },
            }, 422);
          }
          if (p == 'sales-ai') {
            return h.response({
              'settings': {...b, 'version': 2},
              'wallet': wallet,
            });
          }
          if (p == 'sales-ai/telegram') {
            return h.response({
              'settings': {...bot, ...b, 'version': 2},
            });
          }
          if (p.endsWith('/test')) {
            return h.response({
              'connection': {
                'bot_username': 'DemoBot',
                'can_join_groups': true,
              },
            });
          }
          if (p.endsWith('/register')) {
            return h.response({
              'settings': {...bot, 'registered_at': 'today'},
            });
          }
          if (p.contains('/groups')) {
            return h.response({
              'group': {...group, ...b},
            });
          }
          if (p.endsWith('/cancel')) {
            return h.response({
              'request': {...topup, 'status': 'cancelled'},
            });
          }
          return h.response({
            ...b,
            'id': p.contains('/') ? p.split('/').last : 'second',
          });
        }
        reads.add(p);
        if (p == 'delivery-zones') {
          return h.response({
            'items': [zone],
          });
        }
        if (p == 'payment-methods') {
          return h.response({
            'items': [method],
          });
        }
        if (p == 'owner-location') {
          return h.response({
            'submitted': true,
            'location': {'latitude': 16.7, 'longitude': 96.2},
          });
        }
        if (p == 'settings') {
          return h.response({
            if (withImage) 'cover_data_url': 'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
            'display_name': 'My deli',
            'currency': 'MMK',
            'phone': '123',
            'slug': 'my-deli',
            'price_type': 'Retail',
            'price_types': ['Retail', 'Wholesale'],
            'address': 'Yangon',
            'opening_hours': [],
            'delivery_zones': [zone],
            'payment_methods': [method],
            'pickup_address': 'Pickup desk',
            'pickup_hours': '09:00',
            'pickup_instructions': 'Use entrance',
            'storefront_enabled': true,
            'accepting_orders': false,
            'marketplace_enabled': false,
            'announcement': reads.where((v) => v == 'settings').length > 1
                ? 'Other change'
                : 'Old',
            'description': 'Welcome',
            'timezone': 'Asia/Yangon',
          });
        }
        if (p == 'sales-ai') {
          return h.response({
            'wallet': wallet,
            'settings': settings,
            'tools': [
              {'name': 'search_products', 'description': 'Find products'},
            ],
          });
        }
        if (p == 'sales-ai/telegram') return h.response({'settings': bot});
        if (p.endsWith('/groups')) {
          return h.response({
            'items': r.url.queryParameters['q'] == 'none' ? [] : [group],
            'total': 1,
          });
        }
        if (p.endsWith('/groups/7')) return h.response({'group': group});
        if (p.endsWith('/topups')) {
          return h.response({
            'items': [topup],
            'payment_methods': [
              {
                'id': 4,
                'bank': 'KBZ',
                'account_name': 'Demo',
                'account_no': '1234',
              },
            ],
          });
        }
        if (p.endsWith('/topups/4')) return h.response({'request': topup});
        if (p.endsWith('/wallet')) {
          return h.response({
            'usage': {
              'daily': {
                'items': [
                  {'label': 'Jul 1', 'cost': 1},
                ],
                'total': 1,
              },
              'monthly': {'items': [], 'total': 0},
            },
            'items': [
              {
                'id': 3,
                'amount': -1,
                'description': 'Order help',
                'balance_after': 9,
              },
            ],
          });
        }
        return h.response({});
      },
    );
    if (staff) {
      a.metadata['action_permissions'] = [
        'delivery_zones.view',
        'shop_payment_methods.view',
        'shop_settings.view',
      ];
    }
    return a;
  }
}

Finder control(String name) => find.byKey(ValueKey('config-$name'));
Future<void> enter(WidgetTester t, String key, String text) async {
  final input = find.descendant(
    of: control(key),
    matching: find.byType(EditableText),
  );
  await Scrollable.ensureVisible(t.element(input));
  await t.enterText(input, text);
  await t.pumpAndSettle();
}

Future<void> back(WidgetTester t) async {
  await t.binding.handlePopRoute();
  await t.pumpAndSettle();
}

void main() {
  useUiFonts();
  testWidgets('Cover delete is staged, reversible and requires Save changes', (
    t,
  ) async {
    final f = Fixture()..withImage = true;
    await f.app().launch(t, initialPath: '/shop/cover');
    await button(t, 'Remove');
    await button(t, 'Remove');
    expect(f.writes, isEmpty);
    await button(t, 'Undo removal');
    expect(find.text('Replace'), findsOneWidget);
    await button(t, 'Remove');
    await button(t, 'Remove');
    await t.pump(const Duration(seconds: 3));
    await t.pumpAndSettle();
    expect(find.text('Undo removal'), findsNothing);
    expect(find.text('Cover will be removed'), findsOneWidget);
    expect(f.writes, isEmpty);
    await button(t, 'Save changes');
    expect(f.writes.single, 'DELETE cover');
  });
  testWidgets(
    'Telegram refresh retains draft until confirmed, webhook replacement can be cancelled',
    (t) async {
      final f = Fixture();
      await f.app().launch(t, initialPath: '/shop/sales-ai/telegram');
      await enter(t, 'daily_limit', '237');
      await tap(t, find.byTooltip('Refresh Telegram settings'));
      await button(t, 'Cancel');
      expect(find.text('237'), findsOneWidget);
      await tap(t, find.byTooltip('Refresh Telegram settings'));
      await button(t, 'Reload');
      expect(find.text('200'), findsOneWidget);
      await tap(t, find.text('Replace an existing webhook for this bot'));
      await button(t, 'Register webhook');
      await button(t, 'Cancel');
      expect(f.writes, isEmpty);
    },
  );
  testWidgets('New Telegram group uses numeric IDs and version zero', (
    t,
  ) async {
    final f = Fixture();
    await f.app().launch(t, initialPath: '/shop/sales-ai/telegram');
    await button(t, 'Add group');
    await enter(t, 'title', 'Buyers');
    await enter(t, 'chat_id', '-1001234');
    await button(t, 'Save group');
    expect(f.writes.single, 'POST sales-ai/telegram/groups');
    expect(f.payloads.single['version'], 0);
    expect(f.payloads.single['chat_id'], -1001234);
  });
  testWidgets(
    'Sales AI exposes the wallet and history without a purchase flow',
    (t) async {
      final f = Fixture();
      await f.app().launch(t, initialPath: '/shop/sales-ai');
      expect(find.text('Top up'), findsNothing);
      await tap(t, find.text('Top-up requests'));
      expect(find.byType(MkAddButton), findsNothing);
      expect(find.text('Top up'), findsNothing);
      expect(f.writes, isEmpty);
    },
  );
  testWidgets(
    'Price and pickup are read-only for staff without update access',
    (t) async {
      final f = Fixture();
      await f.app(staff: true).launch(t, initialPath: '/shop/storefront');
      expect(find.text('Save changes'), findsNothing);
      expect(t.widget<MkTextField>(control('slug')).readOnly, isTrue);
      expect(f.writes, isEmpty);
    },
  );
  testWidgets(
    'Location-required screen returns without a retry on unchanged Back',
    (t) async {
      final app = h.Harness(
        sellHandler: (r) async {
          if (r.url.path.endsWith('/shop-admin/settings')) {
            return h.response({
              'code': 'shop_location_required',
              'message': 'Location required.',
            }, 403);
          }
          return h.response({'submitted': false});
        },
      );
      await app.launch(t, initialPath: '/shop/storefront');
      await button(t, 'Set your shop location');
      expect(path(t), '/shop/location');
      expect(find.text('Allow location and save'), findsOneWidget);
      await back(t);
      expect(path(t), '/shop/storefront');
      expect(
        app.businessRequests.where(
          (r) => r.url.path.endsWith('/shop-admin/settings'),
        ),
        hasLength(1),
      );
    },
  );
  for (final id in [
    'delivery',
    'methods',
    'storefront',
    'fulfillment',
    'cover',
    'logo',
    'location',
    'sales-ai',
    'sales-ai/telegram',
    'sales-ai/wallet',
    'sales-ai/topups',

    'sales-ai/configure',
    'sales-ai/telegram/groups/new',
    'methods/new',
    'delivery/new',
  ]) {
    testWidgets('Configuration renders $id with no side effects', (t) async {
      final f = Fixture();
      await f.app().launch(t, initialPath: '/shop/$id');
      expect(path(t), '/shop/$id');
      expect(find.byType(ShopConfigurationPage), findsOneWidget);
      expect(find.text('Unable to load results'), findsNothing);
      await capture(t, "config-${id.replaceAll('/', '-')}");
      expect(f.writes, isEmpty);
    });
  }
  testWidgets(
    'Delivery create, server validation, edit, Cancel, delete and retain source',
    (t) async {
      final f = Fixture();
      await f.app().launch(t, initialPath: '/shop/delivery');
      final source = t.element(find.byType(ShopConfigurationPage));
      await tap(t, find.byTooltip('Add delivery zone'));
      await enter(t, 'name', 'Airport');
      await enter(t, 'fee', '-2');
      await button(t, 'Save delivery');
      expect(f.writes, isEmpty);
      await enter(t, 'fee', '3000');
      f.fail = true;
      await button(t, 'Save delivery');
      expect(find.text('Name unavailable.'), findsOneWidget);
      expect(find.text('Airport'), findsOneWidget);
      f.fail = false;
      await button(t, 'Save delivery');
      expect(f.payloads.last, {'name': 'Airport', 'fee': 3000});
      expect(t.element(find.byType(ShopConfigurationPage)), same(source));
      expect(find.text('Airport'), findsOneWidget);
      final menu = find.byTooltip('Actions · Downtown');
      expect(find.byTooltip('Edit delivery zone'), findsNothing);
      expect(find.byTooltip('Delete delivery zone'), findsNothing);
      await tap(t, menu);
      expect(find.text('Delete delivery zone'), findsOneWidget);
      await capture(t, 'delivery-actions');
      await tap(t, find.text('Edit delivery zone'));
      expect(path(t), '/shop/delivery/old-zone/edit');
      final before = f.reads.length;
      await button(t, 'Cancel');
      expect(f.reads.length, before);
      await tap(t, menu);
      await tap(t, find.text('Delete delivery zone'));
      await button(t, 'Cancel');
      expect(find.text('Downtown'), findsOneWidget);
      expect(f.writes.where((w) => w.startsWith('DELETE')), isEmpty);
      await tap(t, menu);
      await tap(t, find.text('Delete delivery zone'));
      await button(t, 'Delete');
      expect(find.text('Downtown'), findsNothing);
      expect(find.text('Airport'), findsOneWidget);
      expect(f.writes.last, 'DELETE delivery-zones/old-zone');
    },
  );
  testWidgets(
    'Payment method sheet, transfer account, active switch and save',
    (t) async {
      final f = Fixture();
      await f.app().launch(t, initialPath: '/shop/methods');
      await tap(t, find.byTooltip('Actions · At pickup'));
      await tap(t, find.text('Edit payment method'));
      await button(t, 'Bank transfer');
      await enter(t, 'bank', 'KBZ');
      await enter(t, 'account_no', '123456789');
      await tap(t, control('is_active'));
      await button(t, 'Save changes');
      expect(f.writes.single, 'PUT payment-methods/cash');
      expect(f.payloads.single['provider'], 'manual');
      expect(f.payloads.single['is_active'], false);
      expect(find.textContaining('6789'), findsOneWidget);
      expect(find.textContaining('123456789'), findsNothing);
    },
  );
  testWidgets('Fulfillment preview and PUT preserve the latest storefront', (
    t,
  ) async {
    final f = Fixture();
    await f.app().launch(t, initialPath: '/shop/fulfillment');
    await enter(t, 'pickup_instructions', 'Use gate B');
    expect(find.text('Use gate B'), findsNWidgets(2));
    await button(t, 'Save changes');
    expect(f.writes.single, 'PUT settings');
    expect(f.payloads.single['announcement'], 'Other change');
    expect(f.payloads.single['pickup_instructions'], 'Use gate B');
    expect(f.payloads.single.containsKey('phone'), isFalse);
  });
  testWidgets('Saving storefront returns once to the retained My Shop menu', (
    t,
  ) async {
    final f = Fixture();
    final app = f.app();
    await app.launch(t, initialPath: '/shop');
    final identity = find.byKey(const ValueKey('shop-identity'));
    final original = t.element(identity);
    await tap(t, identity);
    await tap(t, find.text('Shared business details'));
    await enter(t, 'phone', '0987654321');
    await button(t, 'Save changes');
    await t.pump(const Duration(seconds: 1));
    expect(path(t), '/shop');
    expect(find.byType(ShopConfigurationPage), findsNothing);
    expect(t.element(identity), same(original));
    expect(
      app.requests.where((r) => r.url.path.endsWith('/app-config')),
      hasLength(2),
    );
    expect(f.writes, ['PUT settings']);
    expect(f.payloads.single['phone'], '0987654321');
    // Initial menu and post-save setup checks each read location and
    // storefront settings. The editor also reads on entry and before saving.
    expect(f.reads.where((p) => p == 'owner-location'), hasLength(2));
    expect(f.reads.where((p) => p == 'settings'), hasLength(4));
  });

  testWidgets('Failed storefront save keeps the expanded profile and draft', (
    t,
  ) async {
    final f = Fixture()..fail = true;
    await f.app().launch(t, initialPath: '/shop');
    await tap(t, find.byKey(const ValueKey('shop-identity')));
    await tap(t, find.text('Shared business details'));
    await enter(t, 'phone', '0987654321');
    await button(t, 'Save changes');
    expect(path(t), '/shop/storefront');
    expect(find.text('0987654321'), findsOneWidget);
    expect(find.text('Please review the form.'), findsOneWidget);
    f.fail = false;
    await button(t, 'Save changes');
    expect(path(t), '/shop');
    expect(f.payloads.last['phone'], '0987654321');
  });

  testWidgets(
    'Shared business details retain drafts and independent expansion after scrolling',
    (t) async {
      final f = Fixture();
      await f.app().launch(t, initialPath: '/shop/storefront');
      final details = find.text('Shared business details');
      await tap(t, details);
      final tile = t.widget<ExpansionTile>(
        find.ancestor(of: details, matching: find.byType(ExpansionTile)),
      );
      expect(tile.shape, const Border());
      expect(tile.collapsedShape, const Border());
      await enter(t, 'phone', '0912345678');
      await tap(t, details);
      expect(control('phone'), findsNothing);
      await tap(t, find.text('Opening hours'));
      await tap(t, details);
      expect(find.text('0912345678'), findsOneWidget);
      expect(find.text('Set weekly hours'), findsOneWidget);
      final context = t.element(details);
      final hours = t.element(find.text('Opening hours'));
      expect(PageStorage.of(context).readState(context), isTrue);
      await tap(t, details);
      expect(PageStorage.of(context).readState(context), isFalse);
      expect(PageStorage.of(hours).readState(hours), isTrue);
      await tap(t, details);
      expect(find.text('0912345678'), findsOneWidget);
      expect(f.writes, isEmpty);
    },
  );

  testWidgets(
    'Weekly hours, temporary closure validation and preserving pickup settings',
    (t) async {
      final f = Fixture();
      await f.app().launch(t, initialPath: '/shop/storefront');
      await tap(t, find.text('Opening hours'));
      await tap(t, find.text('Set weekly hours'));
      expect(find.text('Monday'), findsOneWidget);
      await tap(t, control('_closed'));
      await button(t, 'Save changes');
      expect(f.writes, isEmpty);
      await tap(t, control('_closed'));
      await button(t, 'Save changes');
      expect(path(t), '/shop');
      expect(f.payloads.single['opening_hours'], hasLength(7));
      expect(f.payloads.single['pickup_address'], 'Pickup desk');
      expect(f.payloads.single['delivery_zones'], [f.zone]);
    },
  );
  testWidgets(
    'Sales AI setup returns to its original overview without a reload',
    (t) async {
      final f = Fixture();
      await f.app().launch(t, initialPath: '/shop/sales-ai');
      await tap(t, find.text('Configuration'));
      await enter(t, 'name', 'New name');
      await tap(t, find.text('search products'));
      await button(t, 'Save changes');
      expect(f.payloads.single['tool_permissions'], isEmpty);
      expect(find.text('New name'), findsOneWidget);
      expect(f.reads.where((p) => p == 'sales-ai'), hasLength(2));
    },
  );
  testWidgets(
    'Telegram settings, connection, webhook, search and group update',
    (t) async {
      final f = Fixture();
      await f.app().launch(t, initialPath: '/shop/sales-ai/telegram');
      await enter(t, 'daily_limit', '125');
      await button(t, 'Save settings');
      expect(f.payloads.last['daily_limit'], 125);
      await button(t, 'Test connection');
      expect(find.textContaining('@DemoBot'), findsOneWidget);
      await button(t, 'Register webhook');
      expect(f.payloads.last['replace_existing'], false);
      await t.enterText(
        find.descendant(
          of: find.byType(MkSearchField),
          matching: find.byType(EditableText),
        ),
        'none',
      );
      await t.pump(const Duration(milliseconds: 380));
      await t.pumpAndSettle();
      await button(t, 'Clear search');
      await t.pump(const Duration(milliseconds: 350));
      await t.pumpAndSettle();
      await tap(t, find.text('Shop team'));
      await enter(t, 'title', 'New team');
      await button(t, 'Save group');
      expect(f.writes.last, 'PUT sales-ai/telegram/groups/7');
      expect(path(t), '/shop/sales-ai/telegram');
    },
  );
  testWidgets(
    'Top-up detail cancellation uses version and updates the existing history',
    (t) async {
      final f = Fixture();
      await f.app().launch(t, initialPath: '/shop/sales-ai/topups');
      await tap(t, find.text('12,000 MMK'));
      await button(t, 'Cancel request');
      await button(t, 'Cancel request');
      expect(f.payloads.single, {'version': 2});
      await back(t);
      expect(find.text('Cancelled'), findsOneWidget);
      expect(f.reads.where((p) => p == 'sales-ai/topups'), hasLength(1));
    },
  );
  testWidgets(
    'Staff without write scopes cannot mutate or see create controls',
    (t) async {
      final f = Fixture();
      await f.app(staff: true).launch(t, initialPath: '/shop/delivery');
      expect(find.text('Downtown'), findsOneWidget);
      expect(find.byTooltip('Add delivery zone'), findsNothing);
      expect(find.byTooltip('Actions · Downtown'), findsNothing);
    },
  );
  for (final permission in ['update', 'delete']) {
    testWidgets(
      'Delivery actions respect the $permission scope and dismiss without changes',
      (t) async {
        final f = Fixture();
        final app = f.app(staff: true);
        app.metadata['action_permissions'] = [
          'delivery_zones.view',
          'delivery_zones.$permission',
        ];
        await app.launch(t, initialPath: '/shop/delivery');
        final source = t.element(find.byType(ShopConfigurationPage));
        final reads = f.reads.length;
        await tap(t, find.byTooltip('Actions · Downtown'));
        expect(
          find.text('Edit delivery zone'),
          permission == 'update' ? findsOneWidget : findsNothing,
        );
        expect(
          find.text('Delete delivery zone'),
          permission == 'delete' ? findsOneWidget : findsNothing,
        );
        if (permission == 'update') {
          await back(t);
        } else {
          await tap(t, find.byTooltip('Close panel'));
        }
        expect(path(t), '/shop/delivery');
        expect(t.element(find.byType(ShopConfigurationPage)), same(source));
        expect(find.byTooltip('Actions · Downtown'), findsOneWidget);
        expect(f.reads.length, reads);
        expect(f.writes, isEmpty);
      },
    );
  }
  for (final id in [
    'storefront',
    'methods/new',
    'sales-ai/telegram',
    'fulfillment',
    'sales-ai/topups',
  ]) {
    testWidgets('Narrow dark $id', (t) async {
      final f = Fixture();
      await f
          .app(my: true)
          .launch(
            t,
            initialPath: '/shop/$id',
            width: 320,
            dark: true,
            scale: 1.4,
          );
      expect(path(t), '/shop/$id');
      await capture(t, "config-my-${id.replaceAll('/', '-')}");
    });
  }
}
