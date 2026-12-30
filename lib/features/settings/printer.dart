part of 'settings.dart';

/// A local test remains usable without an internet connection.
const localSample = <String, dynamic>{
  'text': 'MKPOS PRINT TEST\nမြန်မာစာ စမ်းသပ်ရန်\nSample item     1,000 Ks\nTotal       1,000 Ks\nEnd of test receipt',
  'html': '''<div class="receipt-document">
 <div class="receipt-document-heading"><header class="receipt-shop-header">
 <div class="shop-name">MKPOS PRINT TEST</div><div class="shop-title">မြန်မာစာ စမ်းသပ်ရန်</div></header>
 <div class="receipt-meta"><div class="receipt-row"><span>Invoice</span><strong>TEST</strong></div>
 <div class="receipt-row"><span>Payment</span><strong>Cash</strong></div></div></div>
 <div class="receipt-rule"></div><div class="receipt-items"><div class="receipt-item">
 <div class="receipt-item-name">Sample item</div><div class="receipt-row receipt-item-amount"><span>2 × 500</span><strong>1,000 Ks</strong></div></div></div>
 <table class="receipt-items-table"><thead><tr><th>Product</th><th>Type</th><th>Qty</th><th>FOC</th><th>Unit price</th><th>Amount</th></tr></thead>
 <tbody><tr><td>Sample item</td><td>Retail</td><td>2</td><td>0</td><td>500 Ks</td><td>1,000 Ks</td></tr></tbody></table>
 <div class="receipt-rule"></div><div class="receipt-totals"><div class="receipt-row receipt-total"><span>Total</span><strong>1,000 Ks</strong></div></div>
 <div class="receipt-rule"></div><div class="receipt-footer receipt-footer--thermal">End of test receipt</div>
 <div class="receipt-page-footer">End of test receipt</div></div>''',
};

extension _Printer on _SettingsState {
  Future<PrinterConfig> loadPrinter() async {
    try {
      return barcodePrinter
          ? await BarcodePrinter.load()
          : await ReceiptPrinter.load();
    } on ApiException catch (e) {
      if (current) notice = e.message;
      return barcodePrinter
          ? {...BarcodePrinter.defaults}
          : {...ReceiptPrinter.defaults};
    }
  }

  PrinterConfig printerConfig() => barcodePrinter
      ? BarcodePrinter.validate(draft)
      : ReceiptPrinter.validate(draft);

  Future<void> savePrinter(PrinterConfig profile) => barcodePrinter
      ? BarcodePrinter.save(profile)
      : ReceiptPrinter.save(profile);

  Future<void> choosePrinter(bool barcode) async {
    if (barcode == barcodePrinter ||
        busy ||
        !await _leave() ||
        !mounted ||
        !current) {
      return;
    }
    if (ModalRoute.of(context)?.isCurrent != true) return;
    FocusScope.of(context).unfocus();
    redraw(() {
      ++listId;
      listing = false;
      listError = notice = null;
      errors.clear();
      paired.clear();
      pairedTotal = null;
      barcodePrinter = barcode;
      dirty = false;
      originalForm = null;
      loading = true;
    });
    await load();
  }

  void connection(String? mode) {
    if (mode == null || mode == value('connection')) return;
    ++listId;
    listing = false;
    listError = null;
    notice = null;
    errors.clear();
    if (!ReceiptPrinter.supportsPaper(mode, value('paper'))) {
      draft['paper'] = ReceiptPrinter.defaults['paper'];
    }
    update('connection', mode);
    if (mode == 'bluetooth') unawaited(listPaired(reset: true));
  }

  Future<void> listPaired({bool reset = false}) async {
    if (listing || !current) return;
    final id = ++listId;
    redraw(() {
      listing = true;
      listError = null;
      if (reset) {
        paired.clear();
        pairedTotal = null;
      }
    });
    try {
      final response = await ReceiptPrinter.invoke<Map>('list', {
        'offset': paired.length,
      });
      if (!current || id != listId) return;
      for (final row in response['items'] as List) {
        paired[row['address']] = row['name'];
      }
      pairedTotal = response['total'] as int;
    } catch (e) {
      if (current && id == listId) listError = message(e);
    } finally {
      if (current && id == listId) redraw(() => listing = false);
    }
  }

  Widget printerSwitch(String key, String label) => SwitchListTile(
    contentPadding: EdgeInsets.zero,
    title: MkLabel(label, style: Theme.of(context).textTheme.bodyMedium),
    value: draft[key] == true,
    onChanged: (v) => update(key, v),
  );

  List<Widget> printerFields() {
    final mode = value('connection'),
        system = mode == 'system',
        bt = mode == 'bluetooth';
    return [
      panel('Connection type', [
        Wrap(
          spacing: MkSpace.xs,
          children: [
            for (final (barcode, label) in const [
              (false, 'Receipt printer'),
              (true, 'Barcode printer'),
            ])
              MkChoiceButton(
                label: label,
                selected: barcodePrinter == barcode,
                onPressed: () => choosePrinter(barcode),
              ),
          ],
        ),
        if (ReceiptPrinter.android)
          RadioGroup<String>(
            groupValue: mode,
            onChanged: connection,
            child: Column(
              children: [
                for (final (id, label, desc) in const [
                  (
                    'system',
                    'Android print dialog / PDF',
                    'Choose a printer or Save as PDF.',
                  ),
                  (
                    'tcp',
                    'Network thermal / emulator',
                    'Connect to an ESC/POS printer on your local network.',
                  ),
                  (
                    'bluetooth',
                    'Bluetooth Classic thermal',
                    'Choose a paired Classic ESC/POS printer.',
                  ),
                ])
                  RadioListTile<String>(
                    key: ValueKey('printer-$id'),
                    value: id,
                    contentPadding: EdgeInsets.zero,
                    title: MkLabel(
                      label,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    subtitle: small(
                      barcodePrinter && id != 'system'
                          ? (id == 'tcp'
                                ? 'Connect to a label printer on your local network.'
                                : 'Choose a paired Classic printer.')
                          : desc,
                    ),
                  ),
              ],
            ),
          )
        else
          row(
            MkIcons.printer,
            'System printer',
            'Select a printer in the system dialog.',
            null,
          ),
      ], 'Printer settings are saved on this device only.'),
      panel('Print settings', [
        if (barcodePrinter) ...[
          small(
            'Set label size and content in Settings > Barcode. Copies are chosen when printing.',
          ),
          if (!system) ...[
            small('Printer language'),
            choices('protocol', BarcodePrinter.protocols),
            small('Printer resolution'),
            choices('dpi', BarcodePrinter.resolutions),
            small(
              'Direct printing requires thermal roll stock. Use System print for sticker sheets.',
            ),
          ],
          select('testFormat', 'Test label size', {
            for (final e in barcodeFormats.entries)
              if (e.key.startsWith('roll_')) e.key: e.value,
          }),
        ] else ...[
          small('Paper size'),
          choices('paper', {
            for (final e in _paper.entries)
              if (ReceiptPrinter.supportsPaper(mode, e.key)) e.key: e.value,
          }),
          if (system && ReceiptPrinter.android) ...[
            printerSwitch('color', 'Color output'),
            if (value('paper') == 'a4')
              printerSwitch('landscape', 'Landscape for A4 documents'),
            small(
              value('paper') == 'a5'
                  ? 'Choose an A5 printer or Save as PDF, then check that the paper size is A5.'
                  : 'Choose the printer and number of copies in the Android print dialog.',
            ),
          ],
        ],
        if (mode == 'tcp') ...[
          field('host', 'Printer IP / hostname', type: TextInputType.url),
          number('port', 'Port'),
          small(
            barcodePrinter ? 'Usually port 9100. Use a trusted local network.' : 'Usually port 9100. Use a trusted local network and a printer that supports ESC/POS.',
          ),
        ],
        if (bt) ...[
          select('bluetooth_mode', 'Bluetooth print mode', {
            'standard': 'Standard',
            'compatibility': 'Compatibility (slower)',
          }),
          small(
            barcodePrinter
                ? 'Pair in Android Settings, then refresh the list. BLE-only printers are unsupported.'
                : 'Use Compatibility if receipts are incomplete. Pair in Android Settings, then refresh the list. BLE-only printers are unsupported.',
          ),
          action(
            'Open pairing',
            listing
                ? null
                : () => run(() async {
                    await ReceiptPrinter.invoke<void>('pair');
                  }),
          ),
          action(
            'Refresh paired devices',
            listing ? null : () => listPaired(reset: true),
          ),
          small(
            'Selected printer · ${paired[value('address')] ?? (value('address').isEmpty ? 'None' : value('address'))}',
          ),
          if (paired.isNotEmpty)
            RadioGroup<String>(
              groupValue: value('address'),
              onChanged: (v) => update('address', v),
              child: Column(
                children: [
                  for (final e in paired.entries)
                    RadioListTile<String>(
                      value: e.key,
                      contentPadding: EdgeInsets.zero,
                      title: Text(e.value),
                      subtitle: small(e.key),
                    ),
                ],
              ),
            ),
          if (listing) small('Loading paired devices…'),
          if (!listing && listError != null && paired.isEmpty)
            MkEmptyState.failure(
              title: 'Unable to load paired devices',
              message: listError!,
              onRetry: () => listPaired(reset: true),
            )
          else if (listError != null)
            MkNotice(message: listError!, tone: MkTone.danger),
          if (!listing && listError == null && pairedTotal == 0)
            const MkEmptyState(
              title: 'No paired Classic devices found.',
              message:
                  'Pair your printer in Bluetooth settings, then scan again.',
              icon: MkIcons.printer,
            ),
          if (!listing &&
              paired.isNotEmpty &&
              (listError != null || paired.length < (pairedTotal ?? 0)))
            action(
              listError == null ? 'Load more' : 'Retry',
              () => listPaired(reset: pairedTotal == null),
            ),
        ],
        if (!system && !barcodePrinter) ...[
          number('copies', 'Copies'),
          printerSwitch('cut', 'Cut paper automatically'),
          small(
            'Choose 1–10 copies. Enable cutting only if the printer has a cutter.',
          ),
        ],
      ]),
      panel('Connection & test', [
        action(
          'Check connection',
          listing
              ? null
              : () => run(() async {
                  final result = await ReceiptPrinter.check(printerConfig());
                  if (current) {
                    redraw(() => notice = result);
                    if (scroll.hasClients) scroll.jumpTo(0);
                  }
                }),
        ),
        action('Test print', listing ? null : testPrint),
        small(
          barcodePrinter
              ? 'Test print saves this printer and sends one sample label.'
              : 'Test print saves these settings and prints a local sample. A connection check sends no receipt.',
        ),
      ]),
      if (busy) small('Working… Finish or cancel any open print dialog.'),
    ];
  }
}
