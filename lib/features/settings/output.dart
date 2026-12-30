part of 'settings.dart';

const _paper = {
  '50mm': '50 mm',
  '58mm': '58 mm',
  '80mm': '80 mm',
  '85mm': '85 mm',
  'a5': 'A5',
  'a4': 'A4',
};

extension _Output on _SettingsState {
  String get format => value('barcode_label_format');
  List<num> get geometry {
    if (barcodeLayouts.containsKey(format)) return barcodeLayouts[format]!;
    final values = [
      for (final k in barcodeGeometryKeys)
        num.tryParse(value('barcode_${k}_mm')) ?? 0,
    ];
    if (format == 'custom_roll') {
      return [values[2], values[3], values[2], values[3], 0, 0, 0, 0];
    }
    return values;
  }

  _Row outputPatch() {
    if (section == 'barcode') {
      final g = geometry;
      if (g.any((n) => !n.isFinite || n < 0) ||
          g[2] <= 0 ||
          g[3] <= 0 ||
          g[2] + g[4] * 2 > g[0] ||
          g[3] + g[5] * 2 > g[1]) {
        throw const ApiException(
          'The sticker and margins must fit on the page.',
        );
      }
      return {
        'barcode_label_format': format,
        for (final (i, key) in barcodeGeometryKeys.indexed)
          'barcode_${key}_mm': g[i],
        for (final key in ['barcode_show_name', 'barcode_show_value'])
          key: value(key),
      };
    }
    return {
      for (final key in [
        'shop_title',
        'receipt_footer',
        'receipt_show_customer',
        'receipt_show_payment_method',
        'receipt_show_price_type',
        'receipt_header_alignment',
        'receipt_margin_left',
        'receipt_margin_right',
        'receipt_line_height',
        'receipt_header_font_size',
        'receipt_body_font_size',
      ])
        key: value(key),
    };
  }

  void queuePreview() {
    debounce?.cancel();
    final id = ++previewId;
    debounce = Timer(const Duration(milliseconds: 300), () async {
      if (!current) return;
      try {
        final result = await api.request(
          '/settings/receipt-preview',
          method: 'POST',
          body: outputPatch(),
        );
        if (!current || id != previewId) return;
        if (result is! Map) throw const ApiException('Preview unavailable.');
        final profile = await ReceiptPrinter.load();
        if (!current || id != previewId) return;
        final bytes = await ReceiptPrinter.preview(result, {
          ...original,
          ...outputPatch(),
        }, profile);
        if (!current || id != previewId) return;
        redraw(() {
          preview = bytes;
          previewPaper = profile['paper'];
          previewError = null;
        });
      } catch (e) {
        if (current && id == previewId) redraw(() => previewError = message(e));
      }
    });
  }

  Future<void> testPrint() => run(() async {
    final setup = section == 'printer';
    final profile = setup ? printerConfig() : await ReceiptPrinter.load();
    if (!current) return;
    if (setup) {
      await savePrinter(profile);
      if (!current) return;
      originalForm = _values();
      dirty = false;
    }
    if (setup && barcodePrinter) {
      final status = await BarcodePrinter.print(
        settings: const {},
        format: profile['testFormat'],
        profile: profile,
        products: const [
          {'name': 'MKPOS TEST', 'barcode': '12345678'},
        ],
        copies: 1,
        title: 'MKPOS Barcode Test',
        allowed: () => current && ModalRoute.of(context)?.isCurrent == true,
      );
      if (!current) return;
      redraw(
        () => notice = switch (status) {
          'sent' => 'Labels sent. Check the printed barcodes.',
          'cancelled' => 'Printing cancelled.',
          _ => 'Print job completed.',
        },
      );
      if (scroll.hasClients) scroll.jumpTo(0);
      return;
    }
    final patch = setup ? <String, dynamic>{} : outputPatch();
    final result = setup
        ? localSample
        : await api.request(
            '/settings/test-print',
            method: 'POST',
            body: patch,
          );
    if (!current) return;
    if (result is! Map) throw const ApiException('No test receipt returned.');
    final status = await ReceiptPrinter.print(
      result,
      {...original, ...patch},
      profile: profile,
      title: 'MKPOS Test Receipt',
      allowed: () => current && ModalRoute.of(context)?.isCurrent == true,
    );
    if (!current) return;
    redraw(
      () => notice = switch (status) {
        'sent' =>
          'Test receipt sent. Verify the text and ending on the printer.',
        'cancelled' => 'Printing cancelled.',
        _ => 'Print job completed.',
      },
    );
    if (scroll.hasClients) scroll.jumpTo(0);
  });
  Future<void> printer() async {
    await open('printer');
    if (!current) return;
    queuePreview();
  }

  Widget choices(String key, Map<String, String> options) => Wrap(
    spacing: 4,
    children: [
      for (final e in options.entries)
        MkChoiceButton(
          label: e.value,
          selected: value(key) == e.key,
          onPressed: () => update(key, e.key),
        ),
    ],
  );
  List<Widget> output() {
    if (section == 'printer') return printerFields();
    if (section == 'receipt') {
      return [
        panel('Receipt layout', [
          action('Printer settings', printer),
        ], 'Printer connection and device paper are configured separately.'),
        panel('Receipt content', [
          field('shop_title', 'Receipt title'),
          field('receipt_footer', 'Footer', lines: 3),
          toggle('receipt_show_customer', 'Show customer'),
          toggle('receipt_show_payment_method', 'Show payment method'),
          toggle('receipt_show_price_type', 'Show price type'),
        ], 'Title, footer and optional sale metadata.'),
        panel('Layout', [
          small('Header alignment'),
          choices('receipt_header_alignment', {
            'left': 'Left',
            'center': 'Center',
            'right': 'Right',
          }),
          number('receipt_margin_left', 'Left margin'),
          number('receipt_margin_right', 'Right margin'),
          number('receipt_line_height', 'Line spacing'),
          number('receipt_header_font_size', 'Header size'),
          number('receipt_body_font_size', 'Body size'),
        ], 'Spacing, alignment and text sizes.'),
        panel('Receipt preview', [
          if (previewError != null)
            MkNotice(message: previewError!)
          else if (preview == null)
            const MkLoadingState()
          else ...[
            small(previewPaper.toUpperCase()),
            Center(
              child: Image.memory(
                preview!,
                gaplessPlayback: true,
                fit: BoxFit.contain,
                semanticLabel: 'Receipt preview on $previewPaper paper',
              ),
            ),
          ],
        ]),
      ];
    }
    final g = geometry;
    int count(num page, num margin, num gap, num label) {
      final n = (page - 2 * margin + gap) / (label + gap);
      return n.isFinite && n > 0 && label > 0 ? (n + 0.00001).floor() : 0;
    }

    final columns = count(g[0], g[4], g[6], g[2]),
        rows = count(g[1], g[5], g[7], g[3]);
    return [
      panel('Label format', [
        action('Barcode printer', () => open('printer?type=barcode')),
        small('Choose the physical sticker stock loaded in the printer.'),
        select('barcode_label_format', 'Sticker paper format', barcodeFormats),
        if (format.startsWith('custom_')) ...[
          number('barcode_label_width_mm', 'Sticker width (mm)'),
          number('barcode_label_height_mm', 'Sticker height (mm)'),
          if (format == 'custom_sheet') ...[
            number('barcode_page_width_mm', 'Page width (mm)'),
            number('barcode_page_height_mm', 'Page height (mm)'),
            number('barcode_margin_x_mm', 'Left margin (mm)'),
            number('barcode_margin_y_mm', 'Top margin (mm)'),
            number('barcode_gap_x_mm', 'Horizontal gap (mm)'),
            number('barcode_gap_y_mm', 'Vertical gap (mm)'),
          ],
        ],
        MkLabel('${g[2]} × ${g[3]} mm sticker'),
        small(
          '$columns columns × $rows rows · ${columns * rows} stickers per page',
        ),
      ]),
      panel('Label content', [
        toggle('barcode_show_name', 'Show product name'),
        toggle('barcode_show_value', 'Show barcode number'),
      ]),
      panel('Live preview', [
        small('Single product sample'),
        Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: g[2].isFinite
                  ? (g[2] * 4).clamp(145, 300).toDouble()
                  : 145,
            ),
            child: Column(
              children: [
                if (value('barcode_show_name') == '1')
                  const MkLabel('Sample Product'),
                SvgPicture.string(
                  pw.Barcode.code128().toSvg(
                    '1234567890',
                    width: 220,
                    height: 52,
                    drawText: false,
                  ),
                  colorFilter: ColorFilter.mode(
                    Theme.of(context).colorScheme.onSurface,
                    BlendMode.srcIn,
                  ),
                ),
                if (value('barcode_show_value') == '1')
                  const Text('1234567890'),
              ],
            ),
          ),
        ),
      ]),
    ];
  }
}
