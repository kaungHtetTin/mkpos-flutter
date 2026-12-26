import 'package:mkpos_mobile/features/workspace/workspace_shell.dart';

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:mkpos_mobile/core/ui/mk_ui.dart';
import 'package:mkpos_mobile/features/assistant/assistant.dart';
import 'package:mkpos_mobile/features/assistant/controller.dart';

import 'workspace_navigation_test.dart' as h;
import 'purchase_test.dart' show tap, button;
import 'ui_fonts.dart';

const thread = '3091ea0f-10bb-49fb-b259-13092a480101';
const proposal = 'b4dd0147-28d4-4930-82f5-21d8fb102401';
const config = {
  'enabled': true,
  'configured': true,
  'storage_ready': true,
  'weekly_usage': {
    'remaining': 37,
    'limit': 50,
    'resets_at': '2027-01-03T17:30:00Z',
  },
};
const assistant = {
  'id': 2,
  'role': 'assistant',
  'status': 'completed',
  'body': '**Sales** rose by 12%.\n\n[Open Products](#mkpos-screen=products) [Protected](#mkpos-screen=settings_security) [Other](#mkpos-screen=unknown)',
  'created_at': '2026-12-21T12:34:00Z',
};
final action = {
  'id': proposal,
  'operation': 'update_product',
  'status': 'pending',
  'requires_pin': true,
  'requires_goods_verification': true,
  'requires_payment_verification': true,
  'preview_hash': 'review1',
  'expires_at': '2099-01-01T00:00:00Z',
  'preview': {
    'items': [
      {
        'name': 'Jasmine tea',
        'before': {'price': 250},
        'after': {'price': 350},
      },
    ],
    'total': 1,
    'has_more': false,
  },
};

class Fixture {
  late final h.Harness app;
  final posts = <AiRow>[];
  bool fail = false, denied = false, queue = false;
  int polls = 0;
  AiRow history = {
    'items': [assistant],
  };
  AiRow? billing;
  AiRow review = action;
  String? client, created;
  Fixture({bool staff = false, String language = 'en'}) {
    app = h.Harness(
      role: staff ? 'staff' : 'owner',
      permissions: staff ? ['products'] : [],
      language: language,
      sellHandler: (r) async {
        final path = r.url.path;
        if (r.headers['content-type']?.startsWith('multipart/form-data') ==
            true) {
          return h.response({'items': []});
        }
        if (path.endsWith('/messages/2/report')) {
          return h.response({'id': 77});
        }
        if (path.endsWith('/config')) {
          return h.response({
            ...config,
            if (denied) 'subscription_access': {'allowed': false},
          });
        }
        if (path.endsWith('/conversations')) {
          if (r.method == 'POST') {
            created = jsonDecode(r.body)['id'];
            return h.response({});
          }
          return h.response({
            'items': [
              {
                'id': thread,
                'title': 'Weekly sales',
                'updated_at': '2026-12-21T12:12:00Z',
              },
            ],
            'has_more': false,
          });
        }
        if (path.contains('/purchase-drafts/')) {
          return h.response({
            'form': {
              'supplier_id': 13,
              'supplier_name': 'Golden Valley',
              'note': 'Invoice 55',
              'payment_method': 'Cash',
              'paid_amount': 0,
              'items': [
                {
                  'product_id': 20,
                  'product': {
                    'id': 20,
                    'name': 'Jasmine tea',
                    'base_unit': 'Bag',
                    'cost': 150,
                  },
                  'unit_name': 'Bag',
                  'quantity': 7,
                  'conversion_factor': 1,
                  'unit_cost': 150,
                },
              ],
            },
          });
        }
        if (path.contains('/actions/')) {
          if (r.method == 'GET') return h.response(review);
          posts.add(jsonDecode(r.body));
          return h.response({
            ...action,
            'status': path.endsWith('/confirm') ? 'completed' : 'cancelled',
            'result': {'modules': []},
          });
        }
        if (path.contains('/billing-requests/')) {
          if (r.method == 'GET') return h.response(billing!);
          posts.add(jsonDecode(r.body));
          return h.response({
            ...billing!,
            'status': path.endsWith('/validate') ? 'validated' : 'submitted',
            'revision': 2,
            'preview_hash': 'validated2',
          });
        }
        if (path.contains('/error-report-requests/')) {
          if (r.method == 'GET') {
            return h.response({
              'id': 42,
              'title': 'Cannot print',
              'description': 'Printer disconnected',
            });
          }
          posts.add(jsonDecode(r.body));
          return h.response({'id': 111, 'reference': 'ERR-000111'});
        }
        if (path.endsWith('/messages') &&
            r.url.queryParameters['before'] == '2') {
          return h.response({
            'items': [
              {
                'id': 1,
                'role': 'user',
                'client_id': thread,
                'body': 'Weekly overview',
                'status': 'failed',
              },
              assistant,
            ],
            'has_more': false,
          });
        }
        if (path.endsWith('/messages') && r.method == 'GET') {
          return h.response(history);
        }
        if (path.endsWith('/messages') || path.endsWith('/delivery')) {
          final polling = path.endsWith('/delivery');
          if (polling) {
            polls++;
            if (fail) return h.response({'items': [], 'sent': false});
          } else {
            final body = jsonDecode(r.body) as AiRow;
            posts.add(body);
            client = body['client_id'];
            if (fail) return h.response({'message': 'Connection lost'}, 503);
          }
          final pending = queue && !polling;
          return h.response({
            'items': [
              {
                'id': 1,
                'client_id': client,
                'role': 'user',
                'status': pending ? 'pending' : 'completed',
                'body': posts.last['body'],
              },
              if (!pending) assistant,
            ],
            'pending': pending,
            'status': pending ? 'pending' : 'completed',
          });
        }
        if (path.endsWith('/categories')) return h.response([]);
        if (path.endsWith('/price-types')) {
          return h.response({
            'items': ['Retail'],
            'rules': [],
          });
        }
        return h.response({'items': [], 'total': 0});
      },
    );
  }
  Future<void> launch(WidgetTester t, {double width = 393}) =>
      app.launch(t, initialPath: '/assistant', width: width);
  Future<void> open(WidgetTester t) async {
    await tap(t, find.byTooltip('Conversation history'));
    await tap(t, find.text('Weekly sales'));
  }
}

Future<void> capture(WidgetTester t, String name) async {
  if (Platform.environment['MKPOS_UI_SCREENSHOTS'] != '1') return;
  final root = t.renderObject<RenderRepaintBoundary>(
    find.byKey(const ValueKey('ui-audit-root')),
  );
  await t.runAsync(() async {
    final image = await root.toImage();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    await File(
      '../artifacts/flutter-device-setup/ui-review/assistant-$name.png',
    ).writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

void main() {
  useUiFonts();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  testWidgets(
    'A suggested question uses disclosure and preserves a cancelled draft',
    (t) async {
      final f = Fixture();
      await f.launch(t);
      await tap(t, find.text('Low stock'));
      expect(find.text('Agree and send'), findsOneWidget);
      await tap(t, find.text('Cancel'));
      expect(find.text('Which products are running low?'), findsOneWidget);
      expect(f.posts, isEmpty);
      await tap(t, find.text('Best sellers'));
      expect(find.text('Which products are running low?'), findsOneWidget);
    },
  );
  testWidgets('Report an AI reply only after confirmation', (t) async {
    final f = Fixture();
    await f.launch(t);
    await f.open(t);
    final flag = find.byTooltip('Report content');
    await tap(t, flag);
    await tap(t, find.text('Cancel'));
    expect(
      f.app.businessRequests.where((r) => r.url.path.endsWith('/report')),
      isEmpty,
    );
    await tap(t, flag);
    await tap(t, find.text('Report'));
    expect(
      f.app.businessRequests.where(
        (r) => r.method == 'POST' && r.url.path.endsWith('/messages/2/report'),
      ),
      hasLength(1),
    );
    expect(find.byTooltip('Content reported'), findsOneWidget);
  });
  testWidgets(
    'Owner intro, history, navigation and new chat preserve source state',
    (t) async {
      final f = Fixture();
      await f.launch(t);
      expect(find.text('Hi, I’m Wyne Wyne'), findsOneWidget);
      await capture(t, 'intro');
      await tap(t, find.byTooltip('Weekly usage'));
      expect(find.text('Resets Mon, Jan 4'), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await f.open(t);
      await t.enterText(find.byType(TextField), 'follow up');
      await t.pumpAndSettle();
      await capture(t, 'reply');
      await tap(t, find.byTooltip('Conversation history'));
      expect(find.text('Current chat'), findsOneWidget);
      await capture(t, 'history');
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await button(t, 'Open Products');
      expect(
        t.widget<WorkspaceShell>(find.byType(WorkspaceShell)).path,
        '/products',
      );
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(
        t.widget<WorkspaceShell>(find.byType(WorkspaceShell)).path,
        '/assistant',
      );
      expect(find.text('follow up'), findsOneWidget);
      await tap(t, find.byTooltip('Conversation history'));
      await button(t, 'New chat');
      expect(find.text('follow up'), findsNothing);
      expect(find.text('Hi, I’m Wyne Wyne'), findsOneWidget);
      expect(f.posts, isEmpty);
    },
  );
  testWidgets(
    'Send survives lost response, checks delivery and reuses request ID',
    (t) async {
      final f = Fixture()..fail = true;
      await f.launch(t);
      await t.enterText(find.byType(TextField), 'How are sales?');
      await tap(t, find.byTooltip('Send AI message'));
      await tap(t, find.text('Cancel'));
      expect(f.created, isNull);
      await tap(t, find.byTooltip('Send AI message'));
      await tap(t, find.text('Agree and send'));
      expect(f.polls, 1);
      expect(find.text('How are sales?'), findsOneWidget);
      expect(validUuid.hasMatch(f.created!), isTrue);
      f.fail = false;
      f.queue = true;
      await t.tap(find.byTooltip('Send AI message'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 250));
      expect(find.textContaining('is preparing a reply'), findsOneWidget);
      expect(
        t
            .widget<IconButton>(
              find.byWidgetPredicate(
                (w) => w is IconButton && w.tooltip == 'Send AI message',
              ),
            )
            .onPressed,
        isNull,
      );
      await t.pump(const Duration(seconds: 3));
      await t.pumpAndSettle();
      expect(f.posts, hasLength(2));
      expect(f.posts.first, f.posts.last);
      expect(f.posts.first['app'], 'business_mobile');
      expect(f.posts.first['language'], 'en');
      expect(f.polls, 2);
      expect(find.text('How are sales?'), findsOneWidget);
      expect(find.widgetWithText(MkButton, 'Open Products'), findsOneWidget);
    },
  );
  testWidgets(
    'Staff sees permitted links only, entitlement disables send and attachments',
    (t) async {
      final f = Fixture(staff: true)..denied = true;
      await f.launch(t, width: 340);
      expect(find.text('Business insights and checks'), findsNothing);
      for (final name in ['Attach image or product CSV', 'Send AI message']) {
        expect(
          t
              .widget<IconButton>(
                find.byWidgetPredicate(
                  (w) => w is IconButton && w.tooltip == name,
                ),
              )
              .onPressed,
          isNull,
        );
      }
      await f.open(t);
      expect(find.widgetWithText(MkButton, 'Protected'), findsNothing);
      expect(find.widgetWithText(MkButton, 'Open Products'), findsOneWidget);
      expect(find.widgetWithText(MkButton, 'Other'), findsNothing);
    },
  );
  testWidgets(
    'Owner reviews all changes, enters PIN and verifies payment and goods before posting',
    (t) async {
      final f = Fixture()
        ..history = {
          'items': [assistant],
          'actions': {
            'items': [action],
          },
        };
      await f.launch(t);
      await f.open(t);
      await button(t, 'Review');
      expect(
        t.widget<WorkspaceShell>(find.byType(WorkspaceShell)).path,
        '/assistant/actions/$proposal',
      );
      expect(find.text('250 → 350'), findsOneWidget);
      expect(f.posts, isEmpty);
      expect(
        t
            .widget<MkButton>(find.widgetWithText(MkButton, 'Confirm changes'))
            .onPressed,
        isNull,
      );
      await t.enterText(find.byType(TextField), '1234');
      await tap(t, find.textContaining('I verified'));
      await tap(t, find.textContaining('I confirmed'));
      await tap(t, find.textContaining('I reviewed this change'));
      await capture(t, 'review');
      await button(t, 'Confirm changes');
      expect(f.posts.single, {
        'preview_hash': 'review1',
        'reviewed_count': 1,
        'admin_pin': '1234',
        'verified_payment': true,
        'verified_goods_return': true,
      });
      await button(t, 'Done');
      expect(
        t.widget<WorkspaceShell>(find.byType(WorkspaceShell)).path,
        '/assistant',
      );
      expect(find.text('Completed'), findsOneWidget);
    },
  );
  testWidgets('Support contact is optional and submission is explicit', (
    t,
  ) async {
    final f = Fixture()
      ..history = {
        'items': [
          {
            ...assistant,
            'error_report_request': {'id': 42},
          },
        ],
      };
    await f.launch(t);
    await f.open(t);
    await button(t, 'Review support report');
    expect(find.text('Cannot print'), findsOneWidget);
    expect(f.posts, isEmpty);
    t.widget<MkSelect<String>>(find.byType(MkSelect<String>)).onChanged!(
      'skip',
    );
    await t.pumpAndSettle();
    await button(t, 'Submit report');
    expect(f.posts.single, {
      'contact_choice': 'skip',
      'contact_channel': null,
      'contact_value': null,
    });
    expect(find.textContaining('ERR-000111'), findsOneWidget);
    await tap(t, find.byTooltip('Back'));
    expect(
      t.widget<WorkspaceShell>(find.byType(WorkspaceShell)).path,
      '/assistant',
    );
  });
  testWidgets('Legacy billing proposals never open payment requests', (
    t,
  ) async {
    final bill = {
      'id': proposal,
      'status': 'validated',
      'revision': 1,
      'preview_hash': 'old',
      'expires_at': '2099-01-01T00:00:00Z',
      'subscription_plan_id': 1,
      'payment_method_id': 2,
      'image_message_id': 3,
      'options': {
        'plans': [
          {'id': 1, 'name': 'Yearly', 'price': 900, 'currency': 'MMK'},
        ],
        'payment_methods': [
          {'id': 2, 'provider': 'Bank', 'account_name': 'Office'},
        ],
        'images': [
          {'id': 3, 'name': 'Proof.png'},
        ],
      },
    };
    final f = Fixture()
      ..billing = bill
      ..history = {
        'items': [assistant],
        'billing_requests': [bill],
      };
    await f.launch(t);
    await f.open(t);
    expect(find.text('Review'), findsNothing);
    expect(find.text('Submit request'), findsNothing);
  });
  testWidgets(
    'Older messages merge once, retry reuses the saved ID and preserves another draft',
    (t) async {
      final f = Fixture()
        ..history = {
          'items': [assistant],
          'has_more': true,
          'next_before': 2,
        };
      await f.launch(t);
      await f.open(t);
      expect(find.text('Weekly overview'), findsOneWidget);
      expect(find.widgetWithText(MkButton, 'Open Products'), findsOneWidget);
      await t.enterText(find.byType(TextField), 'different question');
      await button(t, 'Retry message');
      await tap(t, find.text('Agree and send'));
      expect(f.posts.single['client_id'], thread);
      expect(f.posts.single['body'], 'Weekly overview');
      expect(find.text('different question'), findsOneWidget);
      expect(find.text('Retry message'), findsNothing);
    },
  );
  testWidgets('Myanmar phone layout at large text and dark theme', (t) async {
    final f = Fixture(language: 'my');
    await f.app.launch(
      t,
      initialPath: '/assistant',
      width: 320,
      dark: true,
      scale: 2,
    );
    expect(find.textContaining('ဝိုင်းဝိုင်း'), findsWidgets);
    expect(t.takeException(), isNull);
    await capture(t, 'myanmar');
  });
  testWidgets(
    'Attachment upload keeps the token on the API and sends multipart data',
    (t) async {
      final f = Fixture();
      await f.launch(t);
      final c = t.widget<AssistantPage>(find.byType(AssistantPage)).controller;
      for (final type in ['csv', 'image']) {
        final fileName = type == 'csv' ? 'products.csv' : 'receipt.png';
        final data = Uint8List.fromList(utf8.encode('Product,Price'));
        final result = await t.runAsync(() async {
          try {
            return await c.api.sendAssistantFile(
              '$conversations/$thread/messages',
              type,
              fileName,
              data,
              {
                'body': 'Review this',
                'client_id': thread,
                'language': 'en',
                'app': 'business_mobile',
              },
            );
          } catch (_) {
            return null;
          }
        });
        expect(result, isNotNull);
        final request = f.app.businessRequests.last;
        expect(request.headers['Authorization'], 'Bearer fixture');
        expect(
          request.headers['content-type'],
          startsWith('multipart/form-data'),
        );
        expect(request.body, contains('name="$type"; filename="$fileName"'));
        expect(request.body, contains('business_mobile'));
      }
    },
  );
  testWidgets('A linked settings form returns directly to the same chat', (
    t,
  ) async {
    final f = Fixture()
      ..history = {
        'items': [
          {
            ...assistant,
            'body': '[Receipt settings](#mkpos-screen=settings_receipt)',
          },
        ],
      };
    await f.launch(t);
    await f.open(t);
    await button(t, 'Receipt settings');
    expect(
      t.widget<WorkspaceShell>(find.byType(WorkspaceShell)).path,
      '/settings/receipt',
    );
    await tap(t, find.byTooltip('Back'));
    expect(
      t.widget<WorkspaceShell>(find.byType(WorkspaceShell)).path,
      '/assistant',
    );
    expect(find.widgetWithText(MkButton, 'Receipt settings'), findsOneWidget);
  });

  testWidgets(
    'Completed invoice proposal opens an editable purchase without posting it',
    (t) async {
      final completed = {
        ...action,
        'operation': 'create_purchase_draft',
        'status': 'completed',
        'result': {'purchase_draft_id': proposal},
      };
      final f = Fixture()
        ..review = completed
        ..history = {
          'items': [assistant],
          'actions': {
            'items': [completed],
          },
        };
      await f.launch(t);
      await f.open(t);
      await button(t, 'Review');
      await button(t, 'Open purchase draft');
      expect(
        t.widget<WorkspaceShell>(find.byType(WorkspaceShell)).path,
        '/purchases/new',
      );
      expect(find.text('Golden Valley'), findsOneWidget);
      expect(f.app.businessRequests.where((r) => r.method != 'GET'), isEmpty);
      await tap(t, find.byTooltip('Back'));
      expect(find.text('Open purchase draft'), findsOneWidget);
    },
  );
  testWidgets(
    'Leaving a proposal never submits, cancel is explicit and needs no PIN',
    (t) async {
      final f = Fixture()
        ..history = {
          'items': [assistant],
          'actions': {
            'items': [action],
          },
        };
      await f.launch(t);
      await f.open(t);
      await button(t, 'Review');
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(f.posts, isEmpty);
      await button(t, 'Review');
      await button(t, 'Cancel proposal');
      expect(f.posts.single, isEmpty);
      expect(find.text('Cancelled'), findsOneWidget);
      await button(t, 'Done');
      expect(find.text('Cancelled'), findsOneWidget);
    },
  );
}
