import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mkpos_mobile/core/ui/mk_ui.dart';
import 'package:mkpos_mobile/features/shop/orders.dart';
import 'package:mkpos_mobile/features/shop/order_controller.dart';
import 'package:mkpos_mobile/features/shop/order_documents.dart';
import 'package:mkpos_mobile/features/shop/shop_insights.dart';

import 'workspace_navigation_test.dart' as h;
import 'shop_menu_test.dart' show capture, path;
import 'shop_orders_test.dart' show back;
import 'shop_customers_test.dart' show buyer, search;
import 'purchase_test.dart' show tap, button;
import 'ui_fonts.dart';

OrderData report(Map<String, String> q) => {
  'currency': q['currency'] ?? 'MMK',
  'currencies': ['MMK', 'USD'],
  'timezone': 'Asia/Yangon',
  'date_from': q['date_from'] ?? '2026-10-01',
  'date_to': q['date_to'] ?? '2026-10-15',
  'previous_from': '2026-09-16',
  'previous_to': '2026-09-30',
  'summary': {
    'orders': 23,
    'completed_orders': 18,
    'sales': 286000,
    'completion_rate': 78.3,
    'refund_pending': 2000,
    'paid_order_value': 286000,
    'refunded': 8500,
    'new_buyers': 9,
    'returning_buyers': 7,
    'average_order_value': 15888.89,
    'repeat_purchase_rate': 43.8,
    'cancellation_rate': 8.7,
  },
  'previous': {
    'orders': 20,
    'completed_orders': 14,
    'sales': 240000,
    'completion_rate': 70,
    'refunded': 6000,
    'new_buyers': 8,
    'returning_buyers': 5,
  },
  'trend': [
    for (final (i, sale) in [
      8000,
      10000,
      14000,
      18000,
      9000,
      16000,
      14000,
      18000,
      21000,
      26000,
      34000,
      29000,
      24000,
      24000,
      21000,
    ].indexed)
      {
        'date': '2026-10-${(i + 1).toString().padLeft(2, '0')}',
        'sales': sale,
        'orders': sale > 30000
            ? 3
            : sale > 21000
            ? 2
            : 1,
      },
  ],
  'top_products': [
    for (final (i, name) in [
      'Premium Jasmine Rice',
      'Sunflower Cooking Oil',
      'Green Tea - Original',
      'Brown Rice',
    ].indexed)
      {
        'name': name,
        'sales': 168500 / (i + 1),
        'quantity': 45 - i,
        'unit_name': 'bag',
      },
  ],
  'prepaid': 12000,
  'outcomes': [
    {'status': 'completed', 'orders': 18},
    {'status': 'cancelled', 'orders': 2},
    {'status': 'pending', 'orders': 3},
  ],
  'origins': [
    {'name': 'storefront', 'orders': 15},
    {'name': 'marketplace', 'orders': 8},
  ],
  'fulfillment': [
    {'name': 'delivery', 'orders': 16},
    {'name': 'pickup', 'orders': 7},
  ],
  'buyers': [
    {'name': 'New buyers', 'buyers': 9},
    {'name': 'Returning buyers', 'buyers': 7},
  ],
  'segments': [
    {'name': 'One-time buyers', 'buyers': 9, 'spend': 190000},
    {'name': 'Repeat buyers', 'buyers': 7, 'spend': 96000},
  ],
  'follow_up': [
    {
      'customer_key': 'account:1',
      'name': 'Alice Morgan',
      'purchases': 4,
      'spend': 54000,
      'last_purchase': '2026-07-01 00:00:00',
    },
  ],
};

class Api {
  final requests = <Map<String, String>>[],
      reports = <Map<String, String>>[],
      puts = <String>[];
  bool fail = false;
  String? reply = 'Thank you Emma. We appreciate your support.';
  OrderData review(int id) => {
    'id': id,
    'customer_name': switch (id) {
      1 => 'Emma Wilson',
      2 => 'Daniel Lee',
      3 => 'Olivia Martin',
      _ => 'Buyer $id',
    },
    'rating': id == 2 ? 4 : 5,
    'created_at': '2026-10-15T06:00:00Z',
    'target_id': id == 1 ? 4 : 0,
    'product_name': id == 1 ? 'Premium Jasmine Rice' : null,
    'product_unit': '5 kg bag',
    'comment': id == 1
        ? 'Excellent quality and careful packing.'
        : id == 2
        ? null
        : 'Great products and fast delivery. Will shop again!',
    'reply': id == 3 ? reply : null,
    'replied_at': '2026-10-13T10:00:00Z',
  };
  h.Harness app({bool staff = false, String language = 'en'}) => h.Harness(
    role: staff ? 'staff' : 'owner',
    language: language,
    permissions: staff ? ['shop', 'ecommerce_orders'] : [],
    sellHandler: (r) async {
      final url = Uri.decodeComponent(r.url.path), q = r.url.queryParameters;
      if (url.endsWith('/report')) {
        reports.add(q);
        if (fail) return h.response({'message': 'Report failed.'}, 503);
        return h.response(report(q));
      }
      if (url.endsWith('/customers/account:1')) {
        return h.response({'customer': buyer(1), 'report': {}});
      }
      if (url.endsWith(reviewBase)) {
        requests.add(q);
        final offset = int.parse(q['offset']!), limit = int.parse(q['limit']!);
        final total = q['q'] == 'none'
            ? 0
            : q['q'] == 'Buyer'
            ? 61
            : 4;
        return h.response({
          'items': [
            for (int i = offset + 1; i <= total && i <= offset + limit; i++)
              review(i),
          ],
          'total': total,
        });
      }
      if (url.endsWith('/reply')) {
        expect(r.method, 'PUT');
        final body = jsonDecode(r.body);
        puts.add(body['reply']);
        if (fail) {
          return h.response({
            'message': 'Please check the reply.',
            'errors': {
              'reply': ['Please retry.'],
            },
          }, 422);
        }
        reply = body['reply'] == '' ? null : body['reply'];
        return h.response({
          'ok': true,
          'reply': reply,
          'replied_at': reply == null ? null : '2026-10-15 12:45:00',
        });
      }
      if (url.contains('$reviewBase/')) {
        return h.response(review(int.parse(url.split('/').last)));
      }
      return h.response({'items': [], 'total': 0});
    },
  );
}

class _TestPicker extends FilePickerPlatform {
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
    'Review editor retains the source and draft, saves and removes public replies',
    (t) async {
      final api = Api();
      await api.app().launch(t, initialPath: '/shop/reviews');
      final origin = t.element(find.byType(ShopReviewsPage));
      await capture(t, 'reviews');
      await button(t, 'Edit reply');
      expect(path(t), '/shop/reviews/3/edit');
      await capture(t, 'review-editor');
      expect(find.text('Your existing reply'), findsOneWidget);
      await t.enterText(find.byType(EditableText), '  Changed reply  ');
      api.fail = true;
      await button(t, 'Save reply');
      expect(find.text('Please retry.'), findsOneWidget);
      expect(find.text('  Changed reply  '), findsOneWidget);
      api.fail = false;
      await button(t, 'Save reply');
      expect(api.puts, ['Changed reply', 'Changed reply']);
      expect(find.text('Changed reply'), findsOneWidget);
      expect(t.element(find.byType(ShopReviewsPage)), same(origin));
      expect(api.requests, hasLength(1));
      await button(t, 'Edit reply');
      await t.enterText(find.byType(EditableText), '');
      await button(t, 'Save reply');
      expect(api.reply, isNull);
      expect(find.text('Edit reply'), findsNothing);
      await tap(t, find.text('Reply').first);
      await t.enterText(find.byType(EditableText), 'Thanks for reviewing!');
      await button(t, 'Save reply');
      expect(api.puts.last, 'Thanks for reviewing!');
      expect(find.text('Thanks for reviewing!'), findsOneWidget);
    },
  );
  testWidgets(
    'Review search, both filter shortcuts, clear, paging, Cancel and Back',
    (t) async {
      final api = Api();
      await api.app().launch(t, initialPath: '/shop/reviews');
      await search(t, 'none');
      expect(find.text('No reviews found'), findsOneWidget);
      await tap(t, find.byTooltip('Clear review search'));
      await tap(t, find.byTooltip('Review filters'));
      await tap(t, find.text('Product reviews'));
      await tap(t, find.text('★★★★☆'));
      await tap(t, find.text('With comment'));
      await tap(t, find.text('Last 7 days'));
      await tap(t, find.text('Lowest rating first'));
      await button(t, 'Apply');
      expect(api.requests.last, containsPair('rating', '4'));
      expect(api.requests.last['type'], 'product');
      expect(api.requests.last['content'], 'written');
      expect(api.requests.last['sort'], 'rating_low');
      expect(api.requests.last['date_from'], isNotEmpty);
      await tap(t, find.byType(MkFilterButton));
      await button(t, 'Reset');
      expect(api.requests.last['rating'], '');
      await search(t, 'Buyer');
      final row = find.text('Buyer 23');
      await t.scrollUntilVisible(
        row,
        370,
        scrollable: find
            .descendant(
              of: find.byType(MkSearchList).last,
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await t.pumpAndSettle();
      expect(api.requests.last['offset'], '20');
      final target = find.descendant(
        of: find.byKey(const ValueKey(23)),
        matching: find.text('Reply'),
      );
      await tap(t, target);
      await button(t, 'Cancel');
      final top = t.getTopLeft(row);
      final reads = api.requests.length;
      await t.tap(target);
      await t.pumpAndSettle();
      await back(t);
      expect(t.getTopLeft(row), top);
      expect(api.requests.length, reads);
      expect(find.text('Buyer', skipOffstage: false), findsOneWidget);
    },
  );
  testWidgets('Read-only access hides reply and rejects direct edit links', (
    t,
  ) async {
    final api = Api();
    await api.app(staff: true).launch(t, initialPath: '/shop/reviews/1/edit');
    expect(
      find.text('You do not have permission to reply to reviews.'),
      findsOneWidget,
    );
    await back(t);
    expect(find.text('Reply'), findsNothing);
    expect(find.text('Edit reply'), findsNothing);
    expect(api.puts, isEmpty);
  });
  testWidgets(
    'Shop dashboard reflows while keeping the selected view and data',
    (t) async {
      final api = Api();
      await api.app().launch(
        t,
        initialPath: '/shop/report',
        width: 1280,
        height: 800,
      );
      for (final width in [1280.0, 1024.0, 393.0, 360.0, 320.0, 1920.0]) {
        t.view.physicalSize = Size(width, 800);
        await t.pumpAndSettle();
        final sales = t.getRect(find.byTooltip('About Completed sales'));
        final orders = t.getRect(find.byTooltip('About Completed orders'));
        final completion = t.getRect(find.byTooltip('About Completion rate'));
        if (width >= 1024) {
          expect(completion.top, sales.top);
          expect(completion.left, greaterThan(orders.left));
        } else {
          expect(completion.top, greaterThan(sales.bottom));
          if (width == 320) expect(orders.top, greaterThan(sales.bottom));
        }
        await capture(t, 'dashboard-${width.toInt()}');
        expect(t.takeException(), isNull);
      }
      await tap(t, find.text('Show daily table'));
      t.view.physicalSize = const Size(393, 852);
      await t.pumpAndSettle();
      expect(find.text('2026-10-15'), findsOneWidget);
      expect(api.reports, hasLength(1));
    },
  );
  testWidgets(
    'Report comparisons, table, top products and follow-up restore report without reload',
    (t) async {
      final api = Api();
      await api.app().launch(t, initialPath: '/shop/report');
      expect(api.reports.single['analytics'], '1');
      final origin = t.element(find.byType(ShopReportPage));
      await capture(t, 'report');
      expect(find.text('+19.17%'), findsOneWidget);
      await tap(t, find.byTooltip('About Completed sales'));
      expect(find.textContaining('240,000 MMK'), findsOneWidget);
      await button(t, 'Done');
      expect(
        t.getSize(find.widgetWithText(TextButton, 'Show daily table')).height,
        greaterThanOrEqualTo(48),
      );
      await tap(t, find.text('Show daily table'));
      expect(find.text('2026-10-15'), findsOneWidget);
      await tap(t, find.text('Show chart'));
      await tap(t, find.text('View all'));
      expect(find.text('Brown Rice'), findsOneWidget);
      await tap(t, find.text('Show fewer'));
      expect(find.text('Brown Rice'), findsNothing);
      for (final key in [
        'outcomes',
        'origins',
        'buyers',
        'payments',
        'fulfillment',
        'segments',
      ]) {
        await tap(t, find.byKey(ValueKey('report-details-$key')));
      }
      await capture(t, 'report-details');
      await tap(t, find.text('Customer follow-up'));
      expect(find.text('Alice Morgan').hitTestable(), findsOneWidget);
      final top = t.getTopLeft(find.text('Alice Morgan'));
      await t.tap(find.text('Alice Morgan'));
      await t.pumpAndSettle();
      expect(find.byType(ShopBuyerPage), findsOneWidget);
      await back(t);
      expect(t.element(find.byType(ShopReportPage)), same(origin));
      expect(t.getTopLeft(find.text('Alice Morgan')), top);
      expect(api.reports, hasLength(1));
    },
  );
  testWidgets(
    'Report date presets, toolbar currency, error retention, retry and Reset',
    (t) async {
      final api = Api();
      await api.app().launch(t, initialPath: '/shop/report');
      await tap(t, find.byKey(const ValueKey('report-period')));
      await capture(t, 'report-filter');
      await tap(t, find.text('Last 7 days'));
      await button(t, 'Apply');
      final q = api.reports.last;
      expect(
        DateTime.parse(q['date_to']!)
            .difference(DateTime.parse(q['date_from']!))
            .inDays,
        6,
      );
      await tap(t, find.byKey(const ValueKey('report-currency-MMK')));
      api.fail = true;
      await tap(t, find.text('USD').last);
      expect(find.text('Showing the last loaded report.'), findsOneWidget);
      api.fail = false;
      await button(t, 'Retry report');
      expect(api.reports.last['currency'], 'USD');
      expect(find.text('286,000 USD'), findsWidgets);
      await tap(t, find.byType(MkFilterButton));
      await button(t, 'Reset');
      expect(api.reports.last['date_from'], '2026-10-01');
      expect(api.reports.last['currency'], 'MMK');
    },
  );
  testWidgets('First report failure can be retried before exporting', (
    t,
  ) async {
    final api = Api()..fail = true;
    await api.app().launch(t, initialPath: '/shop/report');
    expect(find.byTooltip('Export shop report'), findsNothing);
    api.fail = false;
    await button(t, 'Retry report');
    expect(api.reports, hasLength(2));
    expect(find.byTooltip('Export shop report'), findsOneWidget);
    expect(find.text('Overview'), findsOneWidget);
  });
  for (final route in ['reviews', 'report']) {
    testWidgets('$route export saves to phone with current filters', (t) async {
      final picker = _TestPicker(), previous = FilePickerPlatform.instance;
      FilePickerPlatform.instance = picker;
      addTearDown(() => FilePickerPlatform.instance = previous);
      final api = Api();
      await api.app().launch(t, initialPath: '/shop/$route');
      if (route == 'reviews') {
        await search(t, 'Buyer');
      }
      await tap(
        t,
        find.byTooltip(
          route == 'reviews' ? 'Export reviews' : 'Export shop report',
        ),
      );
      expect(picker.calls, 1);
      expect(
        picker.output,
        contains(route == 'reviews' ? 'Buyer 61' : 'Inactive repeat buyers'),
      );
      if (route == 'reviews') {
        expect(api.requests.last['offset'], '50');
        expect(api.requests.last['q'], 'Buyer');
      }
    });
    testWidgets('Narrow Myanmar dark $route', (t) async {
      await Api()
          .app(language: 'my')
          .launch(
            t,
            initialPath: '/shop/$route',
            width: 320,
            dark: true,
            scale: 1.3,
          );
      await capture(t, '$route-my');
      expect(t.takeException(), isNull);
    });
  }
  test(
    'Comparison and range boundaries, CSV escaping and report units',
    () async {
      expect(reportNumber(1200.10), '1,200.1');
      expect(reportNumber(0), '0');
      expect(reportChange(3, 0), isNull);
      expect(reportChange(75, 60, rate: true), 15);
      expect(validShopPeriod('2024-01-01', '2024-12-31'), isTrue);
      expect(validShopPeriod('2024-01-01', '2025-01-01'), isFalse);
      final csv = utf8.decode(shopReportCsv(report({})));
      expect(csv, contains('Previous period'));
      expect(csv, contains('2026-09-30'));
      expect(csv, contains('percent'));
      final bytes = await ordersCsv(
        {},
        (path) async => {
          'items': [
            {'id': 1, 'comment': '=SUM(1,2)'},
          ],
          'total': 1,
        },
        path: reviewBase,
      );
      expect(utf8.decode(bytes.bytes), contains("'=SUM"));
    },
  );
}
