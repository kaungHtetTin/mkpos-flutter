import 'package:file_picker/file_picker.dart';

import 'dart:typed_data';

import 'ui_fonts.dart';

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:mkpos_mobile/core/ui/mk_ui.dart' show MkBadge, MkSectionTabs;
import 'package:mkpos_mobile/features/transactions/transactions.dart';

import 'workspace_navigation_test.dart' as h;
import 'purchase_test.dart' show tap, button;

class _ContactPicker extends FilePickerPlatform {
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
  for (final kind in ['customer', 'supplier']) {
    final supplier = kind == 'supplier', resource = '${kind}s';
    final row = {
      'name': 'Evergreen Market',
      'phone': '09 123456789',
      'id': 4,
      'balance': 4500,
      'address': 'Yangon',
      'contact_person': 'Aye Aye',
      'email': 'shop@example.com',
    };
    final trade = {
      'id': 9,
      'receipt_no': 'INV-009',
      'created_at': '2026-01-02',
      'total': 5000,
      'total_cost': 5000,
      'paid_amount': 500,
      'credit_amount': 4500,
      'payment_method': 'Cash',
      'items': [
        if (!supplier)
          {
            'id': 1,
            'product_name': 'Jasmine tea',
            'quantity': 2,
            'unit_price': 2500,
            'unit_name': 'Box',
            'line_total': 5000,
          },
      ],
    };
    final payment = {
      'id': 7,
      '${kind}_id': 4,
      'amount': 500,
      'direction': supplier ? 'shop_to_supplier' : 'customer_to_shop',
      'payment_method': 'Cash',
      'created_at': '2026-01-02',
    };
    final writes = <Map>[];
    final queries = <Map>[];
    h.Harness fixture({
      bool staff = false,
      bool paged = false,
      bool settled = false,
    }) => h.Harness(
      role: staff ? 'staff' : 'owner',
      permissions: staff ? ['sell', resource] : [],
      sellHandler: (r) async {
        final path = r.url.path;
        if (r.method != 'GET') {
          writes.add({
            'method': r.method,
            'path': path,
            ...jsonDecode(r.body) as Map,
          });
          return h.response(row);
        }
        if (path.endsWith('/$resource')) {
          queries.add(r.url.queryParameters);
          if (paged) {
            final start = int.parse(r.url.queryParameters['offset']!);
            return h.response({
              'items': [
                for (var i = start; i < start + 20 && i < 25; i++)
                  {...row, 'id': i + 1, 'name': 'Contact $i'},
              ],
              'total': 25,
            });
          }
          return h.response({
            'items': [row],
            'total': 1,
          });
        }
        if (path.endsWith('/customers/4/statement')) {
          return h.response({'message': 'Statement unavailable.'}, 422);
        }
        if (path.endsWith('/customers/4/detail') ||
            path.endsWith('/suppliers/4')) {
          return h.response({
            kind: {...row, if (settled) 'note': 'Sample supplier note'},
            'summary': {
              'total_sales': 5000,
              'credit_total': 4500,
              'credit_purchase_total': 4500,
              'balance': settled ? 0 : 4500,
            },
            'purchases': [trade],
            'filtered_stats': {'total_purchase': 5000},
            'total': 1,
          });
        }
        if (path.endsWith('/customers/4/sales')) {
          return h.response({
            'items': [trade],
            'total': 1,
          });
        }
        if (path.endsWith('/sales/9') || path.endsWith('/purchases/9')) {
          return h.response(trade);
        }
        if (path.endsWith('/$kind-payments/7')) return h.response(payment);
        if (path.endsWith('/payments') || path.endsWith('/supplier-payments')) {
          return h.response({
            'items': [payment],
            'total': 1,
          });
        }
        if (path.endsWith('/settings')) {
          return h.response({
            'currency': 'Ks',
            'payment_methods': 'Cash,KPay,Credit',
          });
        }
        return h.response({'items': [], 'total': 0});
      },
    );
    if (!supplier) {
      testWidgets(
        'Narrow customer app bar keeps both shortcuts and moves printing into Export',
        (t) async {
          final app = fixture();
          await app.launch(
            t,
            initialPath: '/customers/4',
            width: 320,
            scale: 1.25,
          );
          for (final name in [
            'Back',
            'Export CSV',
            'MKPOS AI assistant',
            'Shop chat',
            'Open app menu',
          ]) {
            expect(t.getSize(find.byTooltip(name)), const Size.square(48));
          }
          expect(find.byTooltip('Print statement'), findsNothing);
          await tap(t, find.byTooltip('Export CSV'));
          expect(find.text('Credit sales CSV'), findsOneWidget);
          await tap(t, find.text('Print statement'));
          expect(
            app.businessRequests.where(
              (r) => r.url.path.endsWith('/customers/4/statement'),
            ),
            hasLength(1),
          );
          expect(find.text('Statement unavailable.'), findsOneWidget);
          await t.pump(const Duration(seconds: 6));
          await t.pumpAndSettle();
          t.view.physicalSize = const Size(600, 850);
          await t.pumpAndSettle();
          expect(find.byTooltip('Print statement'), findsOneWidget);
          expect(find.byTooltip('Shop chat'), findsOneWidget);
        },
      );
    }
    Future<void> capture(WidgetTester t, String name) async {
      if (Platform.environment['MKPOS_UI_SCREENSHOTS'] != '1') return;
      final boundary = t.renderObject<RenderRepaintBoundary>(
        find.byKey(const ValueKey('ui-audit-root')),
      );
      await t.runAsync(() async {
        final image = await boundary.toImage();
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        await File(
          '../artifacts/flutter-device-setup/ui-review/$resource-$name.png',
        ).writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
    }

    testWidgets('$kind directory changes layout without reloading on Back', (
      t,
    ) async {
      final app = fixture(settled: supplier);
      await app.launch(t, initialPath: '/$resource', width: 1024, height: 768);
      expect(find.text('Status'), findsOneWidget);
      await tap(t, find.text('Evergreen Market').last);
      expect(find.text('Date'), findsOneWidget);
      if (!supplier) {
        expect(find.text('INV-009'), findsOneWidget);
        expect(find.textContaining('Jasmine tea'), findsNothing);
      }
      void expectUnderline() {
        final bar = t.widget<TabBar>(
          find.descendant(
            of: find.byType(MkSectionTabs),
            matching: find.byType(TabBar),
          ),
        );
        expect(bar.indicator, isA<UnderlineTabIndicator>());
        expect(bar.indicatorPadding, EdgeInsets.zero);
        expect(bar.dividerHeight, .75);
      }

      expectUnderline();
      await capture(t, 'account-wide');
      if (supplier) {
        expect(find.text('Settled'), findsOneWidget);
        expect(find.textContaining('Sample supplier note'), findsOneWidget);
        final toggle = find.text('Account summary');
        final tabs = find.byType(MkSectionTabs);
        final closedTop = t.getTopLeft(tabs).dy;
        await tap(t, toggle);
        expect(
          t.getBottomLeft(find.text('Supplier refunds')).dy,
          lessThan(t.getTopLeft(tabs).dy),
        );
        expect(t.getTopLeft(tabs).dy, greaterThan(closedTop));
        await capture(t, 'account-expanded-wide');
        await tap(t, toggle);
        expect(t.getTopLeft(tabs).dy, closeTo(closedTop, 1));
      }
      await tap(t, find.textContaining('Payment records'));
      expect(find.text('Direction'), findsOneWidget);
      expectUnderline();
      await capture(t, 'payments-wide');
      final count = app.businessRequests.length;
      t.view.physicalSize = const Size(393, 850);
      await t.pumpAndSettle();
      expectUnderline();
      expect(find.text('Direction'), findsNothing);
      expect(find.byTooltip('Actions for payment 7'), findsOneWidget);
      t.view.physicalSize = const Size(1024, 850);
      await t.pumpAndSettle();
      expect(find.text('Direction'), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text('Status'), findsOneWidget);
      t.view.physicalSize = const Size(393, 850);
      await t.pumpAndSettle();
      expect(find.text('Status'), findsNothing);
      expect(app.businessRequests.length, count);
    });
    testWidgets('$kind form reflows without losing the draft', (t) async {
      await fixture().launch(t, initialPath: '/$resource/new', width: 1024);
      final fields = find.descendant(
        of: find.byType(ContactForm),
        matching: find.byType(EditableText),
      );
      final name = fields.first;
      final address = fields.at(3);
      expect(t.getTopLeft(address).dx, greaterThan(t.getTopRight(name).dx));
      await t.enterText(name, 'Test draft');
      t.view.physicalSize = const Size(360, 850);
      await t.pumpAndSettle();
      expect(t.getTopLeft(address).dy, greaterThan(t.getBottomLeft(name).dy));
      expect(find.text('Test draft'), findsOneWidget);
    });

    testWidgets('$kind loads the next page once near the bottom', (t) async {
      queries.clear();
      await fixture(paged: true).launch(t, width: 360);
      await h.drawerTo(t, resource);
      final list = find.byKey(PageStorageKey(resource));
      await t.drag(list, const Offset(0, -1800));
      await t.pumpAndSettle();
      await t.dragUntilVisible(
        find.text('Contact 24'),
        list,
        const Offset(0, -360),
      );
      await t.pumpAndSettle();
      expect(queries.map((q) => q['offset']), ['0', '20']);
      expect(find.text('Contact 24'), findsOneWidget);
    });
    testWidgets('$kind directory, filters and nested history retain state', (
      t,
    ) async {
      final harness = fixture();
      await harness.launch(t, width: 360);
      await h.drawerTo(t, resource);
      await capture(t, 'list');
      if (supplier) {
        final badge = find.widgetWithText(MkBadge, 'Shop owes supplier');
        final card = find
            .ancestor(of: badge, matching: find.byType(Card))
            .first;
        expect(
          t.getTopRight(card).dx - t.getTopRight(badge).dx,
          closeTo(12, 1),
        );
      }
      await tap(t, find.byTooltip('New $kind'));
      void checkSupplierFields() {
        expect(find.text('Supplier details'), findsOneWidget);
        expect(find.text('Additional details'), findsOneWidget);
        expect(find.text('Address (optional)'), findsOneWidget);
        expect(find.text('Note (optional)'), findsOneWidget);
      }

      await capture(t, 'new');
      if (supplier) checkSupplierFields();
      await button(t, 'Cancel');
      final previous = FilePickerPlatform.instance;
      final picker = _ContactPicker();
      FilePickerPlatform.instance = picker;
      addTearDown(() => FilePickerPlatform.instance = previous);
      await tap(t, find.byTooltip('Export CSV'));
      expect(picker.output, contains('Evergreen Market'));
      await t.enterText(find.byType(EditableText), 'Ever');
      await t.pump(const Duration(milliseconds: 350));
      await t.pumpAndSettle();
      await tap(t, find.byTooltip('Filter $resource'));
      final resetCenter = t.getCenter(find.text('Reset'));
      final applyCenter = t.getCenter(find.text('Apply'));
      expect(resetCenter.dx, lessThan(applyCenter.dx));
      expect(resetCenter.dy, closeTo(applyCenter.dy, 1));
      await tap(t, find.text('Settled'));
      await button(t, 'Apply');
      expect(queries.last['q'], 'Ever');
      expect(queries.last['account_status'], 'settled');
      await tap(t, find.byTooltip('Actions for Evergreen Market'));
      await tap(
        t,
        find.text(supplier ? 'Supplier details' : 'Customer details'),
      );
      expect(find.byType(ContactAccount), findsOneWidget);
      await capture(t, 'account');
      await button(t, 'Edit');
      await capture(t, 'edit');
      if (supplier) checkSupplierFields();
      await button(t, 'Cancel');
      if (supplier) {
        await tap(t, find.text('Account summary'));
        expect(find.text('Total purchases'), findsOneWidget);
        await tap(t, find.text('Account summary'));
      } else {
        expect(find.textContaining('Jasmine tea'), findsNothing);
      }
      await button(t, supplier ? 'Pay' : 'Payment');
      await capture(t, 'new-payment');
      await tap(
        t,
        find.text(supplier ? 'Supplier refunds shop' : 'Shop pays customer'),
      );
      await button(t, 'Cancel');
      await tap(t, find.text('Discard'));
      final count = queries.length;
      await tap(t, find.text(supplier ? 'Purchase #9' : 'INV-009'));
      expect(find.byType(ContactAccount), findsNothing);
      if (!supplier) expect(find.text('Jasmine tea'), findsOneWidget);
      await tap(t, find.byTooltip('Back'));
      expect(find.byType(ContactAccount), findsOneWidget);
      await tap(t, find.byTooltip('Export CSV'));
      await tap(t, find.byTooltip('Close panel'));
      await tap(t, find.byTooltip('Export CSV'));
      await tap(
        t,
        find.text(supplier ? 'Supplier purchases CSV' : 'Credit sales CSV'),
      );
      expect(picker.output, contains('4500'));
      await tap(t, find.byTooltip('Export CSV'));
      await tap(t, find.text('Payment records CSV'));
      expect(
        picker.output,
        contains(supplier ? 'Supplier payment' : 'Customer payment'),
      );
      final tabs = find.byType(MkSectionTabs);
      expect(t.widget<MkSectionTabs>(tabs).initialIndex, 0);
      await tap(t, find.textContaining('Payment records'));
      expect(t.widget<MkSectionTabs>(tabs).initialIndex, 1);
      await tap(
        t,
        find.descendant(
          of: tabs,
          matching: find.textContaining(
            supplier ? 'Purchases' : 'Credit sales',
          ),
        ),
      );
      expect(t.widget<MkSectionTabs>(tabs).initialIndex, 0);
      await tap(t, find.textContaining('Payment records'));
      await capture(t, 'payments');
      await tap(t, find.byTooltip('Filter payments'));
      if (supplier) {
        await tap(t, find.text('Pay supplier'));
        await tap(t, find.text('KPay'));
        await button(t, 'Apply');
        final query = harness.businessRequests.last.url.queryParameters;
        expect(query['payment_method'], 'KPay');
        expect(query['direction'], 'shop_to_supplier');
        await tap(t, find.byTooltip('Filter payments'));
      } else {
        expect(find.text('From'), findsOneWidget);
        expect(find.text('To'), findsOneWidget);
      }
      await button(t, 'Reset');
      await tap(t, find.byTooltip('Actions for payment 7'));
      await tap(t, find.text('Edit payment'));
      await capture(t, 'edit-payment');
      if (supplier) {
        await tap(t, find.byTooltip('Delete payment'));
        await button(t, 'Cancel');
        expect(find.text('Payment details'), findsOneWidget);
      }
      await button(t, 'Cancel');
      expect(find.byTooltip('Actions for payment 7'), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.byType(ContactDirectory), findsOneWidget);
      expect(find.text('Ever'), findsOneWidget);
      expect(queries.length, count);
    });
    testWidgets('$kind creation, edit, payment validation and deletion', (
      t,
    ) async {
      writes.clear();
      await fixture().launch(t, width: 360);
      await h.drawerTo(t, resource);
      await tap(t, find.byTooltip('New $kind'));
      await button(t, 'Save $kind');
      expect(writes, isEmpty);
      await t.enterText(
        find.byKey(const ValueKey('contact-name')),
        'Evergreen Market',
      );
      await button(t, 'Save $kind');
      expect(writes.last['method'], 'POST');
      expect(find.byType(ContactAccount), findsOneWidget);
      await button(t, 'Edit');
      await button(t, 'Save changes');
      expect(writes.last['method'], 'PUT');
      await button(t, supplier ? 'Pay' : 'Payment');
      await button(t, 'Record payment');
      expect(find.text('Enter a positive whole amount.'), findsOneWidget);
      await t.enterText(find.byKey(const ValueKey('contact-amount')), '250');
      await button(t, 'Record payment');
      expect(writes.last['amount'], 250);
      expect(writes.last['direction'], payment['direction']);
      await tap(t, find.textContaining('Payment records'));
      await tap(t, find.byTooltip('Actions for payment 7'));
      await tap(t, find.text('Edit payment'));
      await button(t, 'Save changes');
      expect(writes.last['${kind}_id'], 4);
      await tap(t, find.byTooltip('Actions for payment 7'));
      await tap(t, find.text('Delete payment'));
      await button(t, 'Delete');
      expect(writes.last['method'], 'DELETE');
      await button(t, 'Delete');
      await button(t, 'Delete');
      expect(find.byType(ContactDirectory), findsOneWidget);
    });
    testWidgets('$kind read-only staff see no mutations at large text', (
      t,
    ) async {
      await fixture(staff: true).launch(t, width: 360, scale: 1.8);
      await h.drawerTo(t, resource);
      expect(find.byTooltip('New $kind'), findsNothing);
      await tap(t, find.text('Evergreen Market'));
      expect(find.text('Edit'), findsNothing);
      expect(find.text('Payment'), findsNothing);
      expect(find.text('Delete'), findsNothing);
      expect(t.takeException(), isNull);
    });
  }
}
