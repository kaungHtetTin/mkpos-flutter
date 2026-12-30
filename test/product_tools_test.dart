import 'dart:convert';
import 'dart:ui' show Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart' show MethodCall;
import 'package:flutter_secure_storage/flutter_secure_storage.dart'
    show FlutterSecureStorage;
import 'package:mkpos_mobile/features/printing/receipt_printer.dart';

import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:mkpos_mobile/core/network/api_client.dart';
import 'package:mkpos_mobile/core/ui/mk_ui.dart' show MkSearchField;
import 'package:mkpos_mobile/features/inventory/product_csv.dart';
import 'package:mkpos_mobile/features/inventory/barcode_page.dart';
import 'package:mkpos_mobile/features/inventory/inventory_index.dart';
import 'package:mkpos_mobile/features/printing/barcode_document.dart';

import 'inventory_test.dart' as inv;
import 'workspace_navigation_test.dart' as h;
import 'ui_fonts.dart';
import 'shop_menu_test.dart' show path, capture;

final class _CsvFile extends PlatformFile {
  final Uint8List data = utf8.encode("Name,SKU,Stock\nRice,0001,6");
  @override
  String get name => 'test.csv';
  @override
  Uri get uri => Uri.file('/tmp/test.csv');
  @override
  Never get xFile => throw UnimplementedError();
  @override
  int lengthSync() => data.length;
  @override
  Future<int?> length() async => data.length;
  @override
  Future<Uint8List> readAsBytes() async => data;
  @override
  Stream<Uint8List> readAsByteStream() => Stream.value(data);
}

class _CsvPicker extends FilePickerPlatform {
  @override
  Future<PlatformFile?> pickFile({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async => _CsvFile();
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
    'Direct barcode job rejects sheets and preserves copies and selection on retry',
    (t) async {
      final f = inv.InventoryFixture(count: 6);
      await f.harness.launch(
        t,
        initialPath: '/barcodes',
        width: 1024,
        height: 768,
      );
      FlutterSecureStorage.setMockInitialValues({});
      await BarcodePrinter.save({'connection': 'tcp', 'host': '192.168.1.8'});
      final calls = <MethodCall>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(ReceiptPrinter.channel, (call) async {
        calls.add(call);
        return 'sent';
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(ReceiptPrinter.channel, null),
      );
      await t.tap(find.text('Product 001'));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Increase quantity'));
      await t.pumpAndSettle();
      await t.tap(find.text('Print labels (2)'));
      await t.pumpAndSettle();
      expect(find.textContaining('Choose a thermal roll'), findsOneWidget);
      expect(calls, isEmpty);
      await t.tap(find.text('Use barcode settings'));
      await t.pumpAndSettle();
      await t.tap(find.textContaining('Thermal roll').first);
      await t.pumpAndSettle();
      await t.tap(find.text('Print labels (2)'));
      await t.pumpAndSettle();
      expect(calls.single.method, 'labels');
      final job = calls.single.arguments;
      expect(job['protocol'], 'tspl');
      expect(job['labelCopies'], 2);
      expect(job['widthDots'], 320);
      expect(job['labels'].single['name'], 'Product 001');
      expect(job['labels'].single['bars'], isNotEmpty);
      expect(find.text('Print labels (2)'), findsOneWidget);
    },
  );
  testWidgets('Barcode paper menu keeps the search and product list in place', (
    t,
  ) async {
    final f = inv.InventoryFixture(count: 6);
    await f.harness.launch(
      t,
      initialPath: '/barcodes',
      width: 1024,
      height: 768,
    );
    final search = find.byType(MkSearchField);
    final product = find.text('Product 001');
    final field = t.element(search);
    final before = t.getRect(search);
    final row = t.getRect(product);
    final requests = f.harness.businessRequests.length;
    void checkLayout() {
      expect(t.getRect(search), before);
      expect(t.element(search), same(field));
      expect(t.getRect(product), row);
    }

    await t.tap(find.text('Use barcode settings'));
    await t.pumpAndSettle();
    final paper = find.textContaining('24 stickers');
    expect(paper, findsOneWidget);
    checkLayout();
    await capture(t, 'barcode-paper-menu');
    await t.tap(paper);
    await t.pumpAndSettle();
    checkLayout();
    await t.tap(paper);
    await t.pumpAndSettle();
    checkLayout();
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    checkLayout();
    expect(path(t), '/barcodes');
    expect(f.harness.businessRequests.length, requests);
  });
  testWidgets(
    'Barcode layout keeps selected labels and copies through resize',
    (t) async {
      final f = inv.InventoryFixture(count: 6);
      await f.harness.launch(
        t,
        initialPath: '/barcodes',
        width: 1024,
        height: 768,
      );
      await t.tap(find.text('Product 001'));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Increase quantity'));
      await t.pumpAndSettle();
      final requests = f.harness.businessRequests.length;
      for (final width in [1024, 1366, 840, 600, 393, 320]) {
        t.view.physicalSize = Size(width.toDouble(), 768);
        await t.pumpAndSettle();
        expect(find.text('Print labels (2)'), findsOneWidget);
        expect(
          find.text('Preview'),
          width >= 600 ? findsOneWidget : findsNothing,
        );
        expect(t.takeException(), isNull);
        await capture(t, 'barcode-$width');
      }
      expect(f.harness.businessRequests.length, requests);
    },
  );
  test('CSV preserves applied filters, all pages, custom prices and quoted records', () async {
    final data = await productCsv(
      {
        'q': 'rice',
        'category': 'Food',
        'stock_status': 'low_stock',
        'sort': 'name_desc',
      },
      ['Retail', 'VIP'],
      (path) async {
        final query = Uri.parse(path).queryParameters;
        expect(query['q'], 'rice');
        expect(query['stock_status'], 'low_stock');
        expect(query['category'], 'Food');
        expect(query['sort'], 'name_desc');
        final id = int.parse(query['offset']!) + 1;
        return {
          'items': [
            {
              ...inv.product(id),
              'name': 'Rice, "A"\n$id',
              'stock': -2,
              'prices': [
                {'name': 'VIP', 'price': 2300},
              ],
            },
          ],
          'total': 2,
        };
      },
    );
    expect(data.count, 2);
    expect(utf8.decode(data.bytes), contains('2300'));
    final rows = reviewProducts(data.bytes);
    expect(rows.last['name'], 'Rice, "A"\n2');
    expect(rows.every((r) => r['status'] == 'valid'), isTrue);
  });
  test(
    'CSV review rejects broken files and flags invalid and repeated rows',
    () {
      final rows = reviewProducts(
        utf8.encode('Name,SKU,Cost\nApple,A,100\nPear,a,30\n,XYZ,oops'),
      );
      expect(rows.map((r) => r['status']), ['valid', 'skipped', 'invalid']);
      for (final csv in ['SKU,Price\n1,2', 'Name,Name\nA,B', 'Name\n"bad']) {
        expect(
          () => reviewProducts(utf8.encode(csv)),
          throwsA(isA<ApiException>()),
        );
      }
    },
  );
  test('Label presets and custom rolls generate printable PDF pages', () async {
    final a4 = BarcodePaper({}, 'sheet_a4_3x8');
    expect(a4.capacity, 24);
    expect(BarcodePaper({}, 'sheet_a4_4x10').capacity, 40);
    final roll = BarcodePaper({
      'barcode_label_width_mm': '50',
      'barcode_label_height_mm': '30',
    }, 'custom_roll');
    expect(roll.capacity, 1);
    for (final paper in [a4, roll]) {
      final pdf = await paper.render(
        List.generate(paper.capacity + 1, inv.product),
      );
      expect(ascii.decode(pdf.take(4).toList()), '%PDF');
      expect(latin1.decode(pdf), contains('/Count 2'));
    }
  });
  testWidgets('CSV file save and upload require separate explicit actions', (
    t,
  ) async {
    final previous = FilePickerPlatform.instance;
    final picker = _CsvPicker();
    FilePickerPlatform.instance = picker;
    addTearDown(() => FilePickerPlatform.instance = previous);
    var uploads = 0;
    final app = h.Harness(
      sellHandler: (r) async {
        final url = r.url.path;
        if (url.endsWith('/products')) {
          return h.response({
            'items': [inv.product(1)],
            'total': 1,
          });
        }
        if (url.endsWith('/categories')) return h.response([]);
        if (url.endsWith('/price-types')) {
          return h.response({
            'items': ['Retail'],
          });
        }
        if (url.endsWith('/product-imports') && r.method == 'POST') {
          uploads++;
          expect(r.headers['content-type'], contains('multipart/form-data'));
          expect(r.body, contains('name="file"; filename="test.csv"'));
          expect(r.body, contains('Rice,0001,6'));
          return h.response({
            'id': 'batch',
            'filename': 'test.csv',
            'status': 'preview',
            'ready': 1,
            'invalid': 0,
            'total_rows': 1,
          });
        }
        return h.response({'items': [], 'total': 0});
      },
    );
    await app.launch(t, initialPath: '/products');
    await t.tap(find.byTooltip('Export CSV'));
    await t.pumpAndSettle();
    expect(picker.calls, 1);
    expect(picker.output, contains('Product 001'));
    await t.tap(find.byTooltip('Import CSV'));
    await t.pumpAndSettle();
    await inv.button(t, 'Choose CSV');
    expect(find.text('On-device review'), findsOneWidget);
    expect(uploads, 0);
    await inv.button(t, 'Upload for review');
    expect(uploads, 1);
    expect(find.text('Server review'), findsOneWidget);
    expect(
      app.businessRequests.where((r) => r.url.path.endsWith('/process')),
      isEmpty,
    );
  });
  testWidgets(
    'Products opens import and saved review, processes batches and retains source',
    (t) async {
      int batches = 0;
      final app = h.Harness(
        sellHandler: (r) async {
          final path = r.url.path;
          if (path.endsWith('/categories')) return h.response([]);
          if (path.endsWith('/price-types')) {
            return h.response({
              'items': ['Retail'],
            });
          }
          if (path.endsWith('/product-imports')) {
            return h.response({
              'items': [
                {
                  'id': 'batch',
                  'filename': 'stock.csv',
                  'total_rows': 2,
                  'status': 'preview',
                },
              ],
              'total': 1,
            });
          }
          if (path.endsWith('/process')) {
            expect(r.method, 'POST');
            batches++;
          }
          if (path.endsWith('/batch') || path.endsWith('/process')) {
            return h.response({
              'id': 'batch',
              'filename': 'stock.csv',
              'status': ['preview', 'processing', 'completed'][batches],
              'ready': 2 - batches,
              'imported': batches,
              'invalid': 0,
              'total_rows': 2,
            });
          }
          return h.response({'items': [], 'total': 0});
        },
      );
      await app.launch(t, initialPath: '/products', width: 320);
      final source = t.element(find.byType(InventoryIndex));
      expect(find.byTooltip('Export CSV'), findsOneWidget);
      await t.tap(find.byTooltip('Import CSV'));
      await t.pumpAndSettle();
      expect(path(t), '/products/import');
      await t.tap(find.text('stock.csv'));
      await t.pumpAndSettle();
      expect(batches, 0);
      await inv.button(t, 'Import products');
      expect(batches, 2);
      await inv.button(t, 'Done');
      expect(path(t), '/products');
      expect(t.element(find.byType(InventoryIndex)), same(source));
    },
  );
  testWidgets(
    'Barcode module selects loaded rows, changes copies, clears and returns',
    (t) async {
      final f = inv.InventoryFixture();
      await f.launch(t, width: 320, scale: 1.5);
      await h.openDrawer(t);
      final tools = find.text('TOOLS');
      final barcode = find.text('Barcode printing');
      expect(tools, findsOneWidget);
      expect(t.getTopLeft(barcode).dy, greaterThan(t.getTopLeft(tools).dy));
      await t.ensureVisible(barcode);
      await t.tap(barcode);
      await t.pumpAndSettle();
      expect(find.byType(BarcodePage), findsOneWidget);
      expect(path(t), '/barcodes');
      await t.tap(find.text('Select loaded'));
      await t.pumpAndSettle();
      expect(find.text('Print labels (2)'), findsOneWidget);
      await t.tap(find.byTooltip('Increase quantity'));
      await t.pumpAndSettle();
      expect(find.text('Print labels (4)'), findsOneWidget);
      await t.tap(find.text('Clear selection'));
      await t.pumpAndSettle();
      expect(find.text('Print labels (0)'), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(path(t), '/products');
    },
  );
  testWidgets(
    'Staff product view cannot open an import without its action grant',
    (t) async {
      final f = inv.InventoryFixture(role: 'staff', permissions: ['products']);
      final c = await f.launch(t);
      expect(c.workspace.allowed('/products/import'), isFalse);
      expect(find.byTooltip('Import CSV'), findsNothing);
      expect(c.workspace.allowed('/barcodes'), isTrue);
    },
  );
}
