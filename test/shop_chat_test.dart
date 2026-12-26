import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mkpos_mobile/core/ui/mk_ui.dart';
import 'package:mkpos_mobile/features/shop/orders.dart';
import 'package:mkpos_mobile/features/shop/chat_controller.dart';
import 'package:mkpos_mobile/features/shop/order_controller.dart';

import 'workspace_navigation_test.dart' as h;
import 'shop_menu_test.dart' show capture, path;
import 'shop_orders_test.dart' show back;
import 'shop_customers_test.dart' show buyer, search;
import 'purchase_test.dart' show tap, button;
import 'ui_fonts.dart';

String uid(int id) =>
    '11111111-2222-4444-8888-${id.toString().padLeft(12, '0')}';

class ChatApi {
  bool enabled = true,
      failed = false,
      telegram = false,
      ai = true,
      unread = true;
  int loads = 0, configs = 0;
  String? upload;
  bool nextMessage = false;
  final queries = <Map<String, String>>[],
      products = <Map<String, String>>[],
      posts = <(String, OrderData)>[];
  OrderData thread(int id) => {
    'uuid': uid(id),
    'id': uid(id),
    'customer_name': id == 1 ? 'Alice Morgan' : 'Buyer $id',
    'customer_key': 'account:$id',
    'customer_active': !telegram,
    'owner_read_id': unread ? 0 : 5,
    'customer_read_id': 2,
    'sales_ai_channel': telegram ? 'telegram' : 'web',
    'sales_ai': {
      'enabled': true,
      'version': 7,
      'mode': ai ? 'ai' : 'waiting_owner',
    },
    'last_message': message(1),
    'unread': unread ? 2 : 0,
  };
  OrderData message(int i) => {
    'id': i,
    'sender': i == 2 ? 'owner' : 'customer',
    'body': switch (i) {
      1 => 'Hello shop',
      2 => 'Hello! How can we help you today?',
      3 => 'Could you share the rice options? I would like to order two bags.',
      _ => '',
    },
    'created_at': '2026-10-13T00:0$i:00Z',
    if (i == 4) 'image': {'status': 'expired'},
    if (telegram && i == 2)
      'telegram_delivery': {'status': 'failed', 'can_retry': true},
  };
  h.Harness app({bool staff = false, String language = 'en'}) => h.Harness(
    language: language,
    role: staff ? 'staff' : 'owner',
    permissions: staff ? ['shop', 'ecommerce_orders'] : [],
    sellHandler: (r) async {
      final url = Uri.decodeComponent(r.url.path), q = r.url.queryParameters;
      if (url.endsWith('/order-notifications')) return h.response({});
      if (url.endsWith('/chat/unread')) {
        return h.response({'unread_count': unread ? 104 : 0});
      }
      if (url.endsWith('/chat/config')) {
        configs++;
        return h.response({'enabled': enabled, 'sales_ai_enabled': true});
      }
      if (url.endsWith('/chat')) {
        queries.add(q);
        final start = int.parse(q['offset']!),
            end = start + int.parse(q['limit']!);
        final count = q['q'] == 'none'
            ? 0
            : q['q'] == 'Buyer'
            ? 26
            : 1;
        return h.response({
          'items': [
            for (int i = start + 1; i <= count && i <= end; i++) thread(i),
          ],
          'total': count,
        });
      }
      if (url.endsWith('/history')) {
        return h.response({'items': [], 'total': 0});
      }
      if (url.contains('/customers/account:')) {
        return h.response({
          'customer': buyer(int.parse(url.split(':').last)),
          'report': {},
        });
      }
      if (url.endsWith('/products')) {
        products.add(q);
        final start = int.parse(q['after_id']!);
        return h.response({
          'items': [
            for (int i = start + 1; i <= start + 20; i++)
              {
                'id': i,
                'name': i == 1 ? 'Rice' : 'Product $i',
                'price': 16000,
                'unit_name': 'Bag',
                'currency': 'Ks',
              },
          ],
          'next_cursor': start == 0 ? 20 : null,
        });
      }
      if ((r.headers['content-type'] ?? '').startsWith('multipart/form-data')) {
        upload = latin1.decode(r.bodyBytes);
        return h.response({
          'message': {'id': 9, 'body': 'Photo sent', 'sender': 'owner'},
        });
      }
      if (r.method == 'POST') {
        final payload = jsonDecode(r.body) as OrderData;
        posts.add((url, payload));
        if (url.endsWith('/read')) {
          unread = false;
          return h.response({'ok': true});
        }
        if (url.endsWith('/handoff-all')) {
          ai = true;
          return h.response({'updated_count': 1});
        }
        if (url.endsWith('/handoff')) {
          ai = payload['mode'] == 'ai';
          return h.response({'thread': thread(1)});
        }
        if (url.endsWith('/retry-telegram')) {
          return h.response({
            'message': {
              ...message(2),
              'telegram_delivery': {'status': 'sent'},
            },
          });
        }
        if (failed) return h.response({'message': 'Please retry.'}, 422);
        return h.response({
          'message': {'id': 6, 'sender': 'owner', 'body': payload['body']},
          'thread': thread(1),
        });
      }
      if (url.endsWith('/messages')) {
        loads++;
        final id = int.parse(
          url.split('/').reversed.elementAt(1).split('-').last,
        );
        return h.response({
          'thread': thread(id),
          'items': [
            if (q['after_id'] == null)
              for (int i = 1; i <= 4; i++) message(i),
            if (nextMessage && q['after_id'] == '4')
              {'id': 5, 'sender': 'customer', 'body': 'More rice?'},
          ],
          'has_more': false,
        });
      }
      return h.response({'items': [], 'total': 0});
    },
  );
}

Future<void> open(
  WidgetTester t,
  ChatApi api, {
  double width = 393,
  bool staff = false,
  String language = 'en',
}) async {
  await api
      .app(staff: staff, language: language)
      .launch(t, initialPath: '/shop/chat', width: width);
  await tap(t, find.text('Alice Morgan'));
  expect(find.byType(ShopConversation), findsOneWidget);
  expect(find.text('Hello shop'), findsOneWidget);
}

void main() {
  testWidgets(
    'Jump to latest returns a reversed chat feed to its newest message',
    (t) async {
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MkChatFeed(
              scroll: scroll,
              child: ListView.builder(
                controller: scroll,
                reverse: true,
                itemCount: 60,
                itemExtent: 80,
                itemBuilder: (_, i) => Text('Message $i'),
              ),
            ),
          ),
        ),
      );
      final jump = find.byTooltip('Jump to latest');
      expect(jump, findsNothing);
      await t.drag(find.byType(ListView), const Offset(0, 500));
      await t.pumpAndSettle();
      expect(jump, findsOneWidget);
      await t.tap(jump);
      await t.pumpAndSettle();
      expect(scroll.offset, 0);
      expect(jump, findsNothing);
    },
  );

  testWidgets(
    'Chat photo opens a zoomable preview and Back restores the conversation',
    (t) async {
      final png = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
      );
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox.square(
                dimension: 90,
                child: ChatPhoto(png, label: 'Chat image'),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.byType(ChatPhoto));
      await t.pumpAndSettle();
      expect(find.byType(InteractiveViewer), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.byType(InteractiveViewer), findsNothing);
      expect(find.byType(ChatPhoto), findsOneWidget);
    },
  );

  useUiFonts();
  testWidgets(
    'Tablet conversation list shows previews and keeps the inbox on Back',
    (t) async {
      final api = ChatApi();
      await api.app().launch(
        t,
        initialPath: '/shop/chat',
        width: 1023,
        height: 768,
      );
      await t.enterText(find.byType(EditableText), 'Buyer');
      await t.pump(const Duration(milliseconds: 350));
      await t.pumpAndSettle();
      await tap(t, find.text('Alice Morgan'));
      Finder tile(int i) => find.byKey(ValueKey('conversation-${uid(i)}'));
      expect(tile(1), findsOneWidget);
      expect(
        find.descendant(of: tile(2), matching: find.text('Hello shop')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: tile(2), matching: find.text('2')),
        findsOneWidget,
      );
      final chat = t
          .widget<ShopConversation>(find.byType(ShopConversation))
          .chat;
      chat.reconcile({
        'uuid': uid(3),
        'customer_name': 'ANOM (Telegram)',
        'sales_ai_channel': 'telegram',
        'unread': 104,
        'last_message': api.message(3),
      });
      chat.reconcile({
        'uuid': uid(4),
        'unread': 0,
        'last_message': api.message(2),
      });
      chat.reconcile({
        'uuid': uid(5),
        'unread': 0,
        'last_message': api.message(4),
        'sales_ai': {'mode': 'waiting_owner'},
      });
      await t.pumpAndSettle();
      expect(
        find.descendant(of: tile(3), matching: find.text('A')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: tile(3), matching: find.text('99+')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: tile(5), matching: find.text('Image expired')),
        findsOneWidget,
      );
      await capture(t, 'conversation-list');
      await t.drag(tile(5), const Offset(0, -330));
      await t.pumpAndSettle();
      final y = t.getTopLeft(tile(9)).dy;
      await t.tap(tile(9));
      await t.pumpAndSettle();
      expect(path(t), '/shop/chat/${uid(9)}');
      expect(t.getTopLeft(tile(9)).dy, closeTo(y, 1));
      await back(t);
      expect(path(t), '/shop/chat');
      expect(find.text('Buyer'), findsOneWidget);
    },
  );
  for (final size in [
    (320.0, 850.0, 1.65),
    (768.0, 1024.0, 1.0),
    (820.0, 390.0, 1.0),
  ]) {
    testWidgets('Responsive inbox and conversation at $size', (t) async {
      final api = ChatApi();
      await api.app().launch(
        t,
        initialPath: '/shop/chat',
        width: size.$1,
        height: size.$2,
        scale: size.$3,
        dark: size.$1 == 320,
      );
      await tap(t, find.text('Alice Morgan'));
      final page = t.widget<ShopConversation>(find.byType(ShopConversation));
      page.chat.presence(uid(1), {'customer_active': false});
      await t.pumpAndSettle();
      expect(find.text('Offline'), findsOneWidget);
      expect(api.loads, 1);
      if (size.$1 == 768) await capture(t, 'chat-tablet');
      if (size.$1 == 320) await capture(t, 'chat-dark');
      await t.enterText(
        find.byType(EditableText),
        'Testing a longer message that wraps onto several lines',
      );
      await t.pumpAndSettle();
      expect(find.byTooltip('Send message'), findsOneWidget);
      await back(t);
    });
  }
  testWidgets('Unread badge and Chat access return to the same Shop menu', (
    t,
  ) async {
    final api = ChatApi();
    final app = api.app();
    await app.launch(t, initialPath: '/shop');
    await t.pump(const Duration(seconds: 5));
    await t.pumpAndSettle();
    expect(find.text('99+'), findsOneWidget);
    final badge = find.ancestor(
      of: find.text('99+'),
      matching: find.byType(Badge),
    );
    final colors = Theme.of(t.element(badge)).colorScheme;
    expect(t.widget<Badge>(badge).backgroundColor, colors.primary);
    expect(t.widget<Badge>(badge).textColor, colors.onPrimary);
    expect(app.chatBadgeRequests, hasLength(1));
    await tap(t, find.byTooltip('Shop chat'));
    await tap(t, find.text('Alice Morgan'));
    await back(t);
    await back(t);
    expect(path(t), '/shop');
    expect(find.text('99+'), findsNothing);
  });
  testWidgets(
    'Thread deep link, foreground updates and profile app-bar Back retain messages',
    (t) async {
      final api = ChatApi();
      await api.app().launch(t, initialPath: '/shop/chat/${uid(1)}');
      expect(find.text('Hello shop'), findsOneWidget);
      api.nextMessage = true;
      await t.pump(const Duration(seconds: 10));
      await t.pumpAndSettle();
      expect(find.text('More rice?'), findsOneWidget);
      final count = api.loads;
      await tap(t, find.byKey(const ValueKey('chat-customer')));
      await tap(t, find.byTooltip('Back'));
      expect(find.text('More rice?'), findsOneWidget);
      expect(api.loads, count);
      await back(t);
      expect(path(t), '/shop/chat');
    },
  );
  testWidgets(
    'Image preview removal and multipart upload retain caption and product',
    (t) async {
      final api = ChatApi();
      await open(t, api);
      final page = t.widget<ShopConversation>(find.byType(ShopConversation));
      final thread = page.chat.lookup(uid(1), null)!;
      final png = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
      );
      expect(await t.runAsync(() => chatImageType(png)), 'png');
      thread.draft
        ..image = png
        ..name = 'chat.png';
      await t.enterText(find.byType(EditableText), 'Image');
      await t.pumpAndSettle();
      await tap(t, find.byTooltip('Remove image'));
      expect(thread.draft.image, isNull);
      thread.draft
        ..image = png
        ..name = 'chat.png'
        ..product = {'id': 8, 'name': 'Rice', 'price': 500};
      await t.enterText(find.byType(EditableText), 'Hi there');
      await t.pumpAndSettle();
      await tap(t, find.byTooltip('Send message'));
      expect(api.upload, contains('filename="chat.png"'));
      expect(api.upload, contains('Hi there'));
      expect(api.upload, contains('name="product_id"'));
      expect(find.text('Photo sent'), findsOneWidget);
      expect(thread.draft.empty, isTrue);
    },
  );
  testWidgets(
    'Chat search, unread filter, reset, pagination and Back retain inbox',
    (t) async {
      final api = ChatApi();
      await api.app().launch(t, initialPath: '/shop/chat');
      final inbox = t.element(find.byType(ShopChatInbox));
      await capture(t, 'chat-inbox');
      expect(find.text('2 unread'), findsOneWidget);
      await search(t, 'none');
      expect(find.text('No conversations found.'), findsOneWidget);
      await tap(t, find.byTooltip('Clear chat search'));
      await search(t, 'Buyer');
      await tap(t, find.byType(MkFilterButton));
      await tap(t, find.text('Unread'));
      await button(t, 'Apply');
      expect(api.queries.last['filter'], 'unread');
      await tap(t, find.byType(MkFilterButton));
      await button(t, 'Reset');
      expect(api.queries.last['filter'], 'all');
      expect(api.queries.last['q'], 'Buyer');
      final list = find
          .descendant(
            of: find.byType(MkSearchList).last,
            matching: find.byType(Scrollable),
          )
          .first;
      final row = find.text('Buyer 23');
      await t.scrollUntilVisible(row, 360, scrollable: list);
      await t.pumpAndSettle();
      final offset = t.getTopLeft(row), reads = api.queries.length;
      expect(api.queries.last['offset'], '20');
      await t.tap(row);
      await t.pumpAndSettle();
      expect(path(t), '/shop/chat/${uid(23)}');
      await tap(t, find.byTooltip('Back'));
      expect(path(t), '/shop/chat');
      expect(t.element(find.byType(ShopChatInbox)), same(inbox));
      expect(t.getTopLeft(row), offset);
      expect(api.queries.length, reads);
      expect(find.byType(MkSearchField).hitTestable(), findsNothing);
      expect(find.byTooltip('Scroll to top'), findsOneWidget);
      final position = t.state<ScrollableState>(list).position;
      position.jumpTo(position.maxScrollExtent);
      await t.pumpAndSettle();
      expect(
        t.getBottomLeft(find.text('You\u2019re all caught up')).dy,
        lessThan(t.getTopLeft(find.byTooltip('Scroll to top')).dy),
      );
      await capture(t, 'chat-inbox-scrolled');
      await t.drag(list, const Offset(0, 145));
      await t.pumpAndSettle();
      expect(find.byType(MkSearchField).hitTestable(), findsOneWidget);
      expect(find.byType(MkFilterButton).hitTestable(), findsOneWidget);
      expect(find.text('Conversations').hitTestable(), findsNothing);
      await capture(t, 'chat-inbox-search-returned');
      await tap(t, find.byTooltip('Scroll to top'));
      expect(find.text('Alice Morgan').hitTestable(), findsOneWidget);
      expect(find.text('Conversations').hitTestable(), findsOneWidget);
      expect(find.byTooltip('Scroll to top'), findsNothing);
      expect(find.text('Buyer'), findsOneWidget);
      expect(api.queries.length, reads);
    },
  );
  testWidgets(
    'Profile and device Back retain conversation, draft, messages and product',
    (t) async {
      final api = ChatApi();
      await open(t, api);
      final origin = t.element(find.byType(ShopConversation));
      await capture(t, 'chat-conversation');
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is MkIcon &&
              w.semanticLabel == 'Seen' &&
              w.icon == MkIcons.checks,
        ),
        findsOneWidget,
      );
      expect(api.posts.single.$2, {'message_id': 4});
      await t.enterText(find.byType(EditableText), 'Saved conversation draft');
      await tap(t, find.byTooltip('Share product'));
      await tap(t, find.text('Rice'));
      await capture(t, 'chat-picker');
      await button(t, 'Attach product');
      await capture(t, 'chat-preview');
      await tap(t, find.byKey(const ValueKey('chat-customer')));
      expect(find.byType(ShopBuyerPage), findsOneWidget);
      await back(t);
      expect(t.element(find.byType(ShopConversation)), same(origin));
      expect(find.text('Saved conversation draft'), findsOneWidget);
      expect(find.text('Rice'), findsOneWidget);
      expect(api.loads, 1);
      await tap(t, find.byTooltip('Remove product'));
      expect(find.text('Rice'), findsNothing);
      await back(t);
      expect(find.text('2 unread'), findsNothing);
      await tap(t, find.text('Alice Morgan'));
      expect(find.text('Saved conversation draft'), findsOneWidget);
    },
  );
  testWidgets(
    'Quick replies append to drafts without sending and can be reused',
    (t) async {
      FlutterSecureStorage.setMockInitialValues({});
      final api = ChatApi();
      await open(t, api);
      final posts = api.posts.length;
      await t.enterText(find.byType(EditableText), 'Hello!');
      await tap(t, find.byTooltip('Attachments'));
      await tap(t, find.text('Quick replies'));
      await t.enterText(find.byType(EditableText).last, 'Ready for pickup');
      await tap(t, find.text('Save and insert'));
      expect(find.text('Hello! Ready for pickup'), findsOneWidget);
      await t.enterText(find.byType(EditableText), '');
      await tap(t, find.byTooltip('Attachments'));
      await tap(t, find.text('Quick replies'));
      await tap(t, find.text('Ready for pickup'));
      expect(find.text('Ready for pickup'), findsOneWidget);
      expect(api.posts.length, posts);
    },
  );
  testWidgets(
    'Message actions, attachments and keyboard keep the active thread',
    (t) async {
      final api = ChatApi();
      await open(t, api);
      await t.longPress(find.text('Hello shop'));
      await t.pumpAndSettle();
      expect(find.text('Copy message'), findsOneWidget);
      await tap(t, find.text('Report content'));
      await tap(t, find.text('Cancel'));
      expect(api.posts, hasLength(1));
      await tap(t, find.byTooltip('Attachments'));
      expect(find.text('Attach image'), findsOneWidget);
      expect(find.text('Quick replies'), findsOneWidget);
      await tap(t, find.text('Share product'));
      await button(t, 'Cancel');
      await t.enterText(find.byType(EditableText), 'Keep this message');
      addTearDown(t.view.resetViewInsets);
      t.view.viewInsets = const FakeViewPadding(bottom: 280);
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('workspace-bottom')), findsNothing);
      expect(find.text('Keep this message'), findsOneWidget);
      expect(find.byTooltip('Send message').hitTestable(), findsOneWidget);
    },
  );
  testWidgets('Picker cancel, paged search, failed send and idempotent retry', (
    t,
  ) async {
    final api = ChatApi();
    await open(t, api, width: 360);
    await tap(t, find.byTooltip('Share product'));
    await button(t, 'Cancel');
    await tap(t, find.byTooltip('Share product'));
    await search(t, 'Product');
    expect(api.products.last['q'], 'Product');
    final list = find
        .descendant(
          of: find.byType(MkSearchList).last,
          matching: find.byType(Scrollable),
        )
        .first;
    await t.scrollUntilVisible(find.text('Product 24'), 330, scrollable: list);
    await t.pumpAndSettle();
    expect(api.products.last['after_id'], '20');
    expect(find.byType(MkSearchField).hitTestable(), findsNothing);
    await tap(t, find.byTooltip('Scroll to top'));
    expect(find.text('Rice').hitTestable(), findsOneWidget);
    expect(find.text('Product'), findsOneWidget);
    expect(find.byTooltip('Scroll to top'), findsNothing);
    await t.scrollUntilVisible(find.text('Product 24'), 330, scrollable: list);
    await t.pumpAndSettle();
    await tap(t, find.text('Product 24'));
    await button(t, 'Attach product');
    await t.enterText(find.byType(EditableText), 'Price today');
    api.failed = true;
    await tap(t, find.byTooltip('Send message'));
    expect(find.text('Please retry.'), findsOneWidget);
    final sent = api.posts.last.$2;
    expect(sent['product_id'], 24);
    api.failed = false;
    await tap(t, find.text('Retry send'));
    expect(api.posts.last.$2, sent);
    expect(find.text('Price today'), findsOneWidget);
    expect(find.text('Product 24'), findsNothing);
  });
  testWidgets(
    'Telegram receipt retry and versioned AI handover update the inbox',
    (t) async {
      final api = ChatApi()..telegram = true;
      await open(t, api);
      await tap(t, find.text('Retry delivery'));
      expect(find.text('Sent to Telegram'), findsOneWidget);
      await tap(t, find.byKey(const ValueKey('chat-ai')));
      expect(api.posts.last.$2, {'mode': 'human', 'version': 7});
      await back(t);
      expect(find.text('Needs human'), findsOneWidget);
      await tap(t, find.byTooltip('Hand over all to AI'));
      expect(api.posts.last.$1, endsWith('/handoff-all'));
      expect(find.text('Needs human'), findsNothing);
    },
  );
  testWidgets('Read-only staff can read but cannot send or hand off', (
    t,
  ) async {
    final api = ChatApi();
    await open(t, api, staff: true);
    expect(find.byType(EditableText), findsNothing);
    expect(find.byType(Switch), findsNothing);
    await back(t);
    expect(find.byTooltip('Hand over all to AI'), findsNothing);
  });
  testWidgets('Disabled chat has no inbox or write actions', (t) async {
    final api = ChatApi()..enabled = false;
    await api.app().launch(t, initialPath: '/shop/chat');
    expect(find.text('Chat is currently unavailable.'), findsOneWidget);
    expect(api.queries, isEmpty);
    expect(api.posts, isEmpty);
  });
  testWidgets('Small Myanmar conversation and picker fit', (t) async {
    final api = ChatApi();
    await open(t, api, width: 320, language: 'my');
    await capture(t, 'chat-myanmar');
    await tap(t, find.byKey(const ValueKey('share-product')));
    await capture(t, 'chat-myanmar-picker');
    await back(t);
  });
  test('Image size and type validation reject invalid uploads and draft retries keep the same id', () async {
    expect(await chatImageType(base64Decode('c2hvcnQ=')), isNull);
    final draft = ChatDraft()..text = 'Hello';
    final id = draft.requestId;
    expect(draft.requestId, id);
    draft.text = 'Edited';
    expect(draft.requestId, isNot(id));
  });
}
