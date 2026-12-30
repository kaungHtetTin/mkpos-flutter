import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart'
    show FlutterSecureStorage;
import 'package:image/image.dart' as img;
import 'package:mkpos_mobile/features/printing/receipt_printer.dart';
import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;

import 'ui_fonts.dart';

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'workspace_navigation_test.dart' as h;
import 'purchase_test.dart' show tap, button;

import 'package:mkpos_mobile/core/ui/mk_ui.dart';
import 'package:mkpos_mobile/features/settings/settings.dart';

final class _Archive extends PlatformFile {
  final Uint8List data = Uint8List.fromList(gzip.encode(utf8.encode("test")));
  @override
  String get name => 'test.mkpos-backup';
  @override
  Uri get uri => Uri.file('/tmp/test.mkpos-backup');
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

class _BackupPicker extends FilePickerPlatform {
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
  }) async => _Archive();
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
    expect(fileName, endsWith('.mkpos-backup'));
    expect(mimeType, 'application/gzip');
    output = utf8.decode(gzip.decode(bytes));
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
        '../artifacts/flutter-device-setup/ui-review/settings-$name.png',
      ).writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
  }

  setUpAll(() async {
    await ReceiptPrinter.document(
      localSample,
      {},
      ReceiptPrinter.defaults,
    ).build();
  });
  final calls = <MethodCall>[];
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    calls.clear();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(ReceiptPrinter.channel, (call) async {
      calls.add(call);
      switch (call.method) {
        case 'preview':
          return img.encodePng(img.Image(width: 16, height: 24));
        case 'list':
          return {
            'items': [
              {'name': 'Thermal Test', 'address': 'AA:BB:CC:DD:EE:FF'},
            ],
            'total': 1,
          };
        case 'check':
          return 'Connection available.';
        case 'labels':
        case 'print':
          return 'sent';
        case 'pair':
          return null;
        default:
          throw MissingPluginException();
      }
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(ReceiptPrinter.channel, null),
    );
  });
  final writes = <Map>[];
  h.Harness fixture({bool staff = false, bool trial = false}) {
    writes.clear();
    final config = <String, dynamic>{
      'shop_name': 'Evergreen Market',
      'currency': 'Ks',
      'language': 'en',
      'shop_phone': '12345',
      'payment_methods': 'Cash,KPay,Credit',
      'admin_pin_set': '1',
      'receipt_header_alignment': 'center',
      'receipt_paper_size': '80mm',
      'receipt_show_customer': '1',
      'receipt_show_payment_method': '1',
      'receipt_show_price_type': '1',
      'receipt_line_height': '1.45',
      'receipt_body_font_size': '8.2',
      'receipt_header_font_size': '11',
      'receipt_margin_left': '3',
      'receipt_margin_right': '3',
      'barcode_label_format': 'sheet_a4_3x8',
      'barcode_show_name': '1',
      'barcode_show_value': '1',
    };
    final prices = ['Retail', 'Wholesale price'];
    late h.Harness app;
    app = h.Harness(
      role: staff ? 'staff' : 'owner',
      sellHandler: (r) async {
        final path = r.url.path.split('/api').last;
        if (path == '/data/export') {
          return http.Response.bytes(
            gzip.encode(utf8.encode('test')),
            200,
            headers: {'content-type': 'application/gzip'},
          );
        }
        if (path == '/data/restore-file') {
          writes.add({'path': path, 'multipart': latin1.decode(r.bodyBytes)});
          return h.response({'ok': true, 'records_restored': 42});
        }
        final body = r.body.isEmpty
            ? <String, dynamic>{}
            : jsonDecode(r.body) as Map<String, dynamic>;
        if (path == '/settings/receipt-preview' ||
            path == '/settings/test-print') {
          return h.response({'text': 'Preview ${body['shop_title']}'});
        }
        if (r.method != 'GET') {
          writes.add({'path': path, 'method': r.method, ...body});
        }
        if (path == '/auth/account-deletion/code') {
          return h.response({
            'challenge': 'a' * 64,
            'email': 'test@example.com',
          });
        }
        if (path == '/auth/account-deletion/confirm') {
          if (body['code'] != '123456') {
            return h.response({'message': 'Incorrect code'}, 422);
          }
          return h.response({'deleted': true, 'scope': body['scope']});
        }
        if (path == '/auth/profile') {
          return h.response({
            ...app.account,
            'user': {...app.account['user'], 'name': body['name']},
            'access_token': 'rotated',
          });
        }
        if (path == '/settings/timezone') {
          return h.response({
            'timezone': body['timezone'] ?? 'Asia/Yangon',
            'options': ['Asia/Yangon', 'Asia/Bangkok'],
          });
        }
        if (path == '/settings') {
          if (body['shop_name'] == 'Bad') {
            return h.response({
              'message': 'Invalid',
              'errors': {
                'shop_name': ['Choose another name.'],
              },
            }, 422);
          }
          config.addAll(body);
          app.metadata['language'] = config['language'];
          return h.response(config);
        }
        if (path.startsWith('/price-types')) {
          if (r.method == 'POST') prices.add(body['name']);
          if (r.method == 'DELETE') {
            prices.remove(Uri.decodeComponent(path.split('/').last));
          }
          return h.response({
            'items': prices,
            'rules': [],
            'usage': {'Retail': 3},
          });
        }
        if (path == '/data/status') {
          return h.response({
            'ok': true,
            'total_records': 32,
            'schema_version': 2,
          });
        }
        if (path == '/data/reset') {
          return h.response({'ok': true, 'records_cleared': 32});
        }
        if (path == '/contact-settings') {
          return h.response({'email': 'support@example.com'});
        }
        return h.response({'items': []});
      },
    );
    if (trial) app.account['subscription']['access_type'] = 'trial';
    return app;
  }

  Finder input(String key) => find.byKey(ValueKey('setting-$key'));
  Future<void> go(WidgetTester t, String id) async {
    await tap(t, find.text(settingsSections[id]!.$1));
    expect(
      t.widget<SettingsPage>(find.byType(SettingsPage).last).parts.last,
      id,
    );
  }

  Future<void> back(WidgetTester t) async {
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
  }

  testWidgets('Device haptics persist independently of shop settings', (
    t,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    addTearDown(() => MkHaptics.enabled.value = true);
    final app = fixture();
    await app.launch(t, initialPath: '/settings');
    await tap(t, find.text('Haptic feedback'));
    expect(MkHaptics.enabled.value, isFalse);
    MkHaptics.enabled.value = true;
    await MkHaptics.restore();
    await t.pumpAndSettle();
    expect(MkHaptics.enabled.value, isFalse);
    expect(app.businessRequests.where((r) => r.method != 'GET'), isEmpty);
  });
  testWidgets(
    'Personalization saves per account, updates the live bar and resets',
    (t) async {
      FlutterSecureStorage.setMockInitialValues({});
      final app = fixture();
      await app.launch(t, initialPath: '/settings', width: 360);
      await go(t, 'appearance');
      expect(find.text('Landing page'), findsOneWidget);
      await tap(t, find.byKey(const ValueKey('appearance-dark')));
      expect(
        Theme.of(t.element(find.text('Landing page'))).brightness,
        Brightness.dark,
      );
      await tap(t, find.text('Interface animations'));
      expect(
        MediaQuery.disableAnimationsOf(
          t.element(find.text('Interface animations')),
        ),
        isTrue,
      );
      await tap(t, find.text('Grid view'));
      await tap(t, find.text('Automatic'));
      await tap(t, find.text('Products').last);
      await tap(t, find.byKey(const ValueKey('pin-sales')));
      await tap(t, find.byKey(const ValueKey('pin-customers')));
      expect(find.byKey(const ValueKey('bottom-customers')), findsOneWidget);
      expect(find.byKey(const ValueKey('bottom-sales')), findsNothing);
      await capture(t, 'appearance');
      await t.pumpWidget(const SizedBox.shrink());
      await t.pumpAndSettle();
      t.platformDispatcher.clearDefaultRouteNameTestValue();
      await fixture().launch(t, width: 360);
      expect(h.route(t), '/products');
      expect(find.byKey(const ValueKey('bottom-customers')), findsOneWidget);
      await h.bottomTo(t, 'customers');
      expect(h.route(t), '/customers');
      await h.drawerTo(t, 'settings');
      await go(t, 'appearance');
      expect(
        MediaQuery.disableAnimationsOf(
          t.element(find.text('Interface animations')),
        ),
        isTrue,
      );
      await tap(t, find.text('Reset personalization'));
      expect(
        MediaQuery.disableAnimationsOf(
          t.element(find.text('Interface animations')),
        ),
        isFalse,
      );
      expect(find.byKey(const ValueKey('bottom-sales')), findsOneWidget);
      expect(
        Theme.of(t.element(find.text('Landing page'))).brightness,
        Brightness.light,
      );
    },
  );
  testWidgets(
    'Owner can start directly on the overview and return to Reports',
    (t) async {
      await fixture().launch(t, initialPath: '/settings', width: 360);
      await go(t, 'appearance');
      await tap(t, find.text('Automatic'));
      await tap(t, find.text('Business overview'));
      await t.pumpWidget(const SizedBox.shrink());
      await t.pumpAndSettle();
      t.platformDispatcher.clearDefaultRouteNameTestValue();
      await fixture().launch(t, width: 360);
      expect(h.route(t), '/reports/overview');
      await back(t);
      expect(h.route(t), '/reports');
    },
  );
  testWidgets('Orb shrinks while scrolling and restores its touch area', (
    t,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    await fixture().launch(t, initialPath: '/settings', width: 360);
    final orb = find.byKey(const ValueKey('wyne-wyne-orb'));
    final gesture = await t.startGesture(
      t.getCenter(find.text('Business').first),
    );
    await gesture.moveBy(const Offset(0, -120));
    await t.pump();
    await t.pump(const Duration(milliseconds: 200));
    Iterable<double> scales() => t
        .widgetList<AnimatedScale>(
          find.descendant(of: orb, matching: find.byType(AnimatedScale)),
        )
        .map((w) => w.scale);
    expect(scales(), contains(.62));
    expect(t.getSize(orb), const Size.square(48));
    await gesture.up();
    await t.pumpAndSettle();
    expect(scales(), isNot(contains(.62)));
  });
  testWidgets(
    'Wyne Wyne shortcut switches between floating, header and hidden',
    (t) async {
      FlutterSecureStorage.setMockInitialValues({});
      await fixture().launch(t, initialPath: '/settings');
      final orb = find.byKey(const ValueKey('wyne-wyne-orb'));
      expect(orb, findsOneWidget);
      for (final mode in ['App bar button', 'Hidden', 'Floating assistant']) {
        await tap(t, find.text('Wyne Wyne shortcut'));
        expect(orb, findsNothing);
        await tap(t, find.text(mode));
        expect(
          orb,
          mode == 'Floating assistant' ? findsOneWidget : findsNothing,
        );
        expect(
          find.byTooltip('MKPOS AI assistant'),
          mode == 'Hidden' ? findsNothing : findsOneWidget,
        );
        expect(h.route(t), '/settings');
      }
    },
  );

  testWidgets(
    'Settings matches grouped menu, Back retains scroll without requests',
    (t) async {
      final app = fixture();
      await app.launch(t, width: 360);
      await h.drawerTo(t, 'settings');
      await capture(t, 'home');
      for (final id in settingsSections.keys) {
        await go(t, id);
        await t.pump(const Duration(milliseconds: 400));
        await t.pumpAndSettle();
        await capture(t, id);
        expect(find.text('Try again'), findsNothing);
        final before = app.businessRequests.length;
        await back(t);
        expect(h.route(t), '/settings');
        expect(app.businessRequests, hasLength(before));
        expect(
          find.text(settingsSections[id]!.$1).hitTestable(),
          findsOneWidget,
        );
      }
      expect(writes, isEmpty);
    },
  );
  testWidgets(
    'Staff sees personal preferences and device sections and cannot reach owner settings',
    (t) async {
      await fixture(staff: true).launch(t, initialPath: '/settings/shop');
      expect(find.text('Owner access required.'), findsOneWidget);
      await back(t);
      for (final id in settingsSections.keys) {
        expect(
          find.text(settingsSections[id]!.$1),
          [
                'account',
                'receipt',
                'printer',
                'barcode',
                'appearance',
                'about',
              ].contains(id)
              ? findsOneWidget
              : findsNothing,
        );
      }
      await go(t, 'barcode');
      await tap(t, find.text('Show product name'));
      await button(t, 'Save barcode');
      expect(writes.single['barcode_show_name'], '0');
      expect(writes.single.containsKey('payment_methods'), isFalse);
    },
  );
  testWidgets('Business validation retains input and sends only this section', (
    t,
  ) async {
    await fixture().launch(t, initialPath: '/settings/shop');
    await t.enterText(input('shop_name'), 'Bad');
    await button(t, 'Save shop');
    expect(find.text('Choose another name.'), findsWidgets);
    expect(find.text('Bad'), findsOneWidget);
    await t.enterText(input('shop_name'), 'Orchard');
    await button(t, 'Save shop');
    expect(writes.last['shop_name'], 'Orchard');
    expect(writes.last.containsKey('receipt_footer'), isFalse);
    expect(h.route(t), '/settings');
  });
  testWidgets('Wide account settings keep draft when the section rail closes', (
    t,
  ) async {
    await fixture().launch(t, initialPath: '/settings/account', width: 1366);
    expect(
      t.getCenter(input('name')).dx,
      lessThan(t.getCenter(input('current_password')).dx),
    );
    await capture(t, 'account-wide');
    await t.enterText(input('name'), 'Retained draft');
    t.view.physicalSize = const Size(393, 850);
    await t.pumpAndSettle();
    expect(find.text('Retained draft'), findsWidgets);
    expect(
      t.getCenter(input('name')).dy,
      lessThan(t.getCenter(input('current_password')).dy),
    );
  });
  testWidgets('Account requires password and retains the rotated login token', (
    t,
  ) async {
    final app = fixture();
    await app.launch(t, initialPath: '/settings/account');
    await button(t, 'Save account');
    expect(writes, isEmpty);
    await t.enterText(input('name'), 'Mia');
    await t.enterText(input('current_password'), 'examplePass');
    await button(t, 'Save account');
    expect(writes.single['name'], 'Mia');
    expect(await app.api.tokens.read(), 'rotated');
    await go(t, 'account');
    expect(find.text('Mia'), findsWidgets);
    expect(find.text('examplePass'), findsNothing);
  });
  testWidgets('Receipt draft survives Printer and saves independently', (
    t,
  ) async {
    await fixture().launch(t, initialPath: '/settings/receipt');
    await t.enterText(input('shop_title'), 'New title');
    await t.pump(const Duration(milliseconds: 400));
    await t.pumpAndSettle();
    expect(calls.last.method, 'preview');
    expect(calls.last.arguments['html'], contains('Preview New title'));
    await button(t, 'Printer settings');
    await tap(t, find.text('58 mm'));
    await button(t, 'Save printer');
    expect(writes, isEmpty);
    expect((await ReceiptPrinter.load())['paper'], '58mm');
    await t.pump(const Duration(milliseconds: 400));
    await t.pumpAndSettle();
    expect(calls.last.arguments['paper'], '58mm');
    expect(find.text('New title'), findsOneWidget);
    await button(t, 'Save receipt');
    expect(writes.last['shop_title'], 'New title');
    expect(writes.last.containsKey('receipt_paper_size'), isFalse);
  });
  testWidgets('A5 test print and receipt preview use the saved device paper', (
    t,
  ) async {
    await fixture().launch(t, initialPath: '/settings/receipt', width: 360);
    await t.enterText(input('shop_title'), 'A5 preview');
    await button(t, 'Printer settings');
    await tap(t, find.text('A5'));
    await button(t, 'Check connection');
    expect(calls.where((c) => c.method == 'print'), isEmpty);
    await button(t, 'Test print');
    final job = calls.singleWhere((c) => c.method == 'print');
    expect(job.arguments['connection'], 'system');
    expect(job.arguments['paper'], 'a5');
    expect(job.arguments['html'], contains('size: A5;'));
    await back(t);
    await t.pump(const Duration(milliseconds: 400));
    await t.pumpAndSettle();
    expect(h.route(t), '/settings/receipt');
    expect(find.text('A5 preview'), findsOneWidget);
    expect(calls.last.method, 'preview');
    expect(calls.last.arguments['paper'], 'a5');
    expect(calls.last.arguments['html'], contains('Preview A5 preview'));
    expect(writes, isEmpty);
  });
  testWidgets(
    'Network check sends no receipt and local test saves only on device',
    (t) async {
      await fixture().launch(t, initialPath: '/settings/printer');
      await tap(t, find.text('A5'));
      await tap(t, find.byKey(const ValueKey('printer-tcp')));
      expect(find.text('A5'), findsNothing);
      await button(t, 'Check connection');
      expect(find.textContaining('Enter an IP address'), findsOneWidget);
      expect(calls, isEmpty);
      await t.enterText(input('host'), '192.168.0.10');
      await button(t, 'Check connection');
      expect(calls.single.method, 'check');
      expect(calls.single.arguments.containsKey('html'), isFalse);
      expect(calls.single.arguments['port'], 9100);
      expect(calls.single.arguments['paper'], '80mm');
      await button(t, 'Test print');
      expect(calls.last.method, 'print');
      expect(calls.last.arguments['html'], contains('MKPOS PRINT TEST'));
      expect((await ReceiptPrinter.load())['host'], '192.168.0.10');
      expect(writes, isEmpty);
    },
  );
  testWidgets(
    'Paired Classic printer supports refresh, selection and device save',
    (t) async {
      await fixture().launch(t, initialPath: '/settings/printer');
      await tap(t, find.byKey(const ValueKey('printer-bluetooth')));
      expect(find.text('A5'), findsNothing);
      expect(calls.single.method, 'list');
      await button(t, 'Open pairing');
      await button(t, 'Refresh paired devices');
      expect(calls.map((c) => c.method), ['list', 'pair', 'list']);
      await tap(t, find.text('Thermal Test'));
      await button(t, 'Save printer');
      expect((await ReceiptPrinter.load())['address'], 'AA:BB:CC:DD:EE:FF');
      expect(writes, isEmpty);
    },
  );
  testWidgets(
    'Barcode printer saves a separate local profile and tests one label',
    (t) async {
      await fixture().launch(t, initialPath: '/settings/printer', width: 360);
      await tap(t, find.text('Barcode printer'));
      await tap(t, find.byKey(const ValueKey('printer-tcp')));
      await capture(t, 'barcode-printer');
      await button(t, 'Check connection');
      expect(find.textContaining('Enter an IP address'), findsOneWidget);
      await t.enterText(input('host'), '192.168.1.9');
      await tap(t, find.text('ZPL'));
      await tap(t, find.text('300 dpi'));
      await button(t, 'Check connection');
      expect(calls.single.method, 'check');
      expect((await BarcodePrinter.load())['connection'], 'system');
      await button(t, 'Test print');
      expect(calls.last.method, 'labels');
      final job = calls.last.arguments;
      expect(job['protocol'], 'zpl');
      expect(job['widthDots'], 480);
      expect(job['heightDots'], 360);
      expect(job['labelCopies'], 1);
      expect(job['labels'].single['value'], '12345678');
      expect((await BarcodePrinter.load())['host'], '192.168.1.9');
      await tap(t, find.text('Receipt printer'));
      expect(find.text('A5'), findsOneWidget);
      await tap(t, find.text('58 mm'));
      await button(t, 'Save printer');
      expect((await ReceiptPrinter.load())['paper'], '58mm');
      expect((await BarcodePrinter.load())['protocol'], 'zpl');
      expect(writes, isEmpty);
    },
  );
  testWidgets(
    'Barcode settings retain the draft across printer Back and save',
    (t) async {
      final app = fixture();
      await app.launch(t, initialPath: '/settings/barcode', width: 360);
      await tap(t, find.text('Show product name'));
      final requests = app.businessRequests.length;
      await button(t, 'Barcode printer');
      expect(find.text('Test label size'), findsOneWidget);
      await back(t);
      expect(h.route(t), '/settings/barcode');
      await button(t, 'Barcode printer');
      await tap(t, find.byKey(const ValueKey('printer-bluetooth')));
      await button(t, 'Refresh paired devices');
      await tap(t, find.text('Thermal Test'));
      await tap(t, find.text('ESC/POS'));
      await button(t, 'Save printer');
      expect(h.route(t), '/settings/barcode');
      expect(app.businessRequests.length, requests);
      expect((await BarcodePrinter.load())['address'], 'AA:BB:CC:DD:EE:FF');
      expect((await ReceiptPrinter.load())['connection'], 'system');
      await button(t, 'Save barcode');
      expect(writes.single['barcode_show_name'], '0');
    },
  );
  testWidgets(
    'Barcode printer protects unsaved changes and returns without a refetch',
    (t) async {
      final app = fixture();
      await app.launch(t, initialPath: '/settings/barcode', width: 360);
      await capture(t, 'barcode');
      final requests = app.businessRequests.length;
      await button(t, 'Barcode printer');
      await tap(t, find.byKey(const ValueKey('printer-tcp')));
      await t.enterText(input('host'), 'printer.local');
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pumpAndSettle();
      await tap(t, find.text('Receipt printer'));
      expect(find.text('Unsaved changes'), findsOneWidget);
      await back(t);
      expect(find.text('printer.local'), findsOneWidget);
      await tap(t, find.text('Receipt printer'));
      await button(t, 'Discard');
      expect(find.text('A5'), findsOneWidget);
      await tap(t, find.text('Barcode printer'));
      expect(find.text('printer.local'), findsNothing);
      await tap(t, find.byTooltip('Back'));
      expect(h.route(t), '/settings/barcode');
      await button(t, 'Barcode printer');
      await button(t, 'Cancel');
      expect(h.route(t), '/settings/barcode');
      expect(app.businessRequests.length, requests);
      expect((await BarcodePrinter.load())['connection'], 'system');
      expect(writes, isEmpty);
    },
  );
  testWidgets('Price type create, edit, protected delete and cancel', (
    t,
  ) async {
    await fixture().launch(t, initialPath: '/settings/prices');
    await tap(t, find.byTooltip('New price type'));
    await t.enterText(input('name'), 'Partner');
    await tap(t, find.text('Automatic'));
    await t.enterText(input('markup_percent'), '20');
    await t.pumpAndSettle();
    expect(find.textContaining('1200.'), findsOneWidget);
    await button(t, 'Save price type');
    expect(find.text('Partner'), findsOneWidget);
    expect(writes.single['pricing_mode'], 'automatic');
    await tap(t, find.byTooltip('Actions for Retail'));
    await tap(t, find.text('Delete price type'));
    expect(find.text('Edit price type'), findsOneWidget);
    await tap(t, find.byTooltip('Close panel'));
    await tap(t, find.byTooltip('Actions for Wholesale price'));
    await tap(t, find.text('Edit price type'));
    expect(find.text('Wholesale price'), findsOneWidget);
    await button(t, 'Save price type');
    expect(writes.last['method'], 'PUT');
    await tap(t, find.byTooltip('Actions for Partner'));
    await tap(t, find.text('Delete price type'));
    await tap(t, find.text('Delete'));
    expect(find.text('Partner'), findsNothing);
    expect(writes.last['method'], 'DELETE');
  });
  testWidgets('Time zone, language, PIN and method changes', (t) async {
    await fixture().launch(t, initialPath: '/settings/timezone');
    await button(t, 'Asia/Yangon');
    await tap(t, find.text('Asia/Bangkok'));
    await button(t, 'Save time zone');
    expect(writes.single['expected_timezone'], 'Asia/Yangon');
    await go(t, 'security');
    await t.enterText(input('admin_pin'), '1234');
    await button(t, 'Save security');
    expect(writes.last['admin_pin'], '1234');
    await go(t, 'payments');
    await tap(t, find.byTooltip('Remove KPay'));
    await button(t, 'Add payment method');
    await t.enterText(find.byType(EditableText).last, 'Wallet');
    await button(t, 'Save methods');
    expect(writes.last['payment_methods'], 'Cash,Credit,Wallet');
    await go(t, 'language');
    await tap(t, find.text('မြန်မာ'));
    await button(t, 'Save language');
    expect(writes.last['language'], 'my');
  });
  testWidgets(
    'Data tools restrict trial access and require explicit reset confirmation',
    (t) async {
      await fixture(trial: true).launch(t, initialPath: '/settings/data');
      expect(
        t
            .widget<MkButton>(find.widgetWithText(MkButton, 'Download backup'))
            .onPressed,
        isNull,
      );
      await button(t, 'Reset business data');
      await button(t, 'Reset business data');
      expect(find.text('Type RESET exactly.'), findsOneWidget);
      await t.enterText(input('confirmation'), 'RESET');
      await t.enterText(input('admin_pin'), '1234');
      await button(t, 'Reset business data');
      await tap(t, find.text('Cancel').last);
      expect(writes, isEmpty);
      await button(t, 'Reset business data');
      await tap(t, find.text('Reset'));
      expect(writes.single['path'], '/data/reset');
      expect(h.route(t), '/settings/data');
    },
  );
  testWidgets(
    'Paid backup uses device file saving and restore requires file, text and PIN',
    (t) async {
      final previous = FilePickerPlatform.instance;
      final picker = _BackupPicker();
      FilePickerPlatform.instance = picker;
      addTearDown(() => FilePickerPlatform.instance = previous);
      await fixture().launch(t, initialPath: '/settings/data');
      await button(t, 'Download backup');
      expect(picker.output, 'test');
      await button(t, 'Restore backup');
      await button(t, 'Restore backup');
      expect(find.text('Choose a backup file.'), findsOneWidget);
      await button(t, 'Choose backup file');
      await t.enterText(input('confirmation'), 'RESTORE');
      await button(t, 'Restore backup');
      expect(writes, isEmpty);
      await t.enterText(input('admin_pin'), '1234');
      await button(t, 'Restore backup');
      await tap(t, find.text('Restore'));
      expect(writes.single['multipart'], contains('RESTORE'));
      expect(writes.single['multipart'], contains('test.mkpos-backup'));
      expect(h.route(t), '/settings/data');
    },
  );
  testWidgets(
    'Settings app bar, Cancel and deletion sheet leave account unchanged',
    (t) async {
      await fixture().launch(t, initialPath: '/settings');
      await go(t, 'account');
      await t.enterText(input('name'), 'Unsaved');
      await button(t, 'Request account deletion');
      await tap(t, find.byTooltip('Close panel'));
      expect(find.text('Unsaved'), findsWidgets);
      await tap(t, find.byTooltip('Back'));
      expect(find.text('Unsaved changes'), findsOneWidget);
      await button(t, 'Discard');
      await go(t, 'account');
      expect(find.text('Unsaved'), findsNothing);
      await button(t, 'Cancel');
      expect(writes, isEmpty);
      expect(h.route(t), '/settings');
    },
  );
  testWidgets(
    'Account deletion backup, restart and Cancel leave the owner signed in',
    (t) async {
      final previous = FilePickerPlatform.instance;
      final picker = _BackupPicker();
      FilePickerPlatform.instance = picker;
      addTearDown(() => FilePickerPlatform.instance = previous);
      final app = fixture();
      await app.launch(
        t,
        width: 320,
        scale: 1.4,
        initialPath: '/settings/account',
      );
      await button(t, 'Delete account');
      await button(t, 'Download backup');
      expect(picker.output, 'test');
      await t.enterText(
        find.byKey(const ValueKey('delete-password')),
        'password123',
      );
      await button(t, 'Send code');
      await button(t, 'Request a new code');
      expect(find.byKey(const ValueKey('delete-password')), findsOneWidget);
      await button(t, 'Cancel');
      expect(writes.single['path'], '/auth/account-deletion/code');
      expect(h.route(t), '/settings/account');
      expect(await app.api.tokens.read(), isNotNull);
    },
  );
  for (final staff in [false, true]) {
    testWidgets(
      'Permanent deletion guards scope and clears login for staff=$staff',
      (t) async {
        final app = fixture(staff: staff);
        await app.launch(t, initialPath: '/settings/account');
        await t.enterText(input('name'), 'Unsaved');
        await button(t, 'Delete account');
        expect(
          find.text('Download backup'),
          staff ? findsNothing : findsOneWidget,
        );
        expect(
          find.textContaining(
            staff ? 'Your staff account' : 'Your entire business',
          ),
          findsOneWidget,
        );
        await back(t);
        expect(find.text('Unsaved'), findsWidgets);
        await button(t, 'Delete account');
        await button(t, 'Send code');
        expect(writes, isEmpty);
        await t.enterText(
          find.byKey(const ValueKey('delete-password')),
          'password123',
        );
        await button(t, 'Send code');
        expect(writes.single['scope'], staff ? 'account' : 'business');
        final code = find.byKey(const ValueKey('delete-code'));
        await t.enterText(code, '123456');
        await tap(t, find.byKey(const ValueKey('deletion-submit')));
        await tap(
          t,
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Cancel'),
          ),
        );
        expect(writes, hasLength(1));
        await t.enterText(code, '000000');
        await tap(t, find.byKey(const ValueKey('deletion-submit')));
        await tap(t, find.text('Delete permanently'));
        expect(find.text('Incorrect code'), findsOneWidget);
        expect(await app.api.tokens.read(), isNotNull);
        await t.enterText(code, '123456');
        await tap(t, find.byKey(const ValueKey('deletion-submit')));
        await tap(t, find.text('Delete permanently'));
        expect(writes.last['code'], '123456');
        expect(writes.last.containsKey('current_password'), isFalse);
        expect(await app.api.tokens.read(), isNull);
        expect(find.text('Your account has been deleted.'), findsOneWidget);
        expect(find.byType(SettingsPage), findsNothing);
      },
    );
  }
  testWidgets('Large text settings menu and forms fit narrow devices', (
    t,
  ) async {
    await fixture().launch(t, width: 320, scale: 1.7, initialPath: '/settings');
    for (final id in [
      'shop',
      'account',
      'payments',
      'receipt',
      'barcode',
      'printer',
      'security',
      'timezone',
    ]) {
      await go(t, id);
      await back(t);
    }
    expect(t.takeException(), isNull);
  });
}
