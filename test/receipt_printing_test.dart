import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mkpos_mobile/core/network/api_client.dart';
import 'package:mkpos_mobile/features/printing/receipt_document.dart';
import 'package:mkpos_mobile/features/printing/receipt_printer.dart';
import 'package:mkpos_mobile/features/settings/settings.dart' show localSample;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'Device paper overrides sale paper while saved layout controls typography',
    () async {
      final doc = ReceiptDocument(
        {
          ...localSample,
          'layout': {
            'paper_size': 'a4',
            'header_alignment': 'right',
            'margin_left': 99,
            'line_height': 0,
            'body_font_size': 10,
          },
        },
        {'receipt_header_alignment': 'left', 'receipt_margin_right': 2},
        '58mm',
      );
      expect(doc.paperWidth, 58);
      expect(doc.marginLeft, 12);
      expect(doc.marginRight, 2);
      expect(doc.lineHeight, 1);
      expect(doc.headerAlignment, 'right');
      final html = await doc.build();
      expect(html, contains('receipt-shell receipt-thermal-paper has-table'));
      expect(html, contains('font-size: 10pt'));
      expect(html, contains('data:font/woff2;base64,'));
      expect(html, contains('မြန်မာစာ'));
      final a4 = await ReceiptDocument(
        localSample,
        {},
        'a4',
        landscape: true,
      ).build();
      expect(a4, contains('size: A4 landscape'));
      expect(a4, contains('receipt-shell receipt-document-paper has-table'));
    },
  );
  test('Allows embedded logo and API markup, escapes text on unsafe or legacy receipts', () {
    const logo =
        '<img class="receipt-logo" src="data:image/png;base64,AA==" alt="">';
    expect(ReceiptDocument({'html': logo}, {}, '50mm').fragment, logo);
    for (final bad in [
      '<img src="https://example.org">',
      '<script>1</script>',
      '<div onclick="foo()">',
      '',
    ]) {
      final value = ReceiptDocument(
        {'html': bad, 'text': 'A & B <test>'},
        {},
        '80mm',
      ).fragment;
      expect(value, contains('A &amp; B &lt;test&gt;'));
      expect(value, isNot(contains('script')));
    }
    expect(
      () => ReceiptDocument({}, {}, '80mm').fragment,
      throwsA(isA<ApiException>()),
    );
  });
  test('A5 uses the portrait invoice layout even after landscape A4', () async {
    final profile = ReceiptPrinter.validate({'paper': 'a5', 'landscape': true});
    final doc = ReceiptPrinter.document(localSample, {}, profile);
    expect(doc.paperWidth, 148);
    expect(doc.contentWidth, 118);
    expect(doc.landscape, isFalse);
    final html = await doc.build();
    expect(html, contains('@page { size: A5; margin: 0 0 18mm; }'));
    expect(html, contains('receipt-shell receipt-document-paper has-table'));
    expect(html, contains('မြန်မာစာ'));
  });
  test('Rejects invalid printer settings before establishing a connection', () {
    for (final bad in [
      {'connection': 'bluetooth', 'address': 'invalid'},
      {'connection': 'tcp', 'host': 'https://pos.local'},
      {'connection': 'tcp', 'host': 'pos.local', 'port': '65536'},
      {'connection': 'tcp', 'host': 'pos.local', 'paper': 'a4'},
      {'connection': 'tcp', 'host': 'pos.local', 'paper': 'a5'},
      {
        'connection': 'bluetooth',
        'address': 'AA:BB:CC:DD:EE:FF',
        'paper': 'a5',
      },
      {'connection': 'tcp', 'host': 'pos.local', 'copies': '11'},
    ]) {
      expect(() => ReceiptPrinter.validate(bad), throwsA(isA<ApiException>()));
    }
  });
  test('Preview and direct print use identical content and recheck access before dispatch', () async {
    final calls = <MethodCall>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(ReceiptPrinter.channel, (call) async {
      calls.add(call);
      return call.method == 'preview' ? Uint8List(1) : 'sent';
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(ReceiptPrinter.channel, null),
    );
    final config = ReceiptPrinter.validate({
      'connection': 'tcp',
      'host': 'pos.local',
      'copies': '2',
    });
    Future<String> send(bool allowed) => ReceiptPrinter.print(
      localSample,
      {},
      profile: config,
      title: 'Test',
      allowed: () => allowed,
    );
    expect(await send(false), 'cancelled');
    expect(calls, isEmpty);
    await ReceiptPrinter.preview(localSample, {}, config);
    expect(await send(true), 'sent');
    expect(calls.map((e) => e.method), ['preview', 'print']);
    expect(calls.last.arguments['html'], calls.first.arguments['html']);
    expect(calls.last.arguments['copies'], 2);
  });
}
