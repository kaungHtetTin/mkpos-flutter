import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../core/ui/mk_ui.dart';
import '../../core/ui/reference_icon.dart';
import '../../core/theme/sell_theme.dart';
import '../../core/theme/checkout_theme.dart';

import 'cash_entry.dart';
import 'sell_controller.dart';
import 'sell_copy.dart';
import 'sell_widgets.dart';
import 'sale_models.dart';
import 'sell_overlays.dart';
import 'sell_services.dart';

class SellCheckoutScreen extends StatefulWidget {
  final SellController controller;
  final SellServices services;
  const SellCheckoutScreen({
    super.key,
    required this.controller,
    required this.services,
  });
  @override
  State<SellCheckoutScreen> createState() => _SellCheckoutScreenState();
}

class _SellCheckoutScreenState extends State<SellCheckoutScreen> {
  final _paid = TextEditingController(), _discount = TextEditingController();
  SellController get c => widget.controller;
  bool _wasComplete = false;
  final _scroll = ScrollController();
  final _customerSection = GlobalKey();
  final _orderScroll = ScrollController();
  final _amountFocus = FocusNode();
  final _discountFocus = FocusNode();
  bool _discountOpen = false;
  @override
  void initState() {
    super.initState();
    _paid.text = _group(c.displayedPaid);
    _discount.text = c.discount == '0' ? '' : c.discount;
    _discountOpen = saleNumber(c.discount) > 0;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(c.ensureLoaded());
    });
  }

  @override
  void dispose() {
    _paid.dispose();
    _discount.dispose();
    _scroll.dispose();
    _orderScroll.dispose();
    _amountFocus.dispose();
    _discountFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (c.saving) return;
    FocusScope.of(context).unfocus();
    var success = await c.submit();
    for (
      var attempt = 0;
      !success &&
          attempt < 3 &&
          c.fieldErrors['admin_pin_required'] == true &&
          mounted;
      attempt++
    ) {
      if (!mounted) return;
      final pin = await showSellAdminPin(
        context,
        c.fieldErrors['authorization_pin'].toString(),
      );
      if (pin == null) return;
      success = await c.submit(pin: pin);
    }
    if (!mounted) return;
    if (c.fieldErrors['subscription_blocked'] == true) {
      context.go('/billing');
      return;
    }
    if (!success && _scroll.hasClients) {
      if (c.fieldErrors['customer_id'] != null) {
        await WidgetsBinding.instance.endOfFrame;
        if (!mounted) return;
        final target = _customerSection.currentContext;
        if (target != null && target.mounted) {
          await Scrollable.ensureVisible(
            target,
            duration: const Duration(milliseconds: 180),
            alignment: .2,
          );
          return;
        }
      }
      unawaited(
        _scroll.animateTo(
          0,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
        ),
      );
    }
  }

  Future<void> _customer() async {
    final choice = await showSellCustomerPicker(context, c);
    if (!mounted || choice == null) return;
    if (choice['create'] == true) {
      context.push('/sell/customer/new');
    } else {
      c.chooseCustomer(choice['walk_in'] == true ? null : choice);
    }
  }

  Future<void> _print({bool last = false}) async {
    try {
      final ok = await widget.services.printReceipt(c, last: last);
      if (mounted && ok && widget.services.lastPrintStatus == 'sent') {
        showMkSnackBar(
          context,
          'Receipt sent. Check the printer before printing again.',
          tone: MkTone.success,
        );
      }
    } catch (failure) {
      if (mounted) {
        showMkSnackBar(context, failure.toString(), tone: MkTone.danger);
      }
    }
  }

  bool get _disabled => c.saving || c.uncertain;
  void _setTender(String value, {int? caret}) {
    if (_disabled) return;
    if (_discountFocus.hasFocus) _discountFocus.unfocus();
    final display = _group(value);
    var displayCaret = display.length;
    if (caret != null) {
      displayCaret = 0;
      var rawCount = 0;
      while (displayCaret < display.length && rawCount < caret) {
        if (display[displayCaret] != ',') rawCount++;
        displayCaret++;
      }
    }
    _paid.value = TextEditingValue(
      text: display,
      selection: TextSelection.collapsed(offset: displayCaret),
    );
    c.payment(paid: value);
  }

  Future<void> _orderDetails() async {
    final t = SellCopy(c.workspace.auth.myanmar);
    await showMkSheet<void>(
      context,
      title: t('orderDetails', 'Order details'),
      child: _orderSummary(t, modal: true),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([c, c.workspace.auth, widget.services]),
    builder: (context, _) => Theme(
      data: MkCheckoutStyle.theme(Theme.of(context)),
      child: Builder(
        builder: (context) {
          final t = SellCopy(c.workspace.auth.myanmar),
              colors = Theme.of(context).colorScheme;
          if (_paid.text.replaceAll(',', '') != c.displayedPaid) {
            final value = _group(c.displayedPaid);
            _paid.value = TextEditingValue(
              text: value,
              selection: TextSelection.collapsed(offset: value.length),
            );
          }
          final discountText = c.discount == '0' ? '' : c.discount;
          if (_discount.text != discountText) _discount.text = discountText;
          if (c.completed && !_wasComplete) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && _scroll.hasClients) _scroll.jumpTo(0);
            });
          }
          _wasComplete = c.completed;
          if (c.completed) {
            return Column(
              children: [
                Expanded(
                  child: MkPageBody(
                    refreshApp: () => c.refresh(catalog: false),
                    child: MkStack(
                      children: [
                        SellNotices(controller: c),
                        ..._completion(t),
                      ],
                    ),
                  ),
                ),
                MkFormActions(
                  secondary: MkButton(
                    label: t('printReceipt', 'Print receipt'),
                    icon: MkIcons.printer,
                    variant: MkButtonVariant.cancel,
                    busy: widget.services.printing,
                    onPressed: c.can('sales.receipt') ? () => _print() : null,
                  ),
                  primary: MkButton(
                    label: t('startNewSale', 'Start new sale'),
                    icon: MkIcons.add,
                    onPressed: widget.services.printing
                        ? null
                        : () {
                            c.newSale();
                            context.go('/sell');
                          },
                  ),
                ),
              ],
            );
          }
          if (c.cart.isEmpty) {
            return MkPageBody(
              refreshApp: () => c.refresh(catalog: false),
              child: MkStack(
                children: [
                  SellNotices(controller: c),
                  MkEmptyState(
                    title: t('cartEmpty', 'Cart is empty'),
                    message: t(
                      'chooseBeforeCheckout',
                      'Choose products before checkout.',
                    ),
                    icon: MkIcons.sell,
                    action: MkButton(
                      label: t('chooseProducts', 'Choose products'),
                      onPressed: () => context.go('/sell'),
                    ),
                  ),
                ],
              ),
            );
          }
          return MkContentFrame(
            maxWidth: MkCheckoutStyle.workspaceWidth,
            child: LayoutBuilder(
              builder: (context, box) {
                final wide = box.maxWidth >= MkCheckoutStyle.tabletWidth;
                final payment = Focus(
                  child: Column(
                    children: [
                      Expanded(
                        child: MkRefreshIndicator(
                          onRefresh: () => c.refresh(catalog: false),
                          child: SingleChildScrollView(
                            key: const PageStorageKey('sell-checkout-scroll'),
                            controller: _scroll,
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(
                              MkCheckoutStyle.inset,
                              MkCheckoutStyle.amountTopPadding,
                              MkCheckoutStyle.inset,
                              MkCheckoutStyle.gap,
                            ),
                            child: Center(
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: MkCheckoutStyle.paymentWidth,
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    _hero(t, phone: !wide),
                                    if (!wide && !c.focOnly) ...[
                                      _customerRow(t),
                                      const Divider(height: MkSpace.md),
                                    ],
                                    SellNotices(controller: c),
                                    ..._errors(t),
                                    if (c.focOnly)
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: MkSpace.md,
                                        ),
                                        child: MkNotice(
                                          message: t(
                                            'focNoPayment',
                                            'No payment or customer is required.',
                                          ),
                                          tone: MkTone.success,
                                        ),
                                      )
                                    else
                                      ..._paymentControls(t),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      _footer(t),
                    ],
                  ),
                );
                if (!wide) {
                  return ColoredBox(color: colors.surface, child: payment);
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      key: const ValueKey('checkout-order-column'),
                      width: (box.maxWidth * .40).clamp(
                        240.0,
                        box.maxWidth * .5,
                      ),
                      color: colors.surfaceContainerLow,
                      child: SingleChildScrollView(
                        controller: _orderScroll,
                        padding: const EdgeInsets.all(MkCheckoutStyle.inset),
                        child: _orderSummary(t),
                      ),
                    ),
                    VerticalDivider(
                      width: 1,
                      thickness: 1,
                      color: colors.outlineVariant,
                    ),
                    Expanded(
                      key: const ValueKey('checkout-payment-column'),
                      child: payment,
                    ),
                  ],
                );
              },
            ),
          );
        },
      ),
    ),
  );

  Widget _hero(SellCopy t, {required bool phone}) => Column(
    children: [
      Text(
        t('amountDue', 'Amount due'),
        style: MkCheckoutStyle.label.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
      const SizedBox(height: MkCheckoutStyle.tightGap),
      FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          saleMoney(c.totals.total, c.currency),
          style: MkCheckoutStyle.amount,
        ),
      ),
      if (phone) ...[
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            TextButton(
              key: const ValueKey('checkout-order-details'),
              onPressed: _orderDetails,
              child: Text(t('orderDetails', 'Order details')),
            ),
            const Text('\u00b7'),
            _discountToggle(t),
          ],
        ),
        if (_discountOpen)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _discountInput(t),
          ),
      ] else
        const SizedBox(height: MkCheckoutStyle.gap),
    ],
  );

  Widget _discountToggle(SellCopy t) => TextButton(
    key: const ValueKey('checkout-discount-toggle'),
    onPressed: _disabled
        ? null
        : () {
            if (_discountOpen) _discountFocus.unfocus();
            setState(() => _discountOpen = !_discountOpen);
          },
    child: Text(
      c.totals.discount > 0
          ? '${t('discount', 'Discount')} \u00b7 ${saleMoney(c.totals.discount, c.currency)}'
          : t('addDiscount', 'Add discount'),
    ),
  );

  Widget _customerRow(SellCopy t) {
    final colors = Theme.of(context).colorScheme;
    final required =
        !c.focOnly &&
        c.customer == null &&
        c.totals.unpaid > 0 &&
        (c.displayedPaid.isNotEmpty || c.fieldErrors['customer_id'] != null);
    return Column(
      key: _customerSection,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (required)
          Text(
            t('customerRequired', 'Customer required for remaining balance'),
            style: MkCheckoutStyle.label.copyWith(color: colors.error),
          ),
        Row(
          children: [
            const MkReferenceIcon('user-round', size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                (c.customer?['name'] ?? t('walkInCustomer', 'Walk-in customer'))
                    .toString(),
                style: MkCheckoutStyle.body,
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: _disabled || c.offline ? null : _customer,
                  child: Text(t('changeCustomer', 'Change')),
                ),
              ),
            ),
          ],
        ),
        if (c.fieldErrors['customer_id'] != null)
          Text(
            c.fieldErrors['customer_id'].toString(),
            style: MkSellStyle.small.copyWith(color: colors.error),
          ),
      ],
    );
  }

  List<Widget> _paymentControls(SellCopy t) {
    final colors = Theme.of(context).colorScheme, totals = c.totals;
    final currency = c.currency;
    return [
      Text(
        t('paymentMethod', 'Payment method'),
        style: MkCheckoutStyle.label.copyWith(color: colors.onSurfaceVariant),
      ),
      const SizedBox(height: MkCheckoutStyle.paymentOptionTopPadding),
      Theme(
        data: MkSellStyle.theme(Theme.of(context)),
        child: LayoutBuilder(
          builder: (context, box) => Wrap(
            spacing: MkSpace.sm,
            runSpacing: MkSpace.xs,
            children: [
              for (final method in c.paymentMethods)
                MkChoiceButton(
                  key: ValueKey('sale-method-$method'),
                  label: t.option(method),
                  selected: c.paymentMethod == method,
                  onPressed: _disabled
                      ? null
                      : () {
                          c.payment(method: method);
                          if (!c.offline &&
                              c.displayedPaid.isEmpty &&
                              RegExp(
                                r'kpay|kbzpay|wave\s*pay|aya\s*pay|wallet|banking',
                                caseSensitive: false,
                              ).hasMatch(method)) {
                            _setTender('${c.totals.total}');
                          }
                        },
                ),
            ],
          ),
        ),
      ),
      const SizedBox(height: MkSpace.md),
      LayoutBuilder(
        builder: (context, box) {
          final label = Text(
            t('amountReceived', 'Amount received'),
            style: MkCheckoutStyle.label.copyWith(
              color: colors.onSurfaceVariant,
            ),
          );
          final field = TextFormField(
            key: const ValueKey('sale-paid'),
            controller: _paid,
            focusNode: _amountFocus,
            enabled: !_disabled && !c.offline,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textInputAction: TextInputAction.done,
            inputFormatters: [_TenderFormatter()],
            onChanged: (value) => c.payment(paid: value.replaceAll(',', '')),
            onFieldSubmitted: (_) => _amountFocus.unfocus(),
            textAlign: TextAlign.right,
            style: MkCheckoutStyle.received,
            decoration: InputDecoration(
              hintText: '0',
              hintStyle: MkCheckoutStyle.received.copyWith(
                color: colors.onSurfaceVariant,
              ),
              filled: true,
              fillColor: MkSurfaceStyle.selectedFill(colors),
              isDense: true,
              constraints: const BoxConstraints(
                minHeight: MkCheckoutStyle.controlHeight,
              ),
              contentPadding: MkCheckoutStyle.moneyPadding,
              border: MkCheckoutStyle.moneyBorder(colors.outlineVariant),
              errorBorder: MkCheckoutStyle.moneyBorder(colors.error),
              focusedErrorBorder: MkCheckoutStyle.moneyBorder(
                colors.error,
                width: 2,
              ),
              enabledBorder: MkCheckoutStyle.moneyBorder(colors.outlineVariant),
              focusedBorder: MkCheckoutStyle.moneyBorder(
                colors.primary,
                width: 2,
              ),
              disabledBorder: MkCheckoutStyle.moneyBorder(
                colors.outlineVariant,
              ),
              suffixIconConstraints: const BoxConstraints(
                minWidth: 32,
                minHeight: 36,
              ),
              suffixIcon: Padding(
                padding: const EdgeInsets.only(left: 4),
                child: Text(
                  currency,
                  style: MkCheckoutStyle.received.copyWith(
                    color: colors.onSurfaceVariant,
                    fontSize: 16,
                  ),
                ),
              ),
            ),
          );
          final labeled = Semantics(
            label: t('amountReceived', 'Amount received'),
            child: field,
          );
          if (box.maxWidth < 280 ||
              MediaQuery.textScalerOf(context).scale(13) > 20) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [label, labeled],
            );
          }
          return Row(
            children: [
              Expanded(flex: 2, child: label),
              const SizedBox(width: 8),
              Expanded(flex: 3, child: labeled),
            ],
          );
        },
      ),
      const SizedBox(height: MkSpace.md),
      Row(
        children: [
          Expanded(
            child: _quickAmount(
              t('exact', 'Exact'),
              totals.total,
              key: const ValueKey('cash-exact'),
            ),
          ),
          for (final value in cashSuggestions(totals.total)) ...[
            const SizedBox(width: 8),
            Expanded(child: _quickAmount(saleMoney(value, '').trim(), value)),
          ],
        ],
      ),
      const SizedBox(height: MkSpace.md),
      const Divider(height: 1),
      AnimatedContainer(
        duration: MkIconStyle.duration(context),
        padding: const EdgeInsets.symmetric(horizontal: MkSpace.sm),
        decoration: BoxDecoration(
          color: totals.unpaid > 0
              ? colors.errorContainer
              : colors.primaryContainer,
          borderRadius: BorderRadius.circular(MkRadius.card),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: MkCheckoutStyle.controlHeight,
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  totals.change > 0
                      ? t('changeToGive', 'Change to give')
                      : totals.unpaid > 0
                      ? t('remainingBalance', 'Remaining balance')
                      : t('fullyPaid', 'Fully paid'),
                  style: MkCheckoutStyle.body.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Flexible(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: MkAmount(
                    alignment: Alignment.centerRight,
                    saleMoney(
                      totals.change > 0 ? totals.change : totals.unpaid,
                      currency,
                    ),

                    style: MkSellStyle.price.copyWith(
                      fontSize: totals.change > 0 ? 20 : null,
                      color: totals.change > 0
                          ? colors.onPrimaryContainer
                          : totals.unpaid > 0
                          ? colors.onErrorContainer
                          : colors.onPrimaryContainer,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 4),
    ];
  }

  Widget _quickAmount(String label, int amount, {Key? key}) {
    final colors = Theme.of(context).colorScheme;
    final selected =
        c.displayedPaid.isNotEmpty && saleNumber(c.displayedPaid) == amount;
    return OutlinedButton(
      key: key,
      onPressed: _disabled || c.offline ? null : () => _setTender('$amount'),
      style: OutlinedButton.styleFrom(
        foregroundColor: selected
            ? colors.onPrimaryContainer
            : colors.onSurface,
        backgroundColor: selected ? colors.primaryContainer : colors.surface,
        side: BorderSide(
          color: selected ? colors.primary : colors.outlineVariant,
        ),
      ),
      child: Text(label, textAlign: TextAlign.center),
    );
  }

  Widget _footer(SellCopy t) => SafeArea(
    top: false,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(
        MkCheckoutStyle.inset,
        MkCheckoutStyle.gap,
        MkCheckoutStyle.inset,
        MkCheckoutStyle.gap,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: MkCheckoutStyle.paymentWidth,
          ),
          child: SizedBox(
            width: double.infinity,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (MediaQuery.viewInsetsOf(context).bottom > 0 && !c.focOnly)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      '${t("amountDue", "Amount due")} ${saleMoney(c.totals.total, c.currency)}  ·  ${c.totals.change > 0 ? t("changeToGive", "Change to give") : t("remainingBalance", "Remaining balance")} ${saleMoney(c.totals.change > 0 ? c.totals.change : c.totals.unpaid, c.currency)}',
                      textAlign: TextAlign.center,
                      style: MkSellStyle.price,
                    ),
                  ),
                if (!c.offline &&
                    c.customer == null &&
                    c.totals.unpaid > 0 &&
                    c.displayedPaid.isNotEmpty)
                  TextButton(
                    onPressed: _disabled ? null : _customer,
                    child: const MkLabel('Select customer for balance'),
                  ),
                MkButton(
                  key: const ValueKey('complete-sale'),
                  label: c.focOnly
                      ? t('completeFocSale', 'Complete FOC sale')
                      : t('completeSale', 'Complete sale'),
                  busy: c.saving,
                  busyLabel: t('saving', 'Saving\u2026'),
                  onPressed: c.uncertain || !c.can('sales.create')
                      ? null
                      : _submit,
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _orderSummary(SellCopy t, {bool modal = false}) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (!modal) ...[
        Text(t('orderSummary', 'Order summary'), style: MkCheckoutStyle.title),
        const SizedBox(height: 12),
        if (!c.focOnly) _customerRow(t),
        const Divider(height: MkSpace.md),
      ],
      for (final line in c.cart) ...[
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(line.name, style: MkSellStyle.productTitle),
                  const SizedBox(height: 4),
                  Text(
                    '${quantityLabel(line.quantity)} \u00d7 ${saleMoney(line.unitPrice, c.currency)}${line.free > 0 ? ' \u00b7 ${quantityLabel(line.free)} FOC' : ''}',
                    style: MkSellStyle.label,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Flexible(
              child: Align(
                alignment: Alignment.topRight,
                child: Text(
                  saleMoney(line.lineTotal, c.currency),
                  textAlign: TextAlign.right,
                  style: MkCheckoutStyle.body,
                ),
              ),
            ),
          ],
        ),
        const Divider(height: MkSpace.md),
      ],
      _summary(
        t('subtotal', 'Subtotal'),
        saleMoney(c.totals.subtotal, c.currency),
      ),
      if (modal && c.totals.discount > 0) ...[
        const SizedBox(height: 8),
        _summary(
          t('discount', 'Discount'),
          saleMoney(c.totals.discount, c.currency),
        ),
      ],
      if (!modal)
        Align(alignment: Alignment.centerLeft, child: _discountToggle(t)),
      if (!modal && _discountOpen) _discountInput(t),
      const Divider(height: MkSpace.md),
      _summary(
        t('total', 'Total'),
        saleMoney(c.totals.total, c.currency),
        strong: true,
      ),
      if (!modal && c.can('sales.receipt'))
        TextButton.icon(
          onPressed: widget.services.printing ? null : () => _print(last: true),
          icon: const MkReferenceIcon('printer', size: 18),
          label: Text(t('printLast', 'Print last receipt')),
        ),
    ],
  );

  List<Widget> _errors(SellCopy t) => [
    for (final error in c.fieldErrors.entries.where(
      (e) =>
          e.key != 'customer_id' &&
          e.key != 'authorization_pin' &&
          e.value is String,
    ))
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: MkNotice(message: error.value.toString(), tone: MkTone.danger),
      ),
    if (!c.can('sales.create'))
      const MkNotice(
        message: 'Your account cannot complete sales.',
        tone: MkTone.warning,
      ),
    if (c.uncertain) ...[
      MkButton(
        label: 'Check status',
        variant: MkButtonVariant.secondary,
        onPressed: c.saving
            ? null
            : () async {
                try {
                  if (!await c.checkSale() && mounted) {
                    showMkSnackBar(
                      context,
                      'Not confirmed yet. Check again before re-entering.',
                      tone: MkTone.warning,
                    );
                  }
                } catch (_) {
                  if (mounted) {
                    showMkSnackBar(
                      context,
                      'Status unavailable. Check history before re-entering.',
                      tone: MkTone.warning,
                    );
                  }
                }
              },
      ),
      TextButton(
        onPressed: () async {
          final confirmed = await showMkConfirmation(
            context,
            title: 'Unconfirmed sale',
            message: 'Check status and sale history first. Starting a new sale does not cancel a sale already accepted by the server.',
            confirmLabel: 'I checked, start new sale',
          );
          if (confirmed && mounted) {
            c.newSale();
            context.go('/sell');
          }
        },
        child: Text(t('newSale', 'New sale')),
      ),
    ],
  ];

  Widget _discountInput(SellCopy t) => LayoutBuilder(
    builder: (context, box) {
      final colors = Theme.of(context).colorScheme;
      final label = Text(
        t('discount', 'Discount'),
        style: MkCheckoutStyle.label.copyWith(color: colors.onSurfaceVariant),
      );
      final field = Semantics(
        label: t('discount', 'Discount'),
        child: TextField(
          key: const ValueKey('sale-discount'),
          controller: _discount,
          focusNode: _discountFocus,
          enabled: !c.saving && !c.uncertain,
          textAlign: TextAlign.right,
          style: MkCheckoutStyle.discount,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _discountFocus.unfocus(),
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          onChanged: (value) => c.payment(discount: value),
          decoration: InputDecoration(
            constraints: const BoxConstraints(
              minHeight: MkCheckoutStyle.controlHeight,
            ),
            filled: false,
            isDense: true,
            hintText: '0',
            hintStyle: MkCheckoutStyle.discount.copyWith(
              color: colors.onSurfaceVariant,
            ),
            contentPadding: MkCheckoutStyle.moneyPadding,
            border: MkCheckoutStyle.moneyBorder(colors.outlineVariant),
            errorBorder: MkCheckoutStyle.moneyBorder(colors.error),
            focusedErrorBorder: MkCheckoutStyle.moneyBorder(
              colors.error,
              width: 2,
            ),
            enabledBorder: MkCheckoutStyle.moneyBorder(colors.outlineVariant),
            disabledBorder: MkCheckoutStyle.moneyBorder(colors.outlineVariant),
            focusedBorder: MkCheckoutStyle.moneyBorder(
              colors.primary,
              width: 2,
            ),
            suffixIconConstraints: const BoxConstraints(
              minWidth: 32,
              minHeight: 36,
            ),
            suffixIcon: Padding(
              padding: const EdgeInsets.only(left: MkSpace.xs),
              child: Text(
                c.currency,
                style: MkCheckoutStyle.label.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ),
      );
      if (MediaQuery.textScalerOf(context).scale(12) > 18 ||
          box.maxWidth < 260) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [label, const SizedBox(height: 6), field],
        );
      }
      return Row(
        children: [
          Expanded(child: label),
          const SizedBox(width: 12),
          Expanded(flex: 2, child: field),
        ],
      );
    },
  );

  Widget _summary(String label, String value, {bool strong = false}) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: Text(
          label,
          style: strong ? MkSellStyle.heading : MkSellStyle.label,
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: MkAmount(
          value,
          alignment: Alignment.centerRight,
          style: strong ? MkSellStyle.price : MkSellStyle.label,
        ),
      ),
    ],
  );
  List<Widget> _completion(SellCopy t) {
    final sale = c.receipt?['sale'] as Map? ?? {};
    final date = DateTime.tryParse((sale['created_at'] ?? '').toString())
        ?.toLocal();
    final method = sale['payment_method']?.toString();
    final colors = Theme.of(context).colorScheme;
    return [
      Semantics(
        liveRegion: true,
        child: Container(
          decoration: BoxDecoration(
            color: colors.primaryContainer,
            borderRadius: BorderRadius.circular(MkSurfaceStyle.cardRadius),
          ),
          padding: MkSpace.cardPadding,
          child: Row(
            children: [
              MkIconPop(
                child: CircleAvatar(
                  radius: 20,
                  backgroundColor: colors.primary,
                  child: MkDrawnCheck(color: colors.onPrimary, size: 24),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    MkAmount(
                      saleMoney(saleNumber(sale['total']), c.currency),
                      style: MkSellStyle.checkoutTotal.copyWith(
                        color: colors.onPrimaryContainer,
                      ),
                    ),
                    Text(
                      '${t('receipt', 'Receipt')} ${sale['receipt_no'] ?? sale['id'] ?? ''}',
                      style: MkSellStyle.heading,
                    ),
                    if (date != null)
                      Text(
                        '${MaterialLocalizations.of(context).formatMediumDate(date)} ${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(date))}',
                        style: MkSellStyle.small,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      SellPanel(
        child: MkStack(
          gap: 12,
          children: [
            _summary(
              '${t('paidNow', 'Paid now')}${method != null && method.isNotEmpty ? ' (${t.option(method)})' : ''}',
              saleMoney(saleNumber(sale['paid_amount']), c.currency),
            ),
            if (saleNumber(sale['credit_amount']) > 0)
              _summary(
                t('balance', 'Balance'),
                saleMoney(saleNumber(sale['credit_amount']), c.currency),
              ),
            if (saleNumber(sale['change']) > 0)
              _summary(
                t('change', 'Change'),
                saleMoney(saleNumber(sale['change']), c.currency),
              ),
            const Divider(height: 1),
            Row(
              children: [
                const MkReferenceIcon('user-round', size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        (sale['customer_name'] ??
                                t('walkInCustomer', 'Walk-in customer'))
                            .toString(),
                        style: MkCheckoutStyle.body,
                      ),
                      if ((sale['customer_phone'] ?? '').toString().isNotEmpty)
                        Text(
                          sale['customer_phone'].toString(),
                          style: MkSellStyle.small,
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ];
  }
}

String _group(String value) {
  final parts = value.split('.');
  return parts.first.replaceAllMapped(
        RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
        (m) => '${m[1]},',
      ) +
      (parts.length > 1 ? '.${parts.skip(1).join('')}' : '');
}

/// Groups native keyboard input without moving the caret to the end.
class _TenderFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final raw = newValue.text.replaceAll(',', '');
    if (!RegExp(r'^\d*\.?\d*$').hasMatch(raw) ||
        raw.replaceAll('.', '').length > 15) {
      return oldValue;
    }
    final normalized = raw.startsWith('.') ? '0$raw' : raw;
    final formatted = _group(normalized);
    final before = newValue.text.substring(
      0,
      newValue.selection.extentOffset.clamp(0, newValue.text.length),
    );
    final rawCaret =
        before.replaceAll(',', '').length + (raw.startsWith('.') ? 1 : 0);
    var offset = 0, count = 0;
    while (offset < formatted.length && count < rawCaret) {
      if (formatted[offset] != ',') count++;
      offset++;
    }
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: offset),
    );
  }
}
