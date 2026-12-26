part of '../transactions/transactions.dart';

Future<void> _supplierInfo(
  BuildContext context,
  PurchaseController c,
  int id,
) async {
  try {
    final result = await c.read('/suppliers/$id?limit=1') as Map;
    if (!context.mounted) return;
    final supplier = result['supplier'] as Map;
    await showMkSheet<void>(
      context,
      localizeTitle: false,
      title: supplier['name'],
      child: MkStack(
        children: [
          for (final field in const {
            'phone': 'Phone',
            'contact_person': 'Contact',
            'address': 'Address',
            'note': 'Note',
          }.entries)
            if ((supplier[field.key] ?? '') != '')
              MkKeyValue(field.value, supplier[field.key].toString()),
          MkKeyValue('Purchases', '${result['total'] ?? 0}'),
          if (supplier['balance'] != null)
            MkKeyValue('Balance', c.money(supplier['balance'])),
        ],
      ),
    );
  } catch (e) {
    if (context.mounted) {
      showMkSnackBar(context, e.toString(), tone: MkTone.danger);
    }
  }
}

class PurchaseSupplierForm extends StatefulWidget {
  final PurchaseController controller;
  const PurchaseSupplierForm({super.key, required this.controller});
  @override
  State<PurchaseSupplierForm> createState() => _PurchaseSupplierFormState();
}

class _PurchaseSupplierFormState extends State<PurchaseSupplierForm> {
  final fields = {
    for (final key in _supplierLabels.keys) key: TextEditingController(),
  };
  PurchaseController get c => widget.controller;
  bool saving = false, uncertain = false;
  String? error;
  final errors = <String, String>{};
  @override
  void dispose() {
    for (final f in fields.values) {
      f.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    if (!c.canAddSupplier || saving || uncertain) return;
    final ticket = c.epoch;
    final data = fields.map((k, v) => MapEntry(k, v.text.trim()));
    errors.clear();
    if (data['name']!.isEmpty) errors['name'] = 'Enter a supplier name.';
    for (final key in ['name', 'phone', 'contact_person']) {
      if (data[key]!.length > 255) errors[key] = 'Use up to 255 characters.';
    }
    setState(() {
      error = null;
      saving = errors.isEmpty;
    });
    if (!saving) return;
    try {
      if (!c.inventory.sell.subscriptionValid) {
        throw const ApiException(
          'An active subscription is required.',
          status: 403,
        );
      }
      final result = await c.inventory.api.request(
        '/suppliers',
        method: 'POST',
        body: data,
      );
      if (!mounted || ticket != c.epoch) return;
      if (result is! PurchaseRow || result['id'] == null) {
        throw const ApiException('Invalid supplier response.');
      }
      c.onContactChange?.call();
      context.pop(result);
    } on ApiException catch (e) {
      if (!mounted) return;
      final validation = e.payload?['errors'];
      if (validation is Map) {
        for (final key in _supplierLabels.keys) {
          if (validation[key] is List) {
            errors[key] = validation[key].first.toString();
          }
        }
      }
      setState(() {
        saving = false;
        uncertain = e.status == null || e.status! >= 500 || e.status! < 300;
        error = uncertain
            ? 'Check the supplier list before trying again.'
            : e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: c.workspace,
    builder: (context, _) => !c.canAddSupplier
        ? const MkNotice(message: 'Supplier creation is unavailable.')
        : Column(
            children: [
              Expanded(
                child: MkRefreshIndicator(
                  onRefresh: c.workspace.refresh,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: MkSpace.pagePadding,
                    children: [
                      if (error != null)
                        MkNotice(message: error!, tone: MkTone.danger),
                      _SupplierFields(
                        fields: fields,
                        errors: errors,
                        saving: saving,
                      ),
                    ],
                  ),
                ),
              ),
              MkFormActions(
                secondary: MkButton(
                  label: 'Cancel',
                  variant: MkButtonVariant.cancel,
                  onPressed: saving ? null : () => context.pop(),
                ),
                primary: MkButton(
                  label: 'Create supplier',
                  onPressed: saving || uncertain ? null : save,
                  busy: saving,
                ),
              ),
            ],
          ),
  );
}
