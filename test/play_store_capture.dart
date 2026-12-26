// Run separately with MKPOS_UI_SCREENSHOTS=1 and flutter test test/play_store_capture.dart.
import 'dart:io';
import 'dart:async';
import 'dart:ui' as ui;
import 'dart:typed_data';

import 'package:flutter/rendering.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mkpos_mobile/features/sell/sell_products_screen.dart';
import 'package:mkpos_mobile/features/workspace/workspace_shell.dart';

import 'workspace_navigation_test.dart' as h;
import 'ui_fonts.dart';

import 'package:image/image.dart' as png;

import 'offline_test.dart' show Store;

import 'package:mkpos_mobile/features/workspace/assistant_shortcut.dart';

const root = '../playstore';
const names = [
  'Butter Croissant',
  'Iced Matcha',
  'Choco Donut',
  'Iced Latte',
  'Berry Cake',
  'Blueberry Muffin',
  'Orange Juice',
  'Sourdough',
  'Macarons',
  'Cappuccino',
  'Choco Cookie',
  'Egg Tart',
  'Chocolate Cake',
  'Berry Milk',
  'Cinnamon Roll',
  'Lemon Cake',
];
const prices = [
  4500,
  6500,
  3500,
  5500,
  7000,
  4000,
  4500,
  8500,
  6000,
  5000,
  3000,
  3500,
  6500,
  5000,
  4500,
  5800,
];
final items = [
  for (int i = 0; i < names.length; i++)
    <String, dynamic>{
      'id': i + 1,
      'sku': 'BC-${101 + i}',
      'name': names[i],
      'price': prices[i],
      'cost': (prices[i] * .6).round(),
      'stock': [
        24,
        32,
        16,
        28,
        14,
        19,
        35,
        12,
        18,
        24,
        28,
        4,
        26,
        3,
        21,
        29,
      ][i],
      'base_unit': [1, 3, 6, 9, 13].contains(i) ? 'Cup' : 'Pc',
      'category': [1, 3, 6, 9, 13].contains(i) ? 'Drinks' : 'Bakery',
      'low_stock_threshold': 5,
      'purchase_conversion_factor': 1,
      'photo_url': '/products/${i + 1}/photo',
      'prices': [
        {'name': 'Retail', 'price': prices[i]},
      ],
    },
];

// The real Flutter NetworkImage pipeline receives only bundled demo JPEGs.
class _Photos implements HttpClient {
  @override
  Future<HttpClientRequest> getUrl(Uri uri) async {
    final id = int.parse(
      RegExp(r'/products/(\d+)/photo$').firstMatch(uri.path)![1]!,
    );
    return _Request(File('$root/product-photos/$id.jpg').readAsBytesSync());
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Headers implements HttpHeaders {
  @override
  void add(String name, Object value, {bool preserveHeaderCase = false}) {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Request implements HttpClientRequest {
  _Request(this.bytes);
  final Uint8List bytes;
  @override
  HttpHeaders get headers => _Headers();
  @override
  Future<HttpClientResponse> close() async => _Response(bytes);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Response extends Stream<List<int>> implements HttpClientResponse {
  _Response(this.bytes);
  final Uint8List bytes;
  @override
  int get statusCode => 200;
  @override
  int get contentLength => bytes.length;
  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;
  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int>)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) => Stream<List<int>>.value(bytes).listen(
    onData,
    onError: onError,
    onDone: onDone,
    cancelOnError: cancelOnError,
  );
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const trend = [268000, 325000, 308500, 417000, 389500, 528500];
Map<String, dynamic> summary() => {
  'sales_total': 528500,
  'sales_count': 57,
  'cash_total': 505000,
  'credit_total': 23500,
  'profit_estimate': 211400,
  'expense_total': 36000,
  'current_accounts': {
    'receivable_total': 96500,
    'supplier_payable_total': 142000,
    'payable_total': 142000,
    'supplier_credit_total': 25000,
  },
  'sales_trends': {
    for (final period in ['month', 'week', 'day'])
      period: {
        'label': 'December',
        'items': [
          for (final (i, total) in trend.indexed)
            {'label': '${i + 20}', 'total': total},
        ],
      },
  },
  'top_products': [
    for (int i = 0; i < 4; i++)
      {
        'id': i + 1,
        'product_name': names[i],
        'quantity': 22 - i * 3,
        'total': (22 - i * 3) * prices[i],
        'category': items[i]['category'],
        'sku': items[i]['sku'],
        'sale_count': 12 - i,
      },
  ],
  'payment_methods': [
    for (final p in [
      ('Cash', 289000, 32),
      ('KPay', 216000, 22),
      ('Credit', 23500, 3),
    ])
      {
        'payment_method': p.$1,
        'paid_total': p.$1 == 'Credit' ? 0 : p.$2,
        'total': p.$2,
        'count': p.$3,
      },
  ],
};

h.Harness fixture(String language) {
  final app = h.Harness(
    language: language,
    sellHandler: (r) async {
      final p = r.url.path;
      if (p.endsWith('/products/summary')) {
        return h.response({
          'total_products': 16,
          'low_stock': 2,
          'out_of_stock': 0,
          'total_stock': 333,
        });
      }
      if (p.endsWith('/products')) {
        return h.response({'items': items, 'total': 16});
      }
      if (p.endsWith('/price-types')) {
        return h.response({
          'items': ['Retail'],
          'rules': [],
        });
      }
      if (p.endsWith('/categories')) return h.response(['Bakery', 'Drinks']);
      if (p.endsWith('/settings')) {
        return h.response({
          'shop_name': 'Bloom Cafe',
          'currency': 'Ks',
          'payment_methods': 'Cash,KPay,Credit',
        });
      }
      if (p.endsWith('/reports/summary')) return h.response(summary());
      if (p.endsWith('/order-notifications')) {
        return h.response({'action_required_count': 4});
      }
      if (p.endsWith('/chat/config')) return h.response({'enabled': true});
      if (p.endsWith('/orders')) return h.response({'total': 4, 'items': []});
      if (p.endsWith('/chat/unread')) return h.response({'unread_count': 0});
      if (p.endsWith('/expenses/summary')) {
        return h.response({'today_total': 36000, 'month_total': 185000});
      }
      return h.response({'items': [], 'total': 0});
    },
  );
  app.account['business']['name'] = 'Bloom Cafe';
  return app;
}

Future<void> capture(WidgetTester t, String path) async {
  await t.pumpAndSettle();
  await t.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 400)),
  );
  await t.pumpAndSettle();
  final boundary = t.renderObject<RenderRepaintBoundary>(
    find.byKey(const ValueKey('ui-audit-root')),
  );
  await t.runAsync(() async {
    final shot = await boundary.toImage(pixelRatio: 2.5);
    final data = await shot.toByteData(format: ui.ImageByteFormat.rawRgba);
    final file = File('$root/screenshots/$path.png');
    file.parent.createSync(recursive: true);
    await file.writeAsBytes(
      png.encodePng(
        png.Image.fromBytes(
          width: shot.width,
          height: shot.height,
          bytes: data!.buffer,
          numChannels: 4,
        ).convert(numChannels: 3),
        level: 4,
      ),
    );
    shot.dispose();
  });
}

void main() {
  useUiFonts();
  for (final lang in ['en', 'my']) {
    testWidgets('Store photography $lang', (t) async {
      FlutterSecureStorage.setMockInitialValues({});
      debugNetworkImageHttpClientProvider = () => _Photos();
      addTearDown(() => debugNetworkImageHttpClientProvider = null);
      final app = fixture(lang);
      await app.launch(t, width: 432, height: 768, offlineStore: Store());
      t.view.devicePixelRatio = 2.5;
      t.view.physicalSize = const Size(1080, 1920);
      await t.pumpAndSettle();
      final c = t
          .widget<SellProductsScreen>(find.byType(SellProductsScreen))
          .controller;
      final router = GoRouter.of(t.element(find.byType(WorkspaceShell)));
      await c.workspace.assistantShortcut.select(AssistantPlacement.hidden);
      c.local?.catalog.addEntries(
        items.map((row) => MapEntry(row['id'] as int, row)),
      );
      await c.workspace.preferences.update(useGrid: true);
      await t.pumpAndSettle();
      await t.drag(
        find.byKey(const PageStorageKey('sell-products-scroll')),
        const Offset(0, -145),
      );
      await t.pumpAndSettle();
      await capture(t, '$lang/01-sell');
      await t.drag(
        find.byKey(const PageStorageKey('sell-products-scroll')),
        const Offset(0, 490),
      );
      await t.pumpAndSettle();
      await c.workspace.preferences.update(useGrid: false);
      c.add(items[0]);
      c.add(items[0]);
      c.add(items[1]);
      c.add(items[3]);
      await capture(t, '$lang/02-basket');
      router.push('/sell/cart');
      await capture(t, '$lang/03-cart');
      router.push('/sell/checkout');
      await t.pumpAndSettle();
      c.payment(paid: '30000');
      await capture(t, '$lang/04-checkout');
      router.go('/products');
      await capture(t, '$lang/05-inventory');
      router.go('/reports/overview');
      await capture(t, '$lang/06-overview');
      router.go('/reports');
      await t.pumpAndSettle();
      final bar = find.byKey(const ValueKey('trend-month-0'));
      if (bar.evaluate().isNotEmpty) {
        await Scrollable.ensureVisible(t.element(bar), alignment: .39);
        await t.pumpAndSettle();
      }
      await capture(t, '$lang/07-reports');
      router.go('/shop');
      await capture(t, '$lang/08-shop');
      expect(t.takeException(), isNull);
    });
  }
}
