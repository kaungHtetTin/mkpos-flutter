part of '../transactions/transactions.dart';

Map<String, String> _directions(FinanceView v) => v == FinanceView.suppliers
    ? const {
        'shop_to_supplier': 'Shop pays supplier',
        'supplier_to_shop': 'Supplier refunds shop',
      }
    : const {
        'customer_to_shop': 'Customer pays shop',
        'shop_to_customer': 'Shop pays customer',
      };

Future<Map<String, String>?> _financeFilters(
  BuildContext context,
  FinanceFeed f,
) {
  final v = f.v, draft = Map.of(f.filters);
  final category = TextEditingController();
  var customCategory = false;
  const otherCategory = '\u0000custom';
  final categories = {
    ...f.categories,
    if (draft['category'] != null) draft['category']!,
  };

  final route = RawDialogRoute<Map<String, String>>(
    barrierLabel: 'Close filters',
    barrierColor: Colors.black54,
    barrierDismissible: true,
    pageBuilder: (context, _, _) => Align(
      alignment: Alignment.centerRight,
      child: SizedBox(
        width: MkNavigationStyle.drawerWidth(MediaQuery.sizeOf(context).width),
        child: Material(
          child: SafeArea(
            child: Theme(
              data: MkFilterStyle.theme(Theme.of(context)),
              child: StatefulBuilder(
                builder: (context, change) {
                  void set(String key, String value) => change(() {
                    if (value.isEmpty) {
                      draft.remove(key);
                    } else {
                      draft[key] = value;
                    }
                  });
                  final preset = draft['preset'],
                      start = draft['start'] ?? '',
                      end = draft['end'] ?? '';
                  final invalid =
                      preset != 'all' &&
                      (start.isEmpty ||
                          end.isEmpty ||
                          start.compareTo(end) > 0);
                  return Padding(
                    padding: EdgeInsets.only(
                      bottom: MediaQuery.viewInsetsOf(context).bottom,
                    ),
                    child: Column(
                      children: [
                        Padding(
                          padding: MkFilterStyle.headerPadding,
                          child: Row(
                            children: [
                              Expanded(
                                child: MkLabel(
                                  'Filters',
                                  style: MkFilterStyle.title,
                                ),
                              ),
                              MkDismissButton(
                                label: 'Close filters',
                                onPressed: () => Navigator.pop(context),
                              ),
                            ],
                          ),
                        ),
                        const Divider(height: 1),
                        Expanded(
                          child: ListView(
                            padding: MkFilterStyle.bodyPadding,
                            children: [
                              MkStack(
                                children: [
                                  MkFilterDates(
                                    preset!,
                                    start,
                                    end,
                                    (next, from, to) => change(() {
                                      draft['preset'] = next;
                                      draft.remove('start');
                                      draft.remove('end');
                                      if (from.isNotEmpty) {
                                        draft['start'] = from;
                                      }
                                      if (to.isNotEmpty) draft['end'] = to;
                                    }),
                                    requireBoth: true,
                                  ),
                                  if (v.payment)
                                    MkFilterChoices(
                                      label: 'Direction',
                                      value: draft['direction'] ?? '',
                                      options: {
                                        '': 'All directions',
                                        ..._directions(v),
                                      },
                                      onChanged: (s) => set('direction', s),
                                    ),
                                  if (!v.report)
                                    _filterMethods(
                                      f.c.methods,
                                      draft['payment_method'] ?? '',
                                      (s) => set('payment_method', s),
                                    ),
                                  if (v == FinanceView.expenses ||
                                      v == FinanceView.products)
                                    MkFilterChoices(
                                      label: 'Category',
                                      value: customCategory
                                          ? otherCategory
                                          : draft['category'] ?? '',
                                      options: {
                                        '': 'All categories',
                                        if (v.report)
                                          '__uncategorized__': 'Uncategorized',
                                        for (final name in categories)
                                          if (!v.report ||
                                              name != '__uncategorized__')
                                            name: name,
                                        if (!v.report)
                                          otherCategory: 'Other category',
                                      },
                                      onChanged: (value) {
                                        customCategory = value == otherCategory;
                                        set(
                                          'category',
                                          customCategory ? '' : value,
                                        );
                                      },
                                    ),
                                  if (customCategory)
                                    MkTextField(
                                      label: 'Category name',
                                      controller: category,
                                    ),
                                  if (v.payment || v == FinanceView.products)
                                    MkFilterChoices(
                                      label: 'Sort by',
                                      value: draft['sort'] ?? '',
                                      options: v.payment
                                          ? const {
                                              '': 'Newest first',
                                              'oldest': 'Oldest first',
                                              'amount_desc': 'Highest amount',
                                              'amount_asc': 'Lowest amount',
                                            }
                                          : const {
                                              '': 'Highest sales amount',
                                              'sales_desc': 'Most sales',
                                              'quantity_desc':
                                                  'Most units sold',
                                              'name_asc': 'Product name',
                                            },
                                      onChanged: (s) => set('sort', s),
                                    ),
                                  if (v == FinanceView.reports)
                                    const MkNotice(
                                      message: 'The period applies to activity. Inventory and account balances are current.',
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        MkFormActions(
                          keepInline: true,
                          secondary: MkButton(
                            label: 'Reset',
                            variant: MkButtonVariant.cancel,
                            onPressed: () =>
                                Navigator.pop(context, Map.of(f.defaults)),
                          ),
                          primary: MkButton(
                            label: 'Apply',
                            onPressed: invalid
                                ? null
                                : () {
                                    if (customCategory) {
                                      if (category.text.trim().isNotEmpty) {
                                        draft['category'] = category.text
                                            .trim();
                                      }
                                    }
                                    Navigator.pop(context, draft);
                                  },
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    ),
  );
  unawaited(route.completed.then((_) => category.dispose()));
  return showMkFilterDrawer(context, route);
}
