import 'package:mkpos_mobile/features/workspace/assistant_shortcut.dart';
import 'package:mkpos_mobile/features/workspace/workspace_shell.dart';

import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mkpos_mobile/core/ui/mk_ui.dart';
import 'package:mkpos_mobile/features/shop/orders.dart';
import 'package:mkpos_mobile/features/shop/order_documents.dart';
import 'package:mkpos_mobile/features/shop/order_controller.dart';

import 'workspace_navigation_test.dart' as h;
import 'shop_menu_test.dart' show capture, path;
import 'purchase_test.dart' show tap, button;
import 'ui_fonts.dart';
import 'sales_test.dart' show sale;

OrderData fixture(int id) => {
  'id': id,
  'reference': 'WEB-000$id',
  'customer_name': 'Alex Morgan',
  'customer_key': 'account:2',
  'phone': '091234567',
  'address': 'Market Street',
  'fulfillment': 'delivery',
  'fulfillment_instructions': 'Leave at reception',
  'status': 'pending',
  'payment_status': 'unpaid',
  'created_at': '2026-01-01 19:30:00',
  'currency': 'Ks',
  'total': 12500,
  'delivery_fee': 500,
  'subtotal': 12000,
  'payment_method': {
    'provider': 'manual',
    'name': 'Bank transfer',
    'account_no': '0001',
  },
  'items': [
    {
      'name': 'Coffee',
      'quantity': 2,
      'product_id': 4,
      'unit_price': 6000,
      'unit_name': 'pack',
      'line_total': 12000,
    },
  ],
  'events': [
    {'event': 'created', 'created_at': '2026-01-01 19:30:00'},
  ],
  'customer_requests': [
    {
      'type': 'change',
      'id': 41,
      'reason': 'Please deliver tomorrow',
      'status': 'pending',
      'requested_changes': {
        'items': [
          {'product_id': 4, 'quantity': 3},
        ],
      },
    },
  ],
  'request_count': 1,
};

class OrdersApi {
  OrderData row = fixture(1);
  int reads = 0;
  final queries = <Map<String, String>>[];
  final posts = <(String, OrderData)>[];
  bool fail = false;
  h.Harness app({bool staff = false}) => h.Harness(
    role: staff ? 'staff' : 'owner',
    permissions: staff ? ['shop', 'ecommerce_orders'] : [],
    sellHandler: (req) async {
      final url = req.url.path;
      if (url.endsWith('/sales/8')) return h.response(sale);
      if (url.endsWith('/order-notifications')) {
        return h.response({
          'action_required_count': 1,
          'cursor': 24,
          'event_cursor': 40,
          if (req.url.queryParameters['after_event_id'] == '40')
            'changes': [
              {'order_id': 1},
            ],
        });
      }
      if (url.endsWith(orderBase)) {
        final query = req.url.queryParameters;
        queries.add(query);
        final offset = int.parse(query['offset']!);
        return h.response({
          'items': [
            for (
              int i = offset + 1;
              i <= 24 && i <= offset + int.parse(query['limit']!);
              i++
            )
              i == 1 ? row : fixture(i),
          ],
          'total': 24,
        });
      }
      if (Uri.decodeComponent(url).endsWith('/customers/account:2')) {
        return h.response({
          'customer': {
            'customer_name': 'Alex Morgan',
            'account_type': 'account',
          },
          'report': {'total_orders': 7},
        });
      }
      if (req.method == 'POST') {
        final body = jsonDecode(req.body) as OrderData;
        posts.add((url, body));
        if (fail) {
          return h.response({
            'message': 'Please correct your entry.',
            'errors': {
              'reason': ['Reason is too short.'],
            },
          }, 422);
        }
        if (url.endsWith('/transition')) {
          row = {...row, 'status': body['status']};
        }
        if (url.contains('/payments/')) {
          row = {
            ...row,
            'payment_status': url.endsWith('/refund') ? 'refunded' : 'paid',
          };
        }
        if (url.contains('/requests/')) {
          row = {...row, 'customer_requests': [], 'request_count': 0};
        }
        return h.response(row);
      }
      if (url.contains('$orderBase/')) {
        reads++;
        final id = int.parse(url.split('/').last);
        return h.response(id == 1 ? row : fixture(id));
      }
      if (url.endsWith('/categories')) return h.response([]);
      return h.response({'items': [], 'total': 0});
    },
  );
}

Future<void> back(WidgetTester t) async {
  await t.binding.handlePopRoute();
  await t.pumpAndSettle();
}

Finder action(String key) => find.byKey(ValueKey('order-$key'));
void main() {
  useUiFonts();
  testWidgets(
    'Tablet orders form a continuous table with separate payment and total columns',
    (t) async {
      final api = OrdersApi();
      await api.app().launch(
        t,
        initialPath: '/shop/orders',
        width: 1023,
        height: 768,
      );
      final source = t.element(find.byType(ShopOrdersPage));
      final first = find.text('WEB-0001');
      Finder rowFor(Finder ref) =>
          find.ancestor(of: ref, matching: find.byType(InkWell)).first;
      final row = t.getRect(rowFor(first));
      expect(row.bottom, t.getRect(rowFor(find.text('WEB-0002'))).top);
      expect(
        t.getTopLeft(find.text('Payment status')).dx,
        closeTo(
          t
              .getTopLeft(
                find.ancestor(
                  of: find.text('Unpaid').first,
                  matching: find.byType(MkBadge),
                ),
              )
              .dx,
          0.1,
        ),
      );
      expect(
        t.getCenter(find.text('Unpaid').first).dx,
        lessThan(t.getTopLeft(find.text('Total')).dx),
      );
      await capture(t, 'orders-1023');
      await tap(t, first);
      expect(path(t), '/shop/orders/1');
      await back(t);
      expect(t.element(find.byType(ShopOrdersPage)), same(source));
      expect(t.getRect(rowFor(first)), row);
      await tap(t, find.byTooltip('Order actions').first);
      expect(find.text('Accept order'), findsOneWidget);
      await back(t);
      expect(path(t), '/shop/orders');
    },
  );
  testWidgets('Order shortcuts open review before changing order status', (
    t,
  ) async {
    final api = OrdersApi();
    await api.app().launch(t, initialPath: '/shop/orders', width: 360);
    await tap(t, find.byTooltip('Order actions').first);
    expect(find.text('Accept order'), findsOneWidget);
    await tap(t, find.text('Accept order'));
    expect(path(t), '/shop/orders/1/action/accepted');
    await back(t);
    expect(path(t), '/shop/orders');
  });
  testWidgets(
    'App bar opens both conversations without losing order searches, scroll or drafts',
    (t) async {
      final api = OrdersApi();
      FlutterSecureStorage.setMockInitialValues({});
      await api.app().launch(t, initialPath: '/shop/orders', width: 360);
      await t
          .widget<WorkspaceShell>(find.byType(WorkspaceShell))
          .workspace
          .assistantShortcut
          .select(AssistantPlacement.appBar);
      await t.pumpAndSettle();
      final source = t.element(find.byType(ShopOrdersPage));
      await t.enterText(find.byType(EditableText), 'Alex');
      await t.pump(const Duration(milliseconds: 330));
      await t.pumpAndSettle();
      await t.drag(find.byType(MkSearchList).last, const Offset(0, -580));
      await t.pumpAndSettle();
      final card = find.text('WEB-0005');
      final position = t.getTopLeft(card), requests = api.queries.length;
      for (final label in [
        'Export CSV',
        'MKPOS AI assistant',
        'Shop chat',
        'Open app menu',
      ]) {
        expect(t.getSize(find.byTooltip(label)), const Size.square(48));
      }
      await tap(t, find.byTooltip('Shop chat'));
      expect(path(t), '/shop/chat');
      expect(find.byTooltip('Shop chat'), findsNothing);
      expect(find.byTooltip('MKPOS AI assistant'), findsNothing);
      await back(t);
      expect(path(t), '/shop/orders');
      expect(t.element(find.byType(ShopOrdersPage)), same(source));
      expect(t.getTopLeft(card), position);
      expect(find.text('Alex', skipOffstage: false), findsOneWidget);
      await t.tap(card);
      await t.pumpAndSettle();
      expect(find.byTooltip('Print order'), findsOneWidget);
      expect(find.byTooltip('Shop chat'), findsOneWidget);
      expect(find.byTooltip('MKPOS AI assistant'), findsOneWidget);
      await tap(t, action('cancelled'));
      final draft = t.element(find.byType(OrderFormPage));
      await t.enterText(find.byType(EditableText), 'Customer changed plans');
      await tap(t, find.byTooltip('MKPOS AI assistant'));
      expect(path(t), '/assistant');
      expect(find.byTooltip('Shop chat'), findsNothing);
      expect(find.byTooltip('MKPOS AI assistant'), findsNothing);
      await tap(t, find.byTooltip('Back to workspace'));
      expect(path(t), '/shop/orders/5/action/cancelled');
      expect(t.element(find.byType(OrderFormPage)), same(draft));
      expect(find.text('Customer changed plans'), findsOneWidget);
      expect(find.byTooltip('Shop chat'), findsOneWidget);
      expect(api.reads, 1);
      expect(api.queries.length, requests);
      expect(api.posts, isEmpty);
    },
  );
  testWidgets(
    'Linked POS sale returns to the original order and scroll position',
    (t) async {
      final api = OrdersApi();
      api.row.addAll({
        'status': 'completed',
        'sale_id': 8,
        'payment_status': 'paid',
      });
      await api.app().launch(t, initialPath: '/shop/orders/1');
      final original = t.element(find.byType(OrderDetailPage));
      final link = find.text('View POS sale');
      await Scrollable.ensureVisible(t.element(link), alignment: .5);
      await t.pumpAndSettle();
      final before = t.getTopLeft(link);
      await t.tap(link);
      await t.pumpAndSettle();
      expect(path(t), '/sales/8');
      await back(t);
      expect(path(t), '/shop/orders/1');
      expect(t.element(find.byType(OrderDetailPage)), same(original));
      expect(t.getTopLeft(link), before);
      expect(api.reads, 1);
    },
  );
  testWidgets('Narrow Myanmar layout and zero results can be searched again', (
    t,
  ) async {
    final app = h.Harness(
      language: 'my',
      sellHandler: (request) async {
        if (request.url.path.endsWith('/order-notifications')) {
          return h.response({'action_required_count': 1});
        }
        if (request.url.path.endsWith('/orders/1')) {
          return h.response(fixture(1));
        }
        final empty = request.url.queryParameters['q'] == 'missing';
        return h.response({
          'items': [if (!empty) fixture(1)],
          'total': empty ? 0 : 1,
        });
      },
    );
    await app.launch(t, initialPath: '/shop/orders', width: 340);
    await t.enterText(find.byType(EditableText), 'missing');
    await t.pump(const Duration(milliseconds: 330));
    await t.pumpAndSettle();
    expect(
      find.text('သတ်မှတ်ချက်နှင့် ကိုက်ညီသည့် အော်ဒါ မရှိပါ။'),
      findsOneWidget,
    );
    await t.enterText(find.byType(EditableText), '');
    await t.pumpAndSettle();
    await tap(t, find.text('WEB-0001'));
    await capture(t, 'order-my');
    expect(find.text('အော်ဒါ လက်ခံရန်'), findsOneWidget);
  });
  testWidgets(
    'Orders reconcile updates without replacing pending forms and load more on scroll',
    (t) async {
      final api = OrdersApi();
      await api.app().launch(t, initialPath: '/shop/orders');
      final c = t.widget<ShopOrdersPage>(find.byType(ShopOrdersPage)).c;
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pump(const Duration(seconds: 31));
      await t.pumpAndSettle();
      expect(api.queries.length, 2);
      await t.scrollUntilVisible(
        find.text('WEB-00023'),
        500,
        scrollable: find
            .descendant(
              of: find.byType(MkSearchList).last,
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await t.pumpAndSettle();
      expect(c.list.items.length, 24);
      expect(api.queries.last['offset'], '20');
      await tap(t, find.text('WEB-00023'));
      await tap(t, action('cancelled'));
      await t.enterText(find.byType(EditableText), 'Changed mind');
      await t.pump(const Duration(seconds: 31));
      await t.pumpAndSettle();
      expect(find.text('Changed mind'), findsOneWidget);
      expect(api.queries.length, 3);
    },
  );
  testWidgets(
    'A returned order requires sale reversal and full refund before resolution',
    (t) async {
      final api = OrdersApi();
      api.row.addAll({
        'sale_id': 12,
        'sale_voided': 1,
        'status': 'completed',
        'payment_status': 'refund_pending',
        'customer_requests': [
          {
            'id': 61,
            'type': 'return',
            'status': 'approved',
            'reason': 'Damaged',
          },
        ],
      });
      await api.app().launch(t, initialPath: '/shop/orders/1');
      await button(t, 'Review request #61');
      expect(
        t
            .widget<MkButton>(find.widgetWithText(MkButton, 'Resolve request'))
            .onPressed,
        isNull,
      );
      await back(t);
      await tap(t, action('refund'));
      await tap(t, find.byType(CheckboxListTile));
      await button(t, 'Confirm refund');
      expect(api.posts.single.$1, endsWith('/payments/refund'));
      expect(api.posts.single.$2['amount'], 12500);
      await button(t, 'Review request #61');
      await t.enterText(find.byType(EditableText), 'Refund sent');
      await button(t, 'Resolve request');
      expect(api.posts.last.$2['status'], 'resolved');
      expect(path(t), '/shop/orders/1');
    },
  );

  testWidgets(
    'Orders filter, search and back preserve scroll, query and detail',
    (t) async {
      final api = OrdersApi();
      await api.app().launch(t, initialPath: '/shop/orders');
      await capture(t, 'orders');
      final source = t.element(find.byType(ShopOrdersPage));
      expect(find.byTooltip('Export CSV'), findsOneWidget);
      await t.enterText(find.byType(EditableText), 'Alex');
      await t.pump(const Duration(milliseconds: 350));
      await t.pumpAndSettle();
      expect(api.queries.last['q'], 'Alex');
      await tap(t, find.byType(MkFilterButton));
      await tap(t, find.text('Pending'));
      await button(t, 'Apply');
      expect(api.queries.last['status'], 'pending');
      await tap(t, find.byType(MkFilterButton));
      await button(t, 'Reset');
      expect(api.queries.last['status'], '');
      expect(find.text('Apply'), findsNothing);
      await t.drag(find.byType(MkSearchList).last, const Offset(0, -580));
      await t.pumpAndSettle();
      final card = find.text('WEB-0005');
      expect(card.hitTestable(), findsOneWidget);
      final before = t.getTopLeft(card), requests = api.queries.length;
      await t.tap(card);
      await t.pumpAndSettle();
      expect(path(t), '/shop/orders/5');
      await capture(t, 'detail');
      final c = t.widget<OrderDetailPage>(find.byType(OrderDetailPage)).c;
      expect(c.date(c.detail!['created_at']), '02/01/2026, 02:00');
      final bytes = await t.runAsync(() => orderPdf(c, c.detail!));
      expect(ascii.decode(bytes!.take(4).toList()), '%PDF');
      await tap(t, action('accepted'));
      expect(path(t), '/shop/orders/5/action/accepted');
      await button(t, 'Cancel');
      expect(api.posts, isEmpty);
      await tap(t, find.text('Market Street'));
      expect(find.text('Fulfillment details'), findsOneWidget);
      await back(t);
      await tap(t, find.text('Alex Morgan'));
      expect(find.text('Purchase details'), findsOneWidget);
      await back(t);
      await tap(t, find.text('Hide order history'));
      expect(find.text('Order history'), findsOneWidget);
      await tap(t, find.byTooltip('Back'));
      expect(path(t), '/shop/orders');
      expect(t.element(find.byType(ShopOrdersPage)), same(source));
      expect(t.getTopLeft(card), before);
      expect(api.queries.length, requests);
      expect(api.reads, 1);
      expect(find.text('Alex', skipOffstage: false), findsOneWidget);
    },
  );
  testWidgets(
    'Full payment requires explicit verification and updates the same order',
    (t) async {
      final api = OrdersApi();
      api.row['status'] = 'dispatched';
      await api.app().launch(t, initialPath: '/shop/orders/1');
      expect(t.widget<OutlinedButton>(action('completed')).onPressed, isNull);
      await tap(t, action('confirm'));
      await capture(t, 'confirm');
      expect(
        t
            .widget<MkButton>(find.widgetWithText(MkButton, 'Confirm paid'))
            .onPressed,
        isNull,
      );
      await t.enterText(find.byType(EditableText).first, '  BANK-12 ');
      await tap(t, find.byType(CheckboxListTile));
      await button(t, 'Confirm paid');
      expect(api.posts.single.$1, endsWith('/orders/1/payments/confirm'));
      expect(api.posts.single.$2, {
        'amount': 12500,
        'verified': true,
        'reference': 'BANK-12',
        'review_note': '',
      });
      expect(path(t), '/shop/orders/1');
      expect(
        t.widget<OutlinedButton>(action('completed')).onPressed,
        isNotNull,
      );
      await tap(t, action('completed'));
      await button(t, 'Complete order');
      expect(api.posts.last.$2, {
        'status': 'completed',
        'reason': '',
        'return_confirmed': false,
      });
      expect(path(t), '/shop/orders/1');
    },
  );
  testWidgets('Requests require review notes and submit the selected outcome', (
    t,
  ) async {
    final api = OrdersApi();
    await api.app().launch(t, initialPath: '/shop/orders/1');
    await button(t, 'Review request #41');
    await button(t, 'Save decision');
    expect(find.text('Enter at least five characters.'), findsOneWidget);
    await tap(t, find.text('Decline request'));
    await t.enterText(find.byType(EditableText), 'Already sent');
    await button(t, 'Save decision');
    expect(api.posts.single.$1, endsWith('/orders/1/requests/41'));
    expect(api.posts.single.$2, {
      'status': 'rejected',
      'staff_note': 'Already sent',
      'return_confirmed': false,
    });
    expect(path(t), '/shop/orders/1');
  });
  testWidgets(
    'Cancellation after failed delivery verifies return and retains errors for retry',
    (t) async {
      final api = OrdersApi();
      api.row['status'] = 'return_pending';
      await api.app().launch(
        t,
        initialPath: '/shop/orders/1',
        width: 320,
        scale: 1.35,
        dark: true,
      );
      await capture(t, 'small');
      await tap(t, action('cancelled'));
      expect(
        t
            .widget<MkButton>(
              find.widgetWithText(MkButton, 'Confirm cancellation'),
            )
            .onPressed,
        isNull,
      );
      await tap(t, find.byType(CheckboxListTile));
      await button(t, 'Confirm cancellation');
      expect(find.text('Enter a reason.'), findsOneWidget);
      api.fail = true;
      await t.enterText(find.byType(EditableText), 'NA');
      await button(t, 'Confirm cancellation');
      expect(find.text('Reason is too short.'), findsOneWidget);
      api.fail = false;
      await t.enterText(find.byType(EditableText), 'Delivery failed');
      await button(t, 'Confirm cancellation');
      expect(api.posts.last.$2, {
        'status': 'cancelled',
        'reason': 'Delivery failed',
        'return_confirmed': true,
      });
      expect(path(t), '/shop/orders/1');
    },
  );
  testWidgets(
    'Read-only staff cannot open privileged actions or proof images',
    (t) async {
      final api = OrdersApi();
      api.row['payment_status'] = 'proof_submitted';
      api.row['payments'] = [
        {'id': 1, 'type': 'proof'},
      ];
      await api
          .app(staff: true)
          .launch(t, initialPath: '/shop/orders/1/action/confirm');
      expect(find.text('This action is no longer available.'), findsOneWidget);
      await back(t);
      expect(action('accepted'), findsNothing);
      expect(action('confirm'), findsNothing);
      expect(find.text('Review request #41'), findsNothing);
      expect(api.posts, isEmpty);
    },
  );
  test('Ordered CSV export forwards filters, protects formulas and reads all pages', () async {
    final data = await ordersCsv({'q': 'A & B'}, (path) async {
      final query = Uri.parse(path).queryParameters;
      expect(query['q'], 'A & B');
      final offset = int.parse(query['offset']!);
      return {
        'items': [
          {...fixture(offset + 1), 'customer_name': '=7+8'},
        ],
        'total': 2,
      };
    });
    expect(data.count, 2);
    expect(utf8.decode(data.bytes), contains("'=7+8"));
  });
  test(
    'Fulfillment, closed payment and permission rules match the shop workflow',
    () {
      final row = fixture(1);
      List<String> actions() => availableActions(row, (_) => true);
      row['status'] = 'packing';
      expect(actions(), contains('dispatched'));
      expect(actions(), isNot(contains('ready_for_pickup')));
      row['fulfillment'] = 'pickup';
      expect(actions(), contains('ready_for_pickup'));
      expect(actions(), isNot(contains('dispatched')));
      row['status'] = 'expired';
      row['payment_status'] = 'proof_submitted';
      expect(actions(), ['reopen', 'confirm', 'reject']);
      row['payment_status'] = 'refund_pending';
      expect(actions(), ['refund']);
      row['payment_method'] = {'provider': 'gateway'};
      expect(actions(), isEmpty);
    },
  );
}
