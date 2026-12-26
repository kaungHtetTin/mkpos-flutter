import 'ui_fonts.dart';

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import 'package:flutter_secure_storage/flutter_secure_storage.dart'
    show FlutterSecureStorage;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mkpos_mobile/core/ui/mk_ui.dart';
import 'package:mkpos_mobile/features/purchases/purchases.dart';
import 'package:mkpos_mobile/features/purchases/purchase_documents.dart';

import 'workspace_navigation_test.dart' as h;

const product = {
  'id': 7,
  'name': 'Green tea',
  'cost': 100,
  'price': 180,
  'base_unit': 'Bag',
  'purchase_unit': 'Box',
  'purchase_conversion_factor': 10,
  'stock': 12,
};
const item = {
  'id': 42,
  'product_id': 7,
  'product_name': 'Green tea',
  'unit_name': 'Box',
  'conversion_factor': 8,
  'quantity': 2,
  'foc_quantity': 1,
  'unit_cost': 800,
  'base_quantity': 16,
  'base_foc_quantity': 8,
  'line_total': 1600,
};
const record = {
  'id': 9,
  'supplier_id': 4,
  'supplier_name': 'Farm',
  'reference_no': 'AA',
  'purchase_date': '2026-12-01',
  'total_cost': 1600,
  'paid_amount': 0,
  'credit_amount': 1600,
  'items': [item],
};

class _SavePicker extends FilePickerPlatform {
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
    expect(utf8.decode(bytes), contains('Farm,Green tea'));
    calls++;
    return destination;
  }
}

class Fixture {
  final writes = <Map>[];
  final queries = <Map>[];
  bool pin = false;
  Future<void> launch(
    WidgetTester t, {
    double width = 393,
    double scale = 1,
    bool staff = false,
  }) async {
    final harness = h.Harness(
      role: staff ? 'staff' : 'owner',
      permissions: staff ? ['sell', 'purchases'] : [],
      sellHandler: (r) async {
        final path = r.url.path;
        if (r.method != 'GET') {
          final body = jsonDecode(r.body) as Map;
          if (pin && body['authorization_pin'] != '1234') {
            return h.response({
              'code': 'admin_pin_required',
              'message': 'Enter PIN',
            }, 403);
          }
          writes.add(body);
          if (path.endsWith('/suppliers')) {
            return h.response({...body, 'id': 21});
          }
          return h.response(record);
        }
        if (path.endsWith('/purchases')) {
          queries.add(r.url.queryParameters);
          return h.response({
            'items': [record],
            'total': 1,
            'current_payable_total': 1600,
          });
        }
        if (path.endsWith('/purchases/9')) return h.response(record);
        if (path.endsWith('/products/7')) return h.response(product);
        if (path.endsWith('/products')) {
          return h.response({
            'items': [product],
            'total': 1,
          });
        }
        if (path.endsWith('/suppliers')) {
          return h.response({
            'items': [
              {
                'name': 'Farm',
                'id': 4,
                'phone': '09 000 000 000',
                'contact_person': 'Sample contact',
                'address': 'Yangon',
              },
            ],
            'total': 1,
          });
        }
        if (path.endsWith('/settings')) return h.response({'currency': 'Ks'});
        if (path.endsWith('/categories')) return h.response(['Tea']);
        return h.response({'items': [], 'total': 0});
      },
    );
    await harness.launch(t, width: width, scale: scale);
    await h.drawerTo(t, 'purchases');
  }
}

Future<void> tap(WidgetTester t, Finder target) async {
  await Scrollable.ensureVisible(t.element(target.last), alignment: .5);
  await t.pumpAndSettle();
  expect(target.last.hitTestable(), findsOneWidget);
  await t.tap(target.last);
  await t.pumpAndSettle();
}

Future<void> button(WidgetTester t, String name) =>
    tap(t, find.widgetWithText(MkButton, name));
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  testWidgets(
    'CSV save can be canceled and retried without leaving purchases',
    (t) async {
      final previous = FilePickerPlatform.instance;
      final picker = _SavePicker();
      FilePickerPlatform.instance = picker;
      addTearDown(() => FilePickerPlatform.instance = previous);
      await Fixture().launch(t);
      await tap(t, find.byTooltip('Export CSV'));
      expect(picker.calls, 1);
      expect(find.text('Saved 1 record to CSV.'), findsNothing);
      picker.destination = Uri.parse('content://documents/purchases.csv');
      await tap(t, find.byTooltip('Export CSV'));
      expect(picker.calls, 2);
      expect(find.text('Saved 1 record to CSV.'), findsOneWidget);
      expect(find.byType(PurchaseHistory), findsOneWidget);
    },
  );
  testWidgets(
    'empty purchase export stays on history and explains the empty result',
    (t) async {
      final harn = h.Harness();
      await harn.launch(t);
      await h.drawerTo(t, 'purchases');
      await tap(t, find.byTooltip('Export CSV'));
      expect(
        find.text('No purchases match the current filters.'),
        findsOneWidget,
      );
      expect(find.byType(PurchaseHistory), findsOneWidget);
      expect(
        harn.businessRequests
            .where((r) => r.url.path.endsWith('/purchases'))
            .last
            .url
            .queryParameters['limit'],
        '100',
      );
    },
  );
  test(
    'CSV follows applied filters and exports every matching purchase line',
    () async {
      final csv = await purchaseCsv(
        {'q': 'A & B', 'payment_status': 'unpaid'},
        (path) async {
          if (path == '/purchases/9') {
            return {
              ...record,
              'items': [item, item],
              'note': 'a,"b"\nမြန်မာ',
            };
          }
          final q = Uri.parse(path).queryParameters;
          expect(q['q'], 'A & B');
          expect(q['payment_status'], 'unpaid');
          return {
            'total': 2,
            'items': [
              if (q['offset'] == '0')
                {'id': 9}
              else
                {...record, 'id': 10, 'items': [], 'note': '=1+2'},
            ],
          };
        },
      );
      expect(csv.filename, startsWith('mkpos-purchases-'));
      expect(csv.filename, endsWith('.csv'));
      expect(csv.bytes.take(3), [239, 187, 191]);
      expect(csv.count, 3);
      final content = utf8.decode(csv.bytes);
      expect(content.split('\r\n').first.split(','), hasLength(20));
      expect(
        content,
        contains(
          "9,'2026-12-01,AA,,Farm,Green tea,7,Box,2,1,24,800,800,1600,1600,0,1600,,completed,",
        ),
      );
      expect(content, contains('"a,""b""\nမြန်မာ"'));
      expect(content, endsWith(",'=1+2\r\n"));
    },
  );
  useUiFonts();
  testWidgets('purchase search uses the shared field and preserves filters', (
    t,
  ) async {
    final f = Fixture();
    await f.launch(t);
    await tap(t, find.byTooltip('Filter purchases'));
    await tap(t, find.text('Today'));
    await button(t, 'Apply');
    final date = f.queries.last['date_from'];
    final input = find.descendant(
      of: find.byType(MkSearchField),
      matching: find.byType(TextField),
    );
    final decoration = t.widget<TextField>(input).decoration!;
    expect(decoration.hintText, 'Search purchases');
    expect(decoration.labelText, isNull);
    expect(find.byIcon(MkIcons.barcode), findsNothing);
    final height = t.getSize(input).height;
    expect(height, AppLayout.touchTarget);
    await t.enterText(input, 'Farm');
    await t.testTextInput.receiveAction(TextInputAction.search);
    await t.pumpAndSettle();
    expect(f.queries.last['q'], 'Farm');
    expect(t.getSize(input).height, height);
    await tap(t, find.text('Farm').last);
    expect(find.byType(PurchaseDetail), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(t.widget<TextField>(input).controller!.text, 'Farm');
    await tap(t, find.byTooltip('Clear search'));
    expect(f.queries.last.containsKey('q'), isFalse);
    expect(f.queries.last['date_from'], date);
  });

  testWidgets('new supplier returns to the retained draft', (t) async {
    final f = Fixture();
    await f.launch(t);
    await tap(t, find.byTooltip('New purchase'));
    await t.enterText(find.byType(TextField).at(1), 'P-123');
    await tap(t, find.text('Add new supplier'));
    expect(find.text('Supplier details'), findsOneWidget);
    expect(find.text('Additional details'), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('P-123'), findsOneWidget);
    await tap(t, find.text('Add new supplier'));
    await button(t, 'Create supplier');
    expect(f.writes, isEmpty);
    await t.enterText(find.byType(TextField).first, 'New farm');
    await button(t, 'Create supplier');
    expect(find.text('New farm'), findsOneWidget);
    expect(find.text('P-123'), findsOneWidget);
    expect(find.text('Saved supplier'), findsOneWidget);
  });
  for (final size in [
    (320.0, 1.5),
    (393.0, 1.0),
    (768.0, 1.0),
    (1024.0, 1.0),
  ]) {
    testWidgets('purchase flow fits ${size.$1} at ${size.$2} scale', (t) async {
      await Fixture().launch(t, width: size.$1, scale: size.$2);
      Future<void> capture(String name) async {
        expect(t.takeException(), isNull);
        if (Platform.environment['MKPOS_UI_SCREENSHOTS'] != '1') return;
        final root = t.renderObject<RenderRepaintBoundary>(
          find.byKey(const ValueKey('ui-audit-root')),
        );
        await t.runAsync(() async {
          final image = await root.toImage();
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          await File(
            '${Directory.systemTemp.path}/purchase-${size.$1}-$name.png',
          ).writeAsBytes(data!.buffer.asUint8List());
          image.dispose();
        });
      }

      await capture('history');
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('workspace-header')),
          matching: find.byTooltip('Export CSV'),
        ),
        findsOneWidget,
      );
      expect(find.byTooltip('Copy purchase CSV'), findsNothing);
      await tap(t, find.text('Farm'));
      expect(find.byTooltip('Export CSV'), findsNothing);
      await capture('detail');
      await button(t, 'Edit');
      await capture('edit');
      await button(t, 'Cancel');
      await tap(t, find.byTooltip('Back'));
      await tap(t, find.byTooltip('New purchase'));
      await tap(t, find.byTooltip('Choose supplier'));
      await tap(t, find.text('Farm'));
      expect(find.text('Sample contact'), findsOneWidget);
      await capture('new');
      await button(t, 'Continue');
      await tap(t, find.byTooltip('Filter by category'));
      final resetCenter = t.getCenter(find.text('Reset'));
      final applyCenter = t.getCenter(find.text('Apply'));
      expect(resetCenter.dx, lessThan(applyCenter.dx));
      expect(resetCenter.dy, closeTo(applyCenter.dy, 1));
      await tap(t, find.text('Tea'));
      await button(t, 'Apply');
      expect(find.textContaining('· Tea'), findsOneWidget);
      await tap(t, find.text('Green tea'));
      await capture('products');
      await button(t, 'Continue');
      await capture('costs');
      expect(
        find.text('Paid qty'),
        size.$1 >= 1024 ? findsOneWidget : findsNothing,
      );
      if (size.$1 >= 1024) {
        final qty = find.byKey(const ValueKey('items.0.quantity'));
        final free = find.byKey(const ValueKey('items.0.foc_quantity'));
        final cost = find.byKey(const ValueKey('items.0.unit_cost'));
        expect(t.getCenter(qty).dy, closeTo(t.getCenter(cost).dy, 1));
        expect(t.getCenter(free).dx, greaterThan(t.getCenter(qty).dx));
        await t.enterText(qty, '3');
        await t.pumpAndSettle();
        t.view.physicalSize = const Size(393, 850);
        await t.pumpAndSettle();
        expect(find.text('3'), findsWidgets);
        expect(find.text('Paid qty'), findsNothing);
        t.view.physicalSize = const Size(1024, 850);
        await t.pumpAndSettle();
        expect(
          t
              .widget<TextField>(
                find.descendant(of: qty, matching: find.byType(TextField)),
              )
              .controller!
              .text,
          '3',
        );
      }
      await button(t, 'Continue');
      await capture('payment');
    });
  }
  test('historical factors, free stock, and effective cost', () {
    final line = PurchaseLine(product, item);
    expect(line.received, 24);
    expect(line.payload['id'], 42);
    expect(line.amount, 1600);
    expect(line.effective, closeTo(66.667, .001));
    line.changeUnit('Bag');
    expect(line.received, 10);
    expect(line.payload['foc_quantity'], 8);
    expect(line.cost.text, '100');
    line.dispose();
  });
  testWidgets(
    'purchase history filters, details, Back and delete authorization',
    (t) async {
      final f = Fixture();
      await f.launch(t);
      await tap(t, find.byTooltip('Filter purchases'));
      await tap(t, find.text('Today'));
      await button(t, 'Apply');
      expect(f.queries.last['date_from'], isNotNull);
      await tap(t, find.text('Farm'));
      expect(find.byType(PurchaseDetail), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(f.queries.length, 2);
      await tap(t, find.byTooltip('Actions for purchase #9'));
      await tap(t, find.text('Delete purchase'));
      await button(t, 'Cancel');
      expect(f.writes, isEmpty);
      f.pin = true;
      await tap(t, find.byTooltip('Actions for purchase #9'));
      await tap(t, find.text('Delete purchase'));
      await button(t, 'Delete purchase');
      await t.enterText(find.byType(TextField).last, '1234');
      await t.pumpAndSettle();
      await button(t, 'Authorize');
      expect(f.writes.single['admin_pin'], '1234');
    },
  );
  testWidgets('receive products with FOC and a saved supplier for credit', (
    t,
  ) async {
    final f = Fixture();
    await f.launch(t);
    await tap(t, find.byTooltip('New purchase'));
    await button(t, 'Continue');
    await button(t, 'Continue');
    expect(find.text('Select at least one product.'), findsOneWidget);
    await tap(t, find.text('Green tea'));
    await button(t, 'Continue');
    await t.enterText(find.byKey(const ValueKey('items.0.foc_quantity')), '1');
    await t.pumpAndSettle();
    expect(find.text('11 Bag'), findsOneWidget);
    await button(t, 'Continue');
    await tap(t, find.text('Unpaid'));
    expect(
      t
          .widget<MkTextField>(find.byKey(const ValueKey('paid_amount')))
          .controller!
          .text,
      '0',
    );
    await button(t, 'Save purchase');
    expect(f.writes, isEmpty);
    await tap(t, find.byTooltip('Choose supplier'));
    await tap(t, find.text('Farm'));
    await button(t, 'Save purchase');
    expect(f.writes.single['supplier_id'], 4);
    expect(f.writes.single['paid_amount'], 0);
    expect(f.writes.single['items'].single['unit_cost'], 1000);
    expect(f.writes.single['items'].single['foc_quantity'], .1);
    expect(h.route(t), '/purchases');
  });
  testWidgets('edit retains original item IDs and returns to detail', (
    t,
  ) async {
    final f = Fixture();
    await f.launch(t);
    await tap(t, find.text('Farm'));
    await button(t, 'Edit');
    for (var i = 0; i < 3; i++) {
      await button(t, 'Continue');
    }
    await button(t, 'Save purchase');
    expect(f.writes.single['items'].single['id'], 42);
    expect(find.byType(PurchaseDetail), findsOneWidget);
    await tap(t, find.byTooltip('Back'));
    expect(find.byType(PurchaseHistory), findsOneWidget);
  });
  testWidgets('read only staff have details only at large text', (t) async {
    final f = Fixture();
    await f.launch(t, width: 320, scale: 1.6, staff: true);
    expect(find.byTooltip('New purchase'), findsNothing);
    await tap(t, find.byTooltip('Actions for purchase #9'));
    expect(find.text('Delete purchase'), findsNothing);
    expect(find.text('Edit purchase'), findsNothing);
    await tap(t, find.text('View details'));
    expect(find.byType(PurchaseDetail), findsOneWidget);
  });
}
