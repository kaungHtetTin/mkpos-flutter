import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/ui/mk_ui.dart';
import '../../core/network/paged_controller.dart';
import '../../core/theme/sell_theme.dart';
import '../../core/theme/filter_theme.dart';
import '../../core/theme/navigation_theme.dart';
import 'sell_controller.dart';
import 'sell_copy.dart';
import 'sell_widgets.dart';

Future<void> showSellFilters(
  BuildContext context,
  SellController controller,
) async {
  final identity = controller.workspace.identity;
  final reset = await showMkFilterDrawer(
    context,
    RawDialogRoute<bool>(
      barrierDismissible: true,
      barrierLabel: 'Close filters',
      barrierColor: AppTheme.primary.withValues(alpha: .42),
      transitionDuration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 220),
      transitionBuilder: (context, animation, secondary, child) =>
          SlideTransition(
            position: Tween(
              begin: const Offset(1, 0),
              end: Offset.zero,
            ).animate(animation),
            child: child,
          ),
      pageBuilder: (context, _, _) => Align(
        alignment: Alignment.centerRight,
        child: SizedBox(
          width: MkNavigationStyle.drawerWidth(
            MediaQuery.sizeOf(context).width,
          ),
          child: Material(
            color: Theme.of(context).colorScheme.surface,
            shape: Border(
              left: BorderSide(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
            ),
            elevation: 16,
            child: SafeArea(child: _SellFilters(controller: controller)),
          ),
        ),
      ),
    ),
  );
  if (reset == true &&
      context.mounted &&
      controller.workspace.identity == identity) {
    await controller.setFilters(
      category: '',
      type: controller.priceTypes.first,
      sort: 'name_asc',
    );
  }
}

class _SellFilters extends StatefulWidget {
  final SellController controller;
  const _SellFilters({required this.controller});
  @override
  State<_SellFilters> createState() => _SellFiltersState();
}

class _SellFiltersState extends State<_SellFilters> {
  late String category, type, sort;
  bool busy = false;
  @override
  void initState() {
    super.initState();
    category = widget.controller.category;
    type = widget.controller.priceType;
    sort = widget.controller.sort;
  }

  Future<void> apply() async {
    if (busy) return;
    setState(() => busy = true);
    final success = await widget.controller.setFilters(
      category: category,
      type: type,
      sort: sort,
    );
    if (!mounted) return;
    setState(() => busy = false);
    if (success && ModalRoute.of(context)?.isCurrent == true) {
      Navigator.pop(context);
    }
  }

  Widget group(
    String label,
    Map<String, String> options,
    String value,
    ValueChanged<String> changed, {
    String? icon,
  }) => MkFilterChoices(
    label: label,
    options: options,
    value: value,
    icon: icon,
    enabled: !busy,
    onChanged: (v) => setState(() => changed(v)),
  );
  @override
  Widget build(BuildContext context) {
    final c = widget.controller, t = SellCopy(c.workspace.auth.myanmar);
    return Theme(
      data: MkFilterStyle.theme(Theme.of(context)),
      child: Column(
        children: [
          Padding(
            padding: MkFilterStyle.headerPadding,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    t('filters', 'Filters'),
                    style: MkFilterStyle.title.copyWith(
                      color: Theme.of(context).colorScheme.onPrimaryContainer,
                    ),
                  ),
                ),
                MkDismissButton(
                  label: t('closeFilters', 'Close filters'),
                  onPressed: busy ? null : () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: SingleChildScrollView(
              padding: MkFilterStyle.bodyPadding,
              child: MkStack(
                gap: MkSpace.md,
                children: [
                  group(
                    t('productCategory', 'Product category'),
                    {
                      '': t('allCategories', 'All categories'),
                      for (final name in c.categories) name: name,
                    },
                    category,
                    (value) => category = value,
                    icon: 'package',
                  ),
                  group(
                    t('priceType', 'Price type'),
                    {for (final name in c.priceTypes) name: t.option(name)},
                    type,
                    (value) => type = value,
                    icon: 'credit-card',
                  ),
                  group(
                    t('sortBy', 'Sort by'),
                    {
                      'name_asc': t('nameAToZ', 'Name A–Z'),
                      'name_desc': t('nameZToA', 'Name Z–A'),
                    },
                    sort,
                    (value) => sort = value,
                  ),
                  if (c.notice != null)
                    MkNotice(message: c.notice!, tone: MkTone.danger),
                ],
              ),
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: MkFilterStyle.bodyPadding,
            child: Row(
              children: [
                Expanded(
                  flex: 4,
                  child: MkButton(
                    label: t('reset', 'Reset'),
                    variant: MkButtonVariant.secondary,
                    onPressed: busy ? null : () => Navigator.pop(context, true),
                  ),
                ),
                const SizedBox(width: 9.6),
                Expanded(
                  flex: 6,
                  child: MkButton(
                    label: t('applyFilters', 'Apply filters'),
                    busy: busy,
                    onPressed: apply,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

Future<String?> showSellBarcodeScanner(BuildContext context) =>
    showMkSheet<String>(
      context,
      title: 'Scan barcode',
      child: const _BarcodeScanner(),
    );

class _BarcodeScanner extends StatefulWidget {
  const _BarcodeScanner();
  @override
  State<_BarcodeScanner> createState() => _BarcodeScannerState();
}

class _BarcodeScannerState extends State<_BarcodeScanner> {
  final _camera = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
  );
  final _code = TextEditingController();
  bool _accepted = false;
  void accept(String? value) {
    if (_accepted || value == null || value.trim().isEmpty) return;
    _accepted = true;
    Navigator.pop(context, value.trim());
  }

  @override
  void dispose() {
    unawaited(_camera.dispose());
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MkStack(
    children: [
      const MkLabel(
        'Point the rear camera at the product barcode. The matched product will be added to this sale.',
      ),
      SizedBox(
        height: 220,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(MkRadius.card),
          child: MobileScanner(
            controller: _camera,
            onDetect: (capture) {
              for (final barcode in capture.barcodes) {
                if (barcode.rawValue != null) {
                  accept(barcode.rawValue);
                  break;
                }
              }
            },
            errorBuilder: (context, error) => const Center(
              child: MkLabel(
                'Camera unavailable or permission denied. Enter the barcode below.',
              ),
            ),
          ),
        ),
      ),
      MkTextField(
        label: 'Enter barcode manually',
        controller: _code,
        autocorrect: false,
        keyboardType: TextInputType.text,
        textInputAction: TextInputAction.search,
        onSubmitted: accept,
      ),
      MkButton(label: 'Search product', onPressed: () => accept(_code.text)),
    ],
  );
}

Future<Map<String, dynamic>?> showSellCustomerPicker(
  BuildContext context,
  SellController controller, {
  Map<String, dynamic>? selected,
  bool editingSale = false,
}) {
  final t = SellCopy(controller.workspace.auth.myanmar);
  return showMkSheet<Map<String, dynamic>>(
    context,
    title: t('chooseCustomer', 'Choose customer'),
    closeLabel: t('closeCustomerPicker', 'Close customer picker'),
    layout: MkSheetLayout.picker,
    child: _CustomerPicker(
      controller: controller,
      selected: selected,
      editingSale: editingSale,
    ),
  );
}

class _CustomerPicker extends StatefulWidget {
  final SellController controller;
  final Map<String, dynamic>? selected;
  final bool editingSale;
  const _CustomerPicker({
    required this.controller,
    this.selected,
    required this.editingSale,
  });
  @override
  State<_CustomerPicker> createState() => _CustomerPickerState();
}

class _CustomerPickerState extends State<_CustomerPicker> {
  late final PagedController _list;
  final _query = TextEditingController(), _scroll = ScrollController();
  Timer? _debounce;
  Map<String, dynamic>? _selected;
  @override
  void initState() {
    super.initState();
    _selected = widget.editingSale
        ? widget.selected
        : widget.controller.customer;
    _list = PagedController(
      fetch: (params) => widget.controller.api.request(
        '/customers?${Uri(queryParameters: params).query}',
      ),
    );
    unawaited(_list.reload());
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 200) unawaited(_list.loadMore());
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    _scroll.dispose();
    _list.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller,
        t = SellCopy(c.workspace.auth.myanmar),
        colors = Theme.of(context).colorScheme;
    return Theme(
      data: MkSellStyle.theme(Theme.of(context)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ListenableBuilder(
              listenable: _list,
              builder: (context, _) => MkSearchList(
                search: MkSearchField(
                  label: t('searchCustomerPlaceholder', 'Search name or phone'),
                  controller: _query,
                  onChanged: (value) {
                    _debounce?.cancel();
                    _debounce = Timer(
                      const Duration(milliseconds: 300),
                      () => _list.reload(
                        parameters: {
                          if (value.trim().isNotEmpty) 'q': value.trim(),
                        },
                      ),
                    );
                  },
                ),
                localShortcut: true,
                key: const ValueKey('customer-picker-list'),
                controller: _scroll,
                padding: const EdgeInsets.symmetric(
                  horizontal: MkSpace.pageEdge,
                  vertical: MkSpace.sm,
                ),
                children: [
                  for (final row in _list.items)
                    Padding(
                      padding: const EdgeInsets.only(bottom: MkSpace.sm),
                      child: Material(
                        color: _selected?['id'] == row['id']
                            ? colors.primaryContainer
                            : colors.surface,
                        shape: MkSurfaceStyle.cardShape,
                        child: InkWell(
                          key: ValueKey('sale-customer-${row['id']}'),
                          onTap: () => Navigator.pop(context, row),
                          borderRadius: BorderRadius.circular(
                            MkSurfaceStyle.cardRadius,
                          ),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(
                              minHeight: MkSellStyle.customerRowHeight,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(10),
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    radius: MkSellStyle.customerAvatarSize / 2,
                                    backgroundColor: colors.surfaceContainerLow,
                                    foregroundColor: colors.onPrimaryContainer,
                                    child: Text(
                                      row['name']
                                          .toString()
                                          .split(RegExp(r'\s+'))
                                          .where((w) => w.isNotEmpty)
                                          .take(2)
                                          .map((w) => w.characters.first)
                                          .join(),
                                      style: MkSellStyle.label,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          row['name'].toString(),
                                          style: MkSellStyle.customerName,
                                        ),
                                        const SizedBox(height: MkSpace.xs),
                                        Text(
                                          (row['phone'] ??
                                                  t(
                                                    'noPhone',
                                                    'No phone number',
                                                  ))
                                              .toString(),
                                          style: MkSellStyle.small,
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  SellListFooter(
                    list: _list,
                    t: t,
                    noun: t('customersNoun', 'customers'),
                    empty: (_list.query['q'] ?? '').isNotEmpty
                        ? MkEmptyState.filtered(
                            title: t('noCustomersFound', 'No customers found'),
                            message: t(
                              'customerSearchHelp',
                              'Try a different name or phone number.',
                            ),
                            icon: MkIcons.customers,
                            clearLabel: t('clearSearch', 'Clear search'),
                            onClear: () {
                              _debounce?.cancel();
                              _query.clear();
                              _list.reload(parameters: {});
                            },
                          )
                        : MkEmptyState(
                            title: t('noCustomersYet', 'No customers yet'),
                            message: t(
                              'customerEmptyHelp',
                              'Saved customers will appear here.',
                            ),
                            icon: MkIcons.customers,
                          ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: MkSpace.pageEdge,
              vertical: MkSpace.sm,
            ),
            child: LayoutBuilder(
              builder: (context, box) {
                final create = MkButton(
                  label: t('newCustomer', 'New customer'),
                  icon: MkIcons.add,
                  variant: MkButtonVariant.secondary,
                  onPressed: () => Navigator.pop(context, {'create': true}),
                );
                final walkIn = MkButton(
                  label: t('walkInCustomer', 'Walk-in customer'),
                  variant: MkButtonVariant.secondary,
                  onPressed: () => Navigator.pop(context, {'walk_in': true}),
                );
                if (widget.editingSale || !c.can('customers.create')) {
                  return SizedBox(width: double.infinity, child: walkIn);
                }
                if (box.maxWidth < 300 ||
                    MediaQuery.textScalerOf(context).scale(13) > 20) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [create, const SizedBox(height: 4), walkIn],
                  );
                }
                return Row(
                  children: [
                    Expanded(child: create),
                    const SizedBox(width: 8),
                    Expanded(child: walkIn),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

Future<String?> showSellAdminPin(BuildContext context, String message) =>
    showMkSheet<String>(
      context,
      title: 'Admin authorization',
      child: _AdminPin(message: message),
    );

class _AdminPin extends StatefulWidget {
  final String message;
  const _AdminPin({required this.message});
  @override
  State<_AdminPin> createState() => _AdminPinState();
}

class _AdminPinState extends State<_AdminPin> {
  final _pin = TextEditingController();
  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MkStack(
    children: [
      Text(widget.message),
      MkPasswordField(
        label: 'Admin PIN',
        controller: _pin,
        textInputAction: TextInputAction.done,
        onSubmitted: (value) {
          if (value.isNotEmpty) Navigator.pop(context, value);
        },
      ),
      MkButton(
        label: 'Authorize',
        onPressed: () {
          if (_pin.text.isNotEmpty) Navigator.pop(context, _pin.text);
        },
      ),
    ],
  );
}
