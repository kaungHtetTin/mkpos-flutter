// Adapted from mobile/src/utils/printing.js. Keep the invoice and roll layouts in sync.
part of 'receipt_document.dart';

extension on ReceiptDocument {
  String get css =>
      """
    * { box-sizing: border-box; }
    html, body { margin: 0; padding: 0; background: #fff; color: #000; }
    
    body { width: 100%; font-family: MKPOSReceipt, "Noto Sans Myanmar", "Myanmar Text", Pyidaungsu, Arial, sans-serif; }
    .receipt-shell {
      width: ${paperWidth}mm;
      max-width: 100%;
      padding: ${documentPaper ? '12mm' : '3mm'} ${marginRight}mm ${documentPaper ? '14mm' : '5mm'} ${marginLeft}mm;
    }
    .receipt-document, .receipt-shell > .receipt {
      width: 100%;
      max-width: ${contentWidth}mm; margin: 0 auto;
      min-width: 0;
      font-size: ${bodyFontSize}pt;
      line-height: $lineHeight;
      overflow-wrap: anywhere;
    }
    .receipt-shop-header { text-align: $headerAlignment; font-size: ${headerFontSize}pt; line-height: 1.45; overflow-wrap: anywhere; }
    .receipt-logo {
      display: block;
      width: auto;
      max-width: min(100%, 34mm);
      height: auto;
      max-height: 20mm;
      margin: 0 auto 1.5mm;
      object-fit: contain;
    }
    .receipt-shop-header .shop-name { font-weight: 800; }
    .receipt-shop-header .shop-title { font-weight: 650; }
    .receipt-shop-header .shop-address, .receipt-shop-header .shop-phone { font-size: .88em; }
    .receipt-rule { margin: 1.5mm 0; border-top: .25mm dashed #000; }
    .receipt-meta, .receipt-items, .receipt-totals { display: grid; gap: .7mm; }
    .receipt-items-table, .receipt-page-footer { display: none; }
    .receipt-row { display: grid; grid-template-columns: minmax(0, 1fr) minmax(0, 1fr); align-items: start; gap: 2mm; min-width: 0; }
    .receipt-row > span, .receipt-row > strong { min-width: 0; overflow-wrap: anywhere; }
    .receipt-row > strong { text-align: right; font-weight: 500; }
    .receipt-item { display: grid; gap: .4mm; break-inside: avoid; }
    .receipt-shop-header, .receipt-row, .receipt-totals { break-inside: avoid; }
    .receipt-item + .receipt-item { margin-top: 1mm; }
    .receipt-item-name { font-weight: 650; overflow-wrap: anywhere; }
    .receipt-item-amount > strong, .receipt-total > strong { font-weight: 800; }
    .receipt-foc { font-size: .92em; }
    .receipt-footer { text-align: center; overflow-wrap: anywhere; white-space: pre-wrap; }
    .receipt-voided { text-align: center; font-weight: 900; }
    .receipt-document-paper .receipt-document-heading {
      display: grid;
      grid-template-columns: minmax(0, 1.2fr) minmax(0, .8fr);
      align-items: start;
      gap: 12mm;
      break-inside: avoid;
    }
    .receipt-document-paper .receipt-shop-header { text-align: left; }
    .receipt-document-paper .receipt-logo { margin-right: 0; margin-left: 0; }
    .receipt-document-paper .receipt-rule { margin: 3mm 0; border-top-style: solid; border-top-color: #c8c8c8; }
    .receipt-document-paper .receipt-meta, .receipt-document-paper .receipt-totals { gap: 1.4mm; }
    .receipt-document-paper.has-table .receipt-items,
    .receipt-document-paper .receipt-footer--thermal { display: none; }
    .receipt-document-paper .receipt-items-table {
      display: table;
      width: 100%;
      border-collapse: collapse;
      table-layout: fixed;
    }
    .receipt-document-paper .receipt-items-table thead { display: table-header-group; }
    .receipt-document-paper .receipt-items-table tbody { display: table-row-group; }
    .receipt-document-paper .receipt-items-table tr { break-inside: avoid; page-break-inside: avoid; }
    .receipt-document-paper .receipt-items-table th,
    .receipt-document-paper .receipt-items-table td {
      padding: 2.2mm ${paper == 'a5' ? '0.8mm' : '2mm'};
      border: .25mm solid #c8c8c8;
      text-align: left;
      vertical-align: top;
      overflow-wrap: anywhere;
    }
    .receipt-document-paper .receipt-items-table th { background: #f3f3f3; font-weight: 700; }
    .receipt-document-paper .receipt-items-table .numeric { text-align: right; }
    .receipt-document-paper .receipt-items-table :is(th, td):first-child { width: 29%; }
    .receipt-document-paper .receipt-items-table :is(th, td):nth-child(2) { width: 15%; }
    .receipt-document-paper .receipt-items-table :is(th, td):nth-child(3),
    .receipt-document-paper .receipt-items-table :is(th, td):nth-child(4) { width: 9%; }
    .receipt-document-paper .receipt-items-table :is(th, td):nth-child(5) { width: 18%; }
    .receipt-document-paper .receipt-items-table :is(th, td):nth-child(6) { width: 20%; }
    .receipt-document-paper .receipt-totals { width: min(100%, 82mm); margin-left: auto; }
    .receipt-document-paper .receipt-page-footer { display: block; color: #444; text-align: center; white-space: pre-wrap; }
    @media print {
      .receipt-document-paper .receipt-page-footer {
        position: fixed;
        right: ${marginRight}mm;
        bottom: 0;
        left: ${marginLeft}mm;
        max-width: ${contentWidth}mm;
        margin: 0 auto;
        padding-top: 2mm;
        border-top: .25mm solid #c8c8c8;
        background: #fff;
      }
    }
    .receipt-text-fallback { width: 100%; margin: 0; font: inherit; white-space: pre-wrap; overflow-wrap: anywhere; }
    .receipt-shell > .receipt h2 { margin: 0 0 .7mm; text-align: $headerAlignment; font-size: ${headerFontSize}pt; line-height: 1.25; }
    .receipt-shell > .receipt p { margin: 0 0 1mm; text-align: $headerAlignment; }
    .receipt-shell > .receipt table { width: 100%; border-collapse: collapse; font: inherit; }
    .receipt-shell > .receipt td, .receipt-shell > .receipt th { padding: .55mm 0; border: 0; vertical-align: top; }
    .receipt-shell > .receipt hr { margin: 1mm 0; border: 0; border-top: .25mm dashed #000; }
    .receipt-shell > .receipt > strong { display: block; text-align: right; font-size: 1.08em; }
""";
}
