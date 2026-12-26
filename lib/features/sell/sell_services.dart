import 'package:material_ui/material_ui.dart';

import '../printing/receipt_printer.dart';
import 'sell_controller.dart';
import 'sell_overlays.dart';

/// Native capabilities are injectable so workflow tests never print or open a camera.
class SellServices extends ChangeNotifier {
  bool printing = false;
  String? lastPrintStatus;
  Future<String?> scan(BuildContext context) => showSellBarcodeScanner(context);
  Future<bool> printReceipt(
    SellController controller, {
    bool last = false,
    Future<Map<String, dynamic>> Function()? historyReceipt,
  }) async {
    if (printing || !controller.can('sales.receipt')) return false;
    printing = true;
    lastPrintStatus = null;
    notifyListeners();
    try {
      final identity = controller.workspace.identity;
      final receipt = historyReceipt != null
          ? await historyReceipt()
          : last
          ? await controller.loadReceipt(last: true)
          : controller.receipt?['receipt_pending'] == true ||
                controller.receipt == null
          ? await controller.loadReceipt()
          : controller.receipt!;
      lastPrintStatus = await ReceiptPrinter.print(
        receipt,
        controller.settings,
        title: (receipt['sale']?['receipt_no'] ?? 'MKPOS receipt').toString(),
        allowed: () =>
            identity == controller.workspace.identity &&
            controller.can('sales.receipt') &&
            (historyReceipt == null
                ? controller.enabled
                : controller.workspace.allowed('/sales')),
      );
      return lastPrintStatus != 'cancelled';
    } finally {
      printing = false;
      notifyListeners();
    }
  }
}
