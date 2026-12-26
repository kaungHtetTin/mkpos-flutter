part of 'transactions.dart';

class TransactionExportButton extends StatefulWidget {
  final TransactionController controller;
  const TransactionExportButton({super.key, required this.controller});
  @override
  State<TransactionExportButton> createState() =>
      _TransactionExportButtonState();
}

class _TransactionExportButtonState extends State<TransactionExportButton> {
  bool exporting = false;
  Future<void> export() async {
    if (exporting) return;
    final c = widget.controller, ticket = c.epoch;
    bool active() =>
        mounted && widget.controller == c && ticket == c.epoch && c.enabled;
    setState(() => exporting = true);
    try {
      final csv = await transactionCsv(c.resource, c.query, (path) {
        if (!active()) throw const ApiException('Export cancelled.');
        return c.read(path);
      });
      if (!mounted || !active()) return;
      if (csv.count == 0) {
        showMkSnackBar(context, 'No ${c.resource} match the current filters.');
        return;
      }
      final saved = await FilePicker.saveFile(
        dialogTitle: 'Save ${c.resource} CSV',
        fileName: csv.filename,
        bytes: csv.bytes,
        mimeType: 'text/csv',
      );
      if (mounted && active() && saved != null) {
        showMkSnackBar(
          context,
          'Saved ${csv.count} ${csv.count == 1 ? 'record' : 'records'} to CSV.',
          tone: MkTone.success,
        );
      }
    } catch (e) {
      if (mounted && active()) {
        showMkSnackBar(
          context,
          e is ApiException
              ? e.message
              : 'Unable to export ${c.resource}. Please try again.',
          tone: MkTone.danger,
        );
      }
    } finally {
      if (mounted) setState(() => exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Export CSV',
    onPressed: exporting ? null : export,
    icon: exporting
        ? const MkSpinner()
        : const MkNavigationIcon(MkNavGlyph.export),
  );
}
