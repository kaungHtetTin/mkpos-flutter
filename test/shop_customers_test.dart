import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mkpos_mobile/core/ui/mk_ui.dart';
import 'package:mkpos_mobile/features/shop/orders.dart';
import 'package:mkpos_mobile/features/shop/order_controller.dart';
import 'package:mkpos_mobile/features/shop/customer_controller.dart';
import 'package:mkpos_mobile/features/shop/order_documents.dart';

import 'workspace_navigation_test.dart' as h;
import 'shop_menu_test.dart' show capture, path;
import 'shop_orders_test.dart' show fixture, back;
import 'purchase_test.dart' show tap, button;
import 'ui_fonts.dart';

const uuid = '11111111-2222-4444-8888-999999999999';
final guest = 'guest:${'a' * 64}';
OrderData buyer(int id) => {
  'id': 'account:$id',
  'customer_key': 'account:$id',
  'account_type': 'account',
  'customer_name': 'Buyer $id',
  'phone': '0912345678',
  'address': 'Market Street',
  'email': 'buyer$id@example.test',
  'blocked': false,
  'purchase_count': 3,
  'spending': [
    {'currency': 'Ks', 'completed_spend': 37500},
  ],
};

class Api {
  final list = <Map<String, String>>[],
      history = <Map<String, String>>[],
      posts = <(String, String, OrderData)>[];
  int reads = 0;
  bool fail = false, unread = false;
  OrderData row = buyer(1);
  h.Harness harness({bool staff = false, String language = 'en'}) => h.Harness(
    language: language,
    role: staff ? 'staff' : 'owner',
    permissions: staff ? ['shop', 'ecommerce_orders'] : [],
    sellHandler: (r) async {
      final url = Uri.decodeComponent(r.url.path), q = r.url.queryParameters;
      if (url.endsWith('/chat/config')) return h.response({'enabled': true});
      if (url.endsWith('/order-notifications')) {
        return h.response({'action_required_count': 3});
      }
      if (r.method != 'GET') {
        final body = jsonDecode(r.body) as OrderData;
        posts.add((r.method, url, body));
        if (url.endsWith('/read')) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
          return h.response({});
        }
        if (fail) return h.response({'message': 'Please try again.'}, 422);
        if (url.endsWith('/block')) {
          row = {
            ...row,
            'blocked': body['blocked'],
            'block_reason': body['reason'],
          };
        }
        if (url.endsWith('/credit-contact')) {
          row = {...row, 'credit_customer_id': body['contact_id'] ?? 94};
        }
        if (url.endsWith('/chat')) {
          return h.response({
            'thread': {'uuid': uuid},
          });
        }
        if (url.endsWith('/messages')) {
          return h.response({
            'message': {'id': 4, 'body': body['body'], 'sender': 'owner'},
          });
        }
        return h.response({'customer': row});
      }
      if (url.endsWith(buyerBase)) {
        list.add(q);
        final offset = int.parse(q['offset']!);
        if (q['q'] == 'NONE') return h.response({'items': [], 'total': 0});
        return h.response({
          'total': 26,
          'items': [
            for (
              int i = offset + 1;
              i <= 26 && i <= offset + int.parse(q['limit']!);
              i++
            )
              i == 1 ? row : buyer(i),
          ],
        });
      }
      if (url.endsWith('/history')) {
        history.add(q);
        return h.response({
          'total': 2,
          'items': [fixture(5), fixture(6)],
        });
      }
      if (url.endsWith('/credit-options')) {
        return h.response({
          'matches': [
            {'id': 32, 'name': 'Local match', 'phone': '09123'},
          ],
        });
      }
      if (url.endsWith('/customers')) {
        return h.response({
          'items': [
            {'id': 44, 'name': 'Sanda', 'email': 'test@example.com'},
          ],
          'total': 1,
        });
      }
      if (url.endsWith('/messages')) {
        final earlier = q['before_id'] == '3';
        return h.response({
          'thread': {
            'customer_key': row['customer_key'],
            'owner_read_id': unread ? 0 : 3,
          },
          'items': [
            if (earlier)
              {'id': 2, 'sender': 'owner', 'body': 'In stock'}
            else
              {'id': 3, 'sender': 'customer', 'body': 'Pickup today?'},
          ],
          'has_more': unread && !earlier,
        });
      }
      if (url.contains('$buyerBase/')) {
        reads++;
        final key = url.split('/').last;
        return h.response({
          'customer': key == row['customer_key']
              ? row
              : buyer(int.parse(key.split(':').last)),
          'report': {
            'total_orders': 5,
            'completed_orders': 3,
            'active_orders': 1,
            'cancelled_orders': 1,
            'expired_orders': 0,
            'first_purchase_at': '2026-01-01T00:00:00Z',
            'last_purchase_at': '2026-06-12T09:30:00Z',
            'currencies': [
              {
                'currency': 'Ks',
                'purchase_count': 3,
                'completed_spend': 37500,
                'average_purchase': 12500,
                'refunded': 0,
                'refund_pending': 0,
              },
            ],
          },
        });
      }
      if (url.contains('$orderBase/')) {
        return h.response({
          ...fixture(int.parse(url.split('/').last)),
          'customer_key': 'account:1',
        });
      }
      return h.response({'items': [], 'total': 0});
    },
  );
}

Future<void> open(
  WidgetTester t,
  Api api, {
  bool staff = false,
  double width = 393,
}) async {
  await api
      .harness(staff: staff)
      .launch(t, initialPath: '/shop/customers', width: width);
  await tap(t, find.text('Buyer 1'));
  expect(find.text('Purchase statistics'), findsOneWidget);
}

Future<void> search(WidgetTester t, String text) async {
  await t.enterText(find.byType(EditableText).last, text);
  await t.pump(const Duration(milliseconds: 330));
  await t.pumpAndSettle();
}

class _BuyerPicker extends FilePickerPlatform {
  String output = '';
  Uri? destination;
  int calls = 0;
  @override
  Future<Uri?> saveFile({
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
    String? dialogTitle,
    String? initialDirectory,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileSaving,
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    expect(fileName, endsWith('.csv'));
    expect(mimeType, 'text/csv');
    output = utf8.decode(bytes);
    calls++;
    return destination;
  }
}

void main() {
  useUiFonts();
  testWidgets(
    'Buyer overview adapts without reloading and reveals purchase details',
    (t) async {
      final api = Api();
      await api.harness().launch(
        t,
        initialPath: '/shop/customers/account%3A1',
        width: 1024,
        height: 768,
      );
      final title = find.text('Purchase details');
      for (final width in [1024, 1440, 768, 393, 320]) {
        t.view.physicalSize = Size(width.toDouble(), 768);
        await t.pumpAndSettle();
        expect(find.text('Purchase statistics'), findsOneWidget);
        expect(find.text('Average purchase'), findsNothing);
        await capture(t, 'buyer-$width');
        await tap(t, title);
        expect(find.text('Average purchase'), findsOneWidget);
        await capture(t, 'buyer-expanded-$width');
        await tap(t, title);
      }
      expect(api.reads, 1);
    },
  );
  testWidgets(
    'Shop buyers use the available pane and retain the list on Back',
    (t) async {
      final api = Api();
      await api.harness().launch(t, initialPath: '/shop/customers', width: 840);
      expect(find.text('Email'), findsNothing);
      final requests = api.list.length;
      t.view.physicalSize = const Size(1240, 850);
      await t.pumpAndSettle();
      expect(find.text('Email'), findsOneWidget);
      await tap(t, find.text('Buyer 1'));
      expect(find.text('Purchase statistics'), findsOneWidget);
      await back(t);
      expect(find.text('Buyer 1'), findsOneWidget);
      expect(api.list.length, requests);
    },
  );
  testWidgets('Reading an unread message still loads earlier messages', (
    t,
  ) async {
    final api = Api()..unread = true;
    await open(t, api);
    await button(t, 'Chat');
    await t.pump(const Duration(milliseconds: 100));
    await t.pumpAndSettle();
    expect(find.text('Pickup today?'), findsOneWidget);
    expect(find.text('In stock'), findsOneWidget);
    expect(api.posts.last.$2, endsWith('/chat/$uuid/read'));
    expect(api.posts.last.$3, {'message_id': 3});
    await back(t);
  });
  testWidgets(
    'Customer toolbar saves both CSV files and opens the selected buyer thread',
    (t) async {
      final previous = FilePickerPlatform.instance, picker = _BuyerPicker();
      FilePickerPlatform.instance = picker;
      addTearDown(() => FilePickerPlatform.instance = previous);
      final api = Api();
      await api.harness().launch(t, initialPath: '/shop/customers', width: 414);
      await tap(t, find.byTooltip('Export customers'));
      expect(picker.calls, 1);
      expect(picker.output, contains('Buyer 26'));
      expect(find.textContaining('Saved '), findsNothing);
      await tap(t, find.text('Buyer 1'));
      picker.destination = Uri.parse('content://test/orders.csv');
      await tap(t, find.byTooltip('Export order history'));
      expect(picker.calls, 2);
      expect(picker.output, contains('WEB-0005'));
      expect(find.text('Saved 2 orders to CSV.'), findsOneWidget);
      final directChat = find.byTooltip('Chat');
      expect(
        t
            .widget<MkNavigationIcon>(
              find.descendant(
                of: directChat,
                matching: find.byType(MkNavigationIcon),
              ),
            )
            .glyph,
        MkNavGlyph.send,
      );
      await tap(t, directChat);
      expect(find.text('Pickup today?'), findsOneWidget);
      await back(t);
      expect(find.text('Purchase statistics'), findsOneWidget);
      expect(api.reads, 1);
    },
  );
  testWidgets(
    'Nested order from a buyer profile returns to its source order without another fetch',
    (t) async {
      final api = Api(), app = api.harness();
      await app.launch(t, initialPath: '/shop/orders/8');
      final original = t.element(find.byType(OrderDetailPage));
      await tap(t, find.text('Alex Morgan'));
      expect(find.byType(ShopBuyerPage), findsOneWidget);
      await t.scrollUntilVisible(
        find.text('WEB-0005'),
        300,
        scrollable: find
            .descendant(
              of: find.byType(MkSearchList).last,
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tap(t, find.text('WEB-0005'));
      expect(path(t), '/shop/orders/5');
      await back(t);
      expect(find.byType(ShopBuyerPage), findsOneWidget);
      await back(t);
      expect(path(t), '/shop/orders/8');
      expect(t.element(find.byType(OrderDetailPage)), same(original));
      expect(find.text('WEB-0008'), findsOneWidget);
      expect(api.reads, 1);
      expect(
        app.businessRequests.where((r) => r.url.path.endsWith('/orders/8')),
        hasLength(1),
      );
    },
  );
  testWidgets('Myanmar customer profiles and actions fit narrow dark screens', (
    t,
  ) async {
    final api = Api();
    await api
        .harness(language: 'my')
        .launch(
          t,
          initialPath: '/shop/customers',
          width: 320,
          dark: true,
          scale: 1.25,
        );
    await capture(t, 'customers-my');
    await tap(t, find.text('Buyer 1'));
    await capture(t, 'buyer-my');
    await button(t, 'နောက်ထပ်');
    await tap(t, find.text('အကြွေးဖောက်သည် ချိတ်ဆက်ရန်'));
    await capture(t, 'credit-my');
    await back(t);
    expect(find.byType(ShopBuyerPage), findsOneWidget);
    expect(api.posts, isEmpty);
  });
  testWidgets('A direct staff-only action link cannot bypass permissions', (
    t,
  ) async {
    final api = Api();
    await api
        .harness(staff: true)
        .launch(t, initialPath: '/shop/customers/account%3A1/action/block');
    expect(
      find.text('This action is unavailable for your account.'),
      findsOneWidget,
    );
    expect(api.posts, isEmpty);
    await back(t);
    expect(find.byType(ShopBuyerPage), findsOneWidget);
  });
  testWidgets(
    'Filter, search, endless directory and order history preserve their own positions',
    (t) async {
      final api = Api();
      await api.harness().launch(t, initialPath: '/shop/customers');
      await capture(t, 'customers');
      expect(find.byTooltip('Export customers'), findsOneWidget);
      await search(t, 'NONE');
      expect(find.text('No customers found'), findsOneWidget);
      await search(t, 'Buyer');
      await tap(t, find.byType(MkFilterButton));
      await tap(t, find.text('Registered'));
      await tap(t, find.text('Most purchases'));
      await button(t, 'Apply');
      expect(api.list.last, containsPair('sort', 'purchases'));
      expect(api.list.last['account'], 'account');
      await tap(t, find.byType(MkFilterButton));
      await button(t, 'Reset');
      expect(api.list.last['account'], 'all');
      expect(api.list.last['q'], 'Buyer');
      final scrollable = find
          .descendant(
            of: find.byType(MkSearchList).last,
            matching: find.byType(Scrollable),
          )
          .first;
      final buyerRow = find.text('Buyer 23');
      await t.scrollUntilVisible(buyerRow, 360, scrollable: scrollable);
      await t.pumpAndSettle();
      expect(api.list.last['offset'], '20');
      final origin = t.getTopLeft(buyerRow);
      final n = api.list.length;
      await t.tap(buyerRow);
      await t.pumpAndSettle();
      expect(find.byTooltip('Export order history'), findsOneWidget);
      await capture(t, 'buyer');
      await tap(t, find.byType(MkFilterButton));
      await tap(t, find.text('Completed').last);
      await button(t, 'Apply');
      expect(api.history.last['status'], 'completed');
      await search(t, 'WEB');
      expect(api.history.last['q'], 'WEB');
      final card = find.text('WEB-0005');
      await Scrollable.ensureVisible(t.element(card), alignment: .5);
      await t.pumpAndSettle();
      final offset = t.getTopLeft(card);
      await capture(t, 'history');
      await t.tap(card);
      await t.pumpAndSettle();
      expect(path(t), '/shop/orders/5');
      await back(t);
      expect(t.getTopLeft(card), offset);
      expect(api.reads, 1);
      expect(api.history.length, 3);
      await tap(t, find.byTooltip('Back'));
      expect(t.getTopLeft(buyerRow), origin);
      expect(api.list.length, n);
      expect(find.text('Buyer', skipOffstage: false), findsOneWidget);
    },
  );
  testWidgets(
    'Block, validation retry and unblock update customer, menu and directory',
    (t) async {
      final api = Api();
      await open(t, api, width: 360);
      await button(t, 'More');
      await capture(t, 'options');
      await tap(t, find.text('Block customer'));
      await capture(t, 'block');
      await t.enterText(find.byType(EditableText), '  Duplicate purchases  ');
      api.fail = true;
      await button(t, 'Block customer');
      expect(
        find.text('Duplicate purchases', findRichText: true),
        findsNothing,
      );
      expect(find.text('  Duplicate purchases  '), findsOneWidget);
      await t.pump(const Duration(seconds: 6));
      await t.pumpAndSettle();
      api.fail = false;
      await button(t, 'Block customer');
      expect(api.posts.last.$1, 'PUT');
      expect(api.posts.last.$3, {
        'blocked': true,
        'reason': 'Duplicate purchases',
      });
      expect(find.text('Blocked'), findsOneWidget);
      await button(t, 'More');
      expect(find.text('Duplicate purchases'), findsOneWidget);
      await tap(t, find.text('Unblock customer'));
      await button(t, 'Unblock customer');
      expect(api.posts.last.$3, {'blocked': false, 'reason': null});
      expect(api.list.length, 3);
      await back(t);
      expect(find.text('Registered'), findsWidgets);
    },
  );
  testWidgets(
    'Recommended credit options, search, link and disabled linked state',
    (t) async {
      final api = Api();
      await open(t, api);
      await button(t, 'More');
      await tap(t, find.text('Link credit contact'));
      await capture(t, 'credit');
      expect(find.text('Local match'), findsOneWidget);
      expect(
        t
            .widget<MkButton>(find.widgetWithText(MkButton, 'Link contact'))
            .onPressed,
        isNull,
      );
      await tap(t, find.text('Local match'));
      await button(t, 'Choose another existing credit contact');
      await search(t, 'Sanda');
      await tap(t, find.text('Sanda'));
      await button(t, 'Link contact');
      expect(
        api.posts.single.$2,
        endsWith('/customers/account:1/credit-contact'),
      );
      expect(api.posts.single.$3, {'contact_id': 44});
      await button(t, 'More');
      expect(find.text('Credit contact linked'), findsOneWidget);
      await tap(t, find.byTooltip('Close panel'));
      expect(api.reads, 1);
    },
  );
  testWidgets(
    'Guest cannot chat and creating a separate credit contact requires a choice',
    (t) async {
      final api = Api();
      api.row.addAll({
        'account_type': 'guest',
        'id': guest,
        'customer_key': guest,
      });
      await open(t, api, width: 1024);
      expect(find.widgetWithText(MkButton, 'Chat'), findsNothing);
      expect(find.byTooltip('Chat'), findsNothing);
      await capture(t, 'buyer-guest');
      t.view.physicalSize = const Size(393, 850);
      await t.pumpAndSettle();
      expect(find.widgetWithText(MkButton, 'Chat'), findsNothing);
      await button(t, 'More');
      await tap(t, find.text('Link credit contact'));
      await tap(t, find.text('Create new credit contact'));
      await button(t, 'Link contact');
      expect(api.posts.single.$3, {'create_new': true});
    },
  );
  testWidgets(
    'Customer chat opens the right thread, sends one reply and returns to the buyer',
    (t) async {
      final api = Api();
      await open(t, api);
      await button(t, 'Chat');
      expect(find.text('Pickup today?'), findsOneWidget);
      await t.enterText(find.byType(EditableText), 'Yes, after 3');
      await t.pumpAndSettle();
      await tap(t, find.byTooltip('Send message'));
      expect(find.text('Yes, after 3'), findsOneWidget);
      expect(api.posts.length, 2);
      expect(api.posts.last.$2, endsWith('/chat/$uuid/messages'));
      expect(api.posts.last.$3['client_id'], hasLength(36));
      await back(t);
      expect(find.text('Purchase statistics'), findsOneWidget);
      expect(api.reads, 1);
    },
  );
  testWidgets(
    'Read-only staff cannot block, link contacts or start conversations',
    (t) async {
      final api = Api();
      await open(t, api, staff: true);
      await button(t, 'More');
      expect(find.text('Account status'), findsOneWidget);
      expect(find.text('Block customer'), findsNothing);
      expect(find.text('Link credit contact'), findsNothing);
      await back(t);
      expect(api.posts, isEmpty);
    },
  );
  test('Shop CSV includes customer currency totals and uses the filtered history path', () async {
    final out = await ordersCsv({'q': 'Buyer'}, (path) async {
      expect(path, startsWith('$buyerBase?'));
      return {
        'total': 1,
        'items': [buyer(1)],
      };
    }, path: buyerBase);
    expect(utf8.decode(out.bytes), contains('37,500 Ks'));
    final history = await ordersCsv({'status': 'completed'}, (path) async {
      expect(path, contains('/history?status=completed'));
      return {
        'total': 1,
        'items': [fixture(5)],
      };
    }, path: '$buyerBase/account%3A1/history');
    expect(utf8.decode(history.bytes), contains('WEB-0005'));
  });
}
