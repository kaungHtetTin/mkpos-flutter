import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../core/ui/mk_ui.dart';
import '../../core/theme/customer_form_theme.dart';
import '../../core/network/api_client.dart';
import 'sell_controller.dart';
import 'sell_copy.dart';

class SellCustomerScreen extends StatefulWidget {
  final SellController controller;
  const SellCustomerScreen({super.key, required this.controller});
  @override
  State<SellCustomerScreen> createState() => _SellCustomerScreenState();
}

class _SellCustomerScreenState extends State<SellCustomerScreen> {
  final _form = GlobalKey<FormState>();
  final _fields = {
    for (final key in ['name', 'phone', 'email', 'address', 'note'])
      key: TextEditingController(),
  };
  Map<String, String> _errors = {};
  bool _busy = false;
  SellController get c => widget.controller;
  @override
  void dispose() {
    for (final field in _fields.values) {
      field.dispose();
    }
    super.dispose();
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/sell/checkout');
    }
  }

  Future<void> _create() async {
    if (_busy ||
        !_form.currentState!.validate() ||
        !c.can('customers.create')) {
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _errors = {};
    });
    final identity = c.workspace.identity;
    try {
      final result = await c.api.request(
        '/customers',
        method: 'POST',
        body: {
          for (final field in _fields.entries)
            field.key: field.key == 'email'
                ? field.value.text.trim().toLowerCase()
                : field.value.text.trim(),
        },
      );
      if (!mounted || identity != c.workspace.identity) return;
      if (result is! Map || result['id'] == null) {
        throw const ApiException('The customer response is invalid.');
      }
      c.chooseCustomer(Map<String, dynamic>.from(result));
      c.onCustomerChange?.call();
      _back();
    } catch (failure) {
      if (!mounted || identity != c.workspace.identity) return;
      final errors = failure is ApiException
          ? (failure.payload?['errors'])
          : null;
      setState(
        () => _errors = errors is Map
            ? errors.map(
                (key, value) => MapEntry(
                  key.toString(),
                  value is List && value.isNotEmpty
                      ? value.first.toString()
                      : value.toString(),
                ),
              )
            : {
                'general': failure is ApiException
                    ? failure.message
                    : 'Unable to create the customer. Please try again.',
              },
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _field(String key, SellCopy t) {
    final multiline = key == 'address' || key == 'note';
    final label = switch (key) {
      'name' => t('customerNameLabel', 'Name'),
      'phone' => t('customerPhoneLabel', 'Phone'),
      'email' => t('customerEmailLabel', 'Email (optional)'),
      'address' => t('customerAddressLabel', 'Address (optional)'),
      _ => t('customerNoteLabel', 'Note (optional)'),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MkTextField(
          key: ValueKey('new-sale-customer-$key'),
          label: key == 'name' ? '$label *' : label,
          stackedLabel: true,
          hint: switch (key) {
            'name' => 'Enter customer name',
            'phone' => 'Enter phone number',
            'email' => 'Enter email address',
            'address' => 'Enter address',
            _ => 'Add a note about this customer',
          },
          controller: _fields[key],
          enabled: !_busy,
          error: _errors[key],
          maxLines: multiline ? 3 : 1,
          keyboardType: key == 'phone'
              ? TextInputType.phone
              : key == 'email'
              ? TextInputType.emailAddress
              : multiline
              ? TextInputType.multiline
              : TextInputType.name,
          textInputAction: multiline
              ? TextInputAction.newline
              : TextInputAction.next,
          autocorrect: key != 'email' && key != 'phone',
          validator: (value) {
            if (key == 'name' && (value == null || value.trim().isEmpty)) {
              return t('customerNameRequired', 'Customer name is required.');
            }
            if (['name', 'phone', 'email'].contains(key) &&
                (value?.length ?? 0) > 255) {
              return 'Use no more than 255 characters.';
            }
            if (key == 'email' &&
                (value ?? '').trim().isNotEmpty &&
                !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$')
                    .hasMatch(value!.trim())) {
              return 'Enter a valid email address.';
            }
            return null;
          },
          onChanged: (_) => setState(() => _errors.remove(key)),
        ),
        if (multiline) ...[
          const SizedBox(height: MkSpace.xs),
          Align(
            alignment: Alignment.centerRight,
            child: MkLabel(
              '${_fields[key]!.text.length} characters',
              style: MkCustomerFormStyle.counter.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _section(String title, List<String> fields, SellCopy t) => MkPanel(
    child: MkStack(
      children: [
        Text(title, style: MkCustomerFormStyle.sectionTitle),
        for (final field in fields) _field(field, t),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final t = SellCopy(c.workspace.auth.myanmar);
    return Theme(
      data: MkCustomerFormStyle.theme(Theme.of(context)),
      child: PopScope(
        canPop: !_busy,
        child: Column(
          children: [
            Expanded(
              child: MkPageBody(
                scrollKey: const PageStorageKey('sell-customer-scroll'),

                refreshApp: () => c.refresh(catalog: false),
                child: Form(
                  key: _form,
                  child: MkStack(
                    gap: MkSpace.sectionGap,
                    children: [
                      if (_errors['general'] != null)
                        MkNotice(
                          message: _errors['general']!,
                          tone: MkTone.danger,
                        ),
                      MkResponsiveColumns.form(
                        primary: _section(
                          t('contactInformation', 'Contact information'),
                          ['name', 'phone', 'email'],
                          t,
                        ),
                        secondary: _section(
                          t('additionalDetails', 'Additional details'),
                          ['address', 'note'],
                          t,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            MkFormActions(
              secondary: MkButton(
                label: t('cancelCustomer', 'Cancel'),
                variant: MkButtonVariant.cancel,
                onPressed: _busy ? null : _back,
              ),
              primary: MkButton(
                label: t('createCustomer', 'Create customer'),
                busy: _busy,
                onPressed: c.can('customers.create') ? _create : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
