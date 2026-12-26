import 'package:http/http.dart' as http;
import 'package:file_picker/file_picker.dart';

import 'dart:typed_data';

import 'ui_fonts.dart';

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mkpos_mobile/core/ui/mk_ui.dart' show MkSearchField;

import 'workspace_navigation_test.dart' as h;
import 'purchase_test.dart' show tap, button;

class _CsvPicker extends FilePickerPlatform {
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
  Future<void> capture(WidgetTester t, String name) async {
    if (Platform.environment['MKPOS_UI_SCREENSHOTS'] != '1') return;
    final boundary = t.renderObject<RenderRepaintBoundary>(
      find.byKey(const ValueKey('ui-audit-root')),
    );
    await t.runAsync(() async {
      final image = await boundary.toImage();
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      await File(
        '../artifacts/flutter-device-setup/ui-review/finance-$name.png',
      ).writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
  }

  final writes = <Map>[];
  const product = {
    'id': 4,
    'product_name': 'Green tea',
    'quantity': 3,
    'total': 15000,
    'category': 'Tea',
    'sku': 'GT',
    'sale_count': 1,
  };
  const expense = {
    'id': 7,
    'title': 'Fuel',
    'category': 'Transport',
    'amount': 2000,
    'expense_date': '2026-12-22',
    'payment_method': 'Cash',
  };
  h.Harness fixture({Map<String, Object?> reportOverrides = const {}}) {
    writes.clear();
    return h.Harness(
      sellHandler: (r) async {
        final p = r.url.path;
        if (r.method != 'GET') {
          writes.add({
            'path': p,
            'method': r.method,
            ...jsonDecode(r.body) as Map,
          });
          return h.response({'id': 7});
        }
        if (p.endsWith('/settings')) return h.response({});
        if (p.endsWith('/expenses/summary')) {
          return h.response({'today_total': 2000, 'month_total': 14000});
        }
        if (p.endsWith('/expenses/7')) return h.response(expense);
        if (p.endsWith('/expenses')) {
          return h.response({
            'items': [expense],
            'total': 1,
          });
        }
        if (p.endsWith('/reports/summary.csv')) {
          return http.Response(
            'Sales,15000',
            200,
            headers: {'content-type': 'text/csv'},
          );
        }
        if (p.endsWith('/products/summary')) {
          return h.response({'low_stock': 7});
        }
        if (p.endsWith('/shop-admin/orders')) {
          return h.response({'items': [], 'total': 4});
        }
        if (p.endsWith('/reports/summary')) {
          return h.response({
            'sales_total': 15000,
            'sales_count': 1,
            'cash_total': 12000,
            'credit_total': 3000,
            'profit_estimate': 6000,
            'expense_total': 2000,
            'current_accounts': {
              'receivable_total': 3000,
              'supplier_payable_total': 4000,
              'payable_total': 2000,
              'supplier_credit_total': 1200,
            },
            'top_products': [product],
            'sales_trends': {
              'month': {
                'label': 'December',
                'items': [
                  {'label': '1', 'total': 10000},
                  {'label': '2', 'total': 5000},
                ],
              },
            },
            'payment_methods': [
              {
                'payment_method': 'Cash',
                'paid_total': 12000,
                'total': 15000,
                'count': 1,
              },
            ],
            ...reportOverrides,
          });
        }
        if (p.endsWith('/reports/products')) {
          return h.response({
            'items': [product],
            'total': 1,
            'categories': ['Tea'],
            'summary': {'product_count': 1, 'quantity': 3, 'total': 15000},
          });
        }
        for (final k in ['customer', 'supplier']) {
          final payment = {
            'id': 7,
            '${k}_id': 3,
            '${k}_name': k == 'customer' ? 'Hla Hla' : 'ABC Trading',
            'amount': 5000,
            'created_at': '2026-12-23',
            'direction': k == 'customer'
                ? 'customer_to_shop'
                : 'shop_to_supplier',
            'payment_method': 'Cash',
          };
          if (p.endsWith('/$k-payments/7')) return h.response(payment);
          if (p.endsWith('/$k-payments')) {
            return h.response({
              'items': [payment],
              'total': 1,
              'summary': {'incoming': 5000, 'outgoing': 0},
            });
          }
          if (p.endsWith('/${k}s')) {
            return h.response({
              'items': [
                {'id': 9, 'name': 'Evergreen', 'balance': 1000},
              ],
              'total': 1,
            });
          }
        }
        return h.response({'items': [], 'total': 0});
      },
    );
  }

  testWidgets(
    'Expenses reset closes filters, validates and saves a new entry',
    (t) async {
      final app = fixture();
      await app.launch(t, width: 360);
      await h.drawerTo(t, 'expenses');
      await capture(t, 'expenses');
      expect(find.text('Fuel'), findsOneWidget);
      await tap(t, find.byTooltip('Filter expenses'));
      expect(find.widgetWithText(ChoiceChip, 'Today'), findsOneWidget);
      await capture(t, 'filter-dates');
      await tap(t, find.text('Custom range'));
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(
        t.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Today')).selected,
        isTrue,
      );
      await tap(t, find.text('Last 7 days'));
      await tap(t, find.text('KPay').last);
      await capture(t, 'filter-methods');
      await tap(t, find.text('Transport').last);
      await button(t, 'Apply');
      final query = app.businessRequests.last.url.queryParameters;
      expect(query['category'], 'Transport');
      expect(query['payment_method'], 'KPay');
      expect(query['date_from'], isNot(query['date_to']));
      await tap(t, find.byTooltip('Filter expenses'));
      await button(t, 'Reset');
      expect(find.text('Apply'), findsNothing);
      await tap(t, find.byTooltip('New expense'));
      await capture(t, 'new');
      expect(find.text('Expense details'), findsOneWidget);
      expect(find.text('Payment'), findsOneWidget);
      await tap(t, find.text('Cash').last);
      await tap(t, find.text('KPay').last);
      await button(t, 'Save expense');
      expect(writes, isEmpty);
      for (final e in {'title': 'Bus', 'amount': '800'}.entries) {
        await t.enterText(find.byKey(ValueKey('finance-${e.key}')), e.value);
      }
      await button(t, 'Save expense');
      expect(writes.single['amount'], 800);
      expect(writes.single['payment_method'], 'KPay');
      expect(h.route(t), '/expenses');
    },
  );
  testWidgets('Cancel and Back discard expense drafts without writing', (
    t,
  ) async {
    await fixture().launch(t, width: 320, scale: 2);
    await h.drawerTo(t, 'expenses');
    for (final cancel in [true, false]) {
      await tap(t, find.byTooltip('New expense'));
      await t.enterText(find.byKey(const ValueKey('finance-title')), 'Draft');
      if (cancel) {
        await button(t, 'Cancel');
      } else {
        await t.binding.handlePopRoute();
        await t.pumpAndSettle();
      }
      expect(find.text('Unsaved changes'), findsOneWidget);
      await tap(t, find.text('Discard'));
      expect(h.route(t), '/expenses');
      expect(writes, isEmpty);
    }
  });
  testWidgets('Delete expense requires confirmation', (t) async {
    await fixture().launch(t);
    await h.drawerTo(t, 'expenses');
    await tap(t, find.byTooltip('Actions for Fuel'));
    await tap(t, find.text('Delete expense'));
    expect(writes, isEmpty);
    await button(t, 'Delete');
    expect(writes.single['method'], 'DELETE');
  });
  testWidgets(
    'Transaction tabs retain search, filters and scroll without reloading',
    (t) async {
      final app = fixture();
      await app.launch(t, width: 360, height: 520);
      await h.drawerTo(t, 'transactions');
      final bar = find.byType(TabBar);
      expect(t.widget<TabBar>(bar).indicatorSize, TabBarIndicatorSize.tab);
      int current() => DefaultTabController.of(t.element(bar)).index;
      expect(current(), 0);
      await t.enterText(find.byType(EditableText).last, 'Hla');
      await t.pump(const Duration(milliseconds: 350));
      await t.pumpAndSettle();
      await tap(t, find.byTooltip('Filter transactions'));
      await tap(t, find.text('KPay').last);
      await button(t, 'Apply');
      final list = find.byKey(const PageStorageKey('customer-payments'));
      final controller = t.widget<ListView>(list).controller!;
      await t.drag(list, const Offset(0, -90));
      await t.pumpAndSettle();
      final offset = controller.offset;
      expect(offset, greaterThan(0));
      await tap(t, find.text('Suppliers'));
      expect(current(), 1);
      expect(find.text('Hla'), findsNothing);
      final requests = app.businessRequests.length;
      await tap(t, find.text('Customers'));
      expect(current(), 0);
      expect(t.widget<ListView>(list).controller, same(controller));
      expect(controller.offset, offset);
      expect(find.byType(MkSearchField).hitTestable(), findsNothing);
      await t.drag(list, const Offset(0, 86));
      await t.pumpAndSettle();
      expect(find.text('Hla'), findsOneWidget);
      expect(app.businessRequests.length, requests);
      await tap(t, find.byTooltip('Filter transactions'));
      expect(
        t
            .widget<RadioGroup<String>>(
              find
                  .ancestor(
                    of: find.text('KPay'),
                    matching: find.byType(RadioGroup<String>),
                  )
                  .last,
            )
            .groupValue,
        'KPay',
      );
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(current(), 0);
    },
  );
  for (final supplier in [false, true]) {
    testWidgets('Change payment account and retain tab, supplier=$supplier', (
      t,
    ) async {
      await fixture().launch(t, width: 360);
      await h.drawerTo(t, 'transactions');
      expect(find.text('Hla Hla'), findsOneWidget);
      if (supplier) await tap(t, find.text('Suppliers'));
      final name = supplier ? 'ABC Trading' : 'Hla Hla';
      await capture(t, supplier ? 'suppliers' : 'customers');
      await tap(t, find.text(name));
      expect(find.text('Payment details'), findsOneWidget);
      await tap(t, find.text('Edit payment'));
      await capture(t, 'edit');
      await button(t, 'Change account');
      await tap(t, find.text('Evergreen'));
      await button(t, 'Save changes');
      expect(writes.single[supplier ? 'supplier_id' : 'customer_id'], 9);
      expect(find.text(name), findsOneWidget);
      expect(h.route(t), '/transactions');
    });
  }
  testWidgets(
    'Reports save CSV and return from product sales without refetching',
    (t) async {
      final app = fixture();
      final old = FilePickerPlatform.instance, picker = _CsvPicker();
      FilePickerPlatform.instance = picker;
      addTearDown(() => FilePickerPlatform.instance = old);
      await app.launch(t, width: 360);
      await h.bottomTo(t, 'reports');
      await capture(t, 'reports');
      await tap(t, find.byTooltip('Export CSV'));
      expect(picker.output, 'Sales,15000');
      await button(t, 'See more');
      await capture(t, 'products');
      expect(find.text('Green tea'), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(h.route(t), '/reports');
      expect(
        app.businessRequests.where(
          (r) => r.url.path.endsWith('/reports/summary'),
        ),
        hasLength(1),
      );
    },
  );
  testWidgets(
    'Report dashboard groups actions and cash at tablet and desktop widths',
    (t) async {
      final app = fixture(
        reportOverrides: const {
          'sales_total': 15428300,
          'sales_count': 14,
          'cash_total': 14722300,
          'credit_total': 706000,
          'profit_estimate': 4753050,
          'expense_total': 0,
          'cash_movement': {
            'sales_received': 14722300,
            'net_movement': 14722300,
            'expected_cash_drawer': 14722300,
          },
        },
      );
      await app.launch(t, initialPath: '/reports', width: 1280, height: 800);
      for (final width in [1280.0, 1024.0, 1920.0, 393.0]) {
        t.view.physicalSize = Size(width, 800);
        await t.pumpAndSettle();
        final cash = t.getRect(find.text('Sales received').first);
        final actions = t.getRect(find.text('Compare periods'));
        final foc = t.getRect(find.text('FOC issued'));
        final paid = t.getRect(find.text('Paid during purchases').last);
        if (width >= 1024) {
          expect(cash.top - actions.bottom, inInclusiveRange(0, 150));
          expect(foc.left, greaterThan(cash.right));
          expect(paid.left, greaterThan(cash.right));
          expect(
            foc.top,
            lessThan(t.getRect(find.text('Expected drawer')).bottom),
          );
        } else {
          expect(foc.top, greaterThan(cash.bottom));
        }
        await capture(t, 'dashboard-${width.toInt()}');
        expect(t.takeException(), isNull);
      }
      expect(
        app.businessRequests.where(
          (r) => r.url.path.endsWith('/reports/summary'),
        ),
        hasLength(1),
      );
    },
  );

  testWidgets('Finance layouts at double text scale', (t) async {
    await fixture().launch(t, width: 320, height: 550, scale: 2);
    await h.bottomTo(t, 'reports');
    await h.drawerTo(t, 'expenses');
    await h.drawerTo(t, 'transactions');
  });

  testWidgets('Expense export and edit preserve the active search', (t) async {
    final app = fixture();
    final old = FilePickerPlatform.instance, picker = _CsvPicker();
    FilePickerPlatform.instance = picker;
    addTearDown(() => FilePickerPlatform.instance = old);
    await app.launch(t);
    await h.drawerTo(t, 'expenses');
    await t.enterText(find.byType(EditableText).last, 'Fuel');
    await t.pump(const Duration(milliseconds: 350));
    await t.pumpAndSettle();
    await tap(t, find.byTooltip('Export CSV'));
    expect(picker.output, contains('Transport'));
    expect(app.businessRequests.last.url.queryParameters['q'], 'Fuel');
    await tap(t, find.byTooltip('Actions for Fuel'));
    await tap(t, find.text('Edit expense'));
    await capture(t, 'edit-expense');
    expect(find.text('Expense details'), findsOneWidget);
    expect(find.text('Payment'), findsOneWidget);
    await t.enterText(find.byKey(const ValueKey('finance-amount')), '3000');
    await button(t, 'Save changes');
    expect(writes.single['method'], 'PUT');
    expect(writes.single['amount'], 3000);
    expect(
      t.widget<EditableText>(find.byType(EditableText).last).controller.text,
      'Fuel',
    );
  });
  testWidgets(
    'Owner dashboard reuses the report, shows live counts and restores chart selection',
    (t) async {
      final app = fixture();
      await app.launch(t, width: 360);
      await h.bottomTo(t, 'reports');
      await tap(t, find.byKey(const ValueKey('business-overview')));
      expect(find.text('Current status'), findsOneWidget);
      expect(find.text('7'), findsOneWidget);
      expect(find.text('Pending orders'), findsOneWidget);
      expect(find.text('4'), findsOneWidget);
      expect(find.text('Change in amount'), findsNWidgets(3));
      expect(
        app.businessRequests.where(
          (r) => r.url.path.endsWith('/reports/summary'),
        ),
        hasLength(2),
      );
      expect(
        app.businessRequests
            .where((r) => r.url.path.endsWith('/shop-admin/orders'))
            .single
            .url
            .queryParameters['status'],
        'pending',
      );
      await capture(t, 'overview');
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(h.route(t), '/reports');
      await tap(t, find.byKey(const ValueKey('trend-month-1')));
      expect(
        t
            .widget<Semantics>(
              find
                  .ancestor(
                    of: find.byKey(const ValueKey('trend-month-1')),
                    matching: find.byType(Semantics),
                  )
                  .first,
            )
            .properties
            .selected,
        isTrue,
      );
      await capture(t, 'trend');
      await tap(t, find.byKey(const ValueKey('trend-month-1')));
      expect(
        app.businessRequests.where(
          (r) => r.url.path.endsWith('/reports/summary'),
        ),
        hasLength(2),
      );
    },
  );
  testWidgets('A staff member cannot open the owner dashboard directly', (
    t,
  ) async {
    final app = h.Harness(role: 'staff', permissions: ['reports']);
    await app.launch(t, initialPath: '/reports/overview');
    expect(h.route(t), '/reports');
    expect(find.byKey(const ValueKey('business-overview')), findsNothing);
    expect(
      app.businessRequests.where(
        (r) => r.url.path.endsWith('/shop-admin/orders'),
      ),
      isEmpty,
    );
  });
  testWidgets('Compare dates without changing report period', (t) async {
    final app = fixture();
    await app.launch(t);
    await h.bottomTo(t, 'reports');
    await tap(t, find.text('Yesterday'));
    final now = app.businessRequests.last.url.queryParameters['start']!;
    await tap(t, find.text('Compare periods'));
    final previous = app.businessRequests.last.url.queryParameters;
    expect(
      DateTime.parse(now).difference(DateTime.parse(previous['start']!)).inDays,
      1,
    );
    expect(previous['start'], previous['end']);
    expect(find.text('Previous period'), findsWidgets);
    await tap(t, find.byTooltip('Close panel'));
    expect(find.text('Compare periods'), findsOneWidget);
  });
  for (final (route, name) in [
    ('/expenses', 'Fuel'),
    ('/transactions', 'Hla Hla'),
    ('/reports/product-sales', 'Green tea'),
  ]) {
    testWidgets(
      'Wide $route list shows aligned columns and keeps data on resize',
      (t) async {
        final app = fixture();
        await app.launch(t, width: 1024, initialPath: route);
        expect(find.text(name), findsWidgets);
        final heading = find.text(
          route == '/reports/product-sales' ? 'Category' : 'Payment method',
        );
        expect(heading, findsOneWidget);
        if (route == '/transactions') {
          final bar = t.widget<TabBar>(find.byType(TabBar));
          expect(bar.indicator, isA<UnderlineTabIndicator>());
          expect(bar.tabAlignment, TabAlignment.start);
          final tabs = find.byType(Tab);
          expect(
            t.getCenter(tabs.last).dx - t.getCenter(tabs.first).dx,
            lessThan(200),
          );
          await tap(t, tabs.last);
          expect(
            DefaultTabController.of(t.element(find.byType(TabBar))).index,
            1,
          );
          await tap(t, tabs.first);
        }
        await capture(t, 'wide-${route.split('/').last}');
        final count = app.businessRequests.length;
        t.view.physicalSize = const Size(393, 850);
        await t.pumpAndSettle();
        expect(find.text(name), findsWidgets);
        if (route == '/transactions') {
          expect(
            t.widget<TabBar>(find.byType(TabBar)).tabAlignment,
            TabAlignment.fill,
          );
        }
        expect(heading, findsNothing);
        expect(app.businessRequests.length, count);
      },
    );
  }
  for (final width in [393.0, 1024.0]) {
    testWidgets(
      'Report period applies to summary and product sales at $width',
      (t) async {
        final app = fixture();
        await app.launch(t, width: width);
        await h.bottomTo(t, 'reports');
        await tap(t, find.byTooltip('Filter reports'));
        await tap(t, find.text('All time'));
        await button(t, 'Apply');
        expect(
          app.businessRequests.last.url.queryParameters['all_time'],
          'true',
        );
        await button(t, 'View chart values');
        expect(find.text('Hide chart values'), findsOneWidget);
        await button(t, 'See more');
        expect(
          app.businessRequests.last.url.queryParameters['all_time'],
          'true',
        );
      },
    );
  }
}
