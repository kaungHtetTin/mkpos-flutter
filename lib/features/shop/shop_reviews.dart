part of 'orders.dart';

Widget insightTitle(ShopInsights model, bool report, bool edit) =>
    ListenableBuilder(
      listenable: model.orders.w.auth,
      builder: (_, _) => Text(
        _t(
          model.orders,
          report
              ? 'Shop report'
              : edit
              ? 'Reply to review'
              : 'Reviews',
        ),
      ),
    );

class InsightActions extends StatefulWidget {
  final ShopInsights model;
  final bool analytics;
  const InsightActions(this.model, {super.key, required this.analytics});
  @override
  State<InsightActions> createState() => _InsightActionsState();
}

class _InsightActionsState extends State<InsightActions> {
  bool busy = false;
  Future<void> export() async {
    if (busy) return;
    final c = widget.model.orders, epoch = c.epoch;
    setState(() => busy = true);
    try {
      final result = await widget.model.export(analytics: widget.analytics);
      if (mounted && c.epoch == epoch && result != null) {
        showMkSnackBar(context, _t(c, result));
      }
    } catch (e) {
      if (mounted && c.epoch == epoch) {
        showMkSnackBar(
          context,
          e is ApiException ? e.message : _t(c, 'Unable to export CSV.'),
          tone: MkTone.danger,
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.model, widget.model.orders.w.auth]),
    builder: (context, _) {
      final m = widget.model, c = m.orders;
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!widget.analytics || m.report != null)
            IconButton(
              tooltip: _t(
                c,
                widget.analytics ? 'Export shop report' : 'Export reviews',
              ),
              onPressed: busy || widget.analytics && m.loading ? null : export,
              icon: busy
                  ? const MkSpinner()
                  : const MkNavigationIcon(MkNavGlyph.export),
            ),
          if (!widget.analytics && MediaQuery.sizeOf(context).width >= 390)
            IconButton(
              tooltip: _t(c, 'Review filters'),
              onPressed: () => m.openReviewFilters?.call(),
              icon: const MkNavigationIcon(MkNavGlyph.filter),
            ),
        ],
      );
    },
  );
}

Widget _tileIcon(BuildContext context, IconData icon, {double size = 34}) {
  final colors = Theme.of(context).colorScheme;
  return Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: colors.primaryContainer,
      borderRadius: BorderRadius.circular(MkRadius.control),
    ),
    child: icon == MkIcons.product
        ? MkReferenceIcon(
            'package',
            size: size > 40 ? 25 : 20,
            color: colors.primary,
          )
        : MkIcon(icon, size: 20, color: colors.primary),
  );
}

Widget _pairs(
  BuildContext context,
  List<Widget> items, {
  double minimum = 135,
}) => LayoutBuilder(
  builder: (context, box) {
    if (box.maxWidth < minimum * 2 ||
        MediaQuery.textScalerOf(context).scale(12) > 17) {
      return MkStack(children: items);
    }
    return MkStack(
      children: [
        for (int i = 0; i < items.length; i += 2)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: items[i]),
                const SizedBox(width: MkSpace.sm),
                Expanded(
                  child: i + 1 < items.length
                      ? items[i + 1]
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
      ],
    );
  },
);

class ShopReviewsPage extends StatefulWidget {
  final ShopInsights model;
  const ShopReviewsPage(this.model, {super.key});
  @override
  State<ShopReviewsPage> createState() => _ReviewsState();
}

class _ReviewsState extends State<ShopReviewsPage> {
  ShopOrdersController get c => widget.model.orders;
  BuyerResults get data => widget.model.reviews;
  late final search = TextEditingController(text: data.search);
  final scroll = ScrollController();
  Timer? debounce;
  String t(String v) => _t(c, v);
  @override
  void initState() {
    super.initState();
    widget.model.openReviewFilters = filter;
    data.refresh();
  }

  @override
  void dispose() {
    if (widget.model.openReviewFilters == filter) {
      widget.model.openReviewFilters = null;
    }
    debounce?.cancel();
    search.dispose();
    scroll.dispose();
    super.dispose();
  }

  void changed(String value) {
    debounce?.cancel();
    if (value.trim() == data.search) return;
    if (value.trim().isEmpty) {
      apply();
      return;
    }
    debounce = Timer(const Duration(milliseconds: 300), apply);
  }

  void apply([Map<String, String>? filters]) {
    debounce?.cancel();
    if (!mounted || !c.enabled) return;
    if (filters != null) data.filters = filters;
    data.search = search.text.trim();
    if (scroll.hasClients) scroll.jumpTo(0);
    data.reload();
  }

  Future<void> filter() async {
    FocusScope.of(context).unfocus();
    final epoch = c.epoch;
    final draft = await _orderFilters(context, c, data);
    if (mounted && epoch == c.epoch && draft != null) apply(draft);
  }

  Widget metric(
    IconData icon,
    String name,
    Object? count, {
    bool highlighted = false,
  }) => MkMetricCard(
    label: t(name),
    literal: true,
    icon: MkIcon(icon),
    value: count?.toString() ?? '—',
    tone: highlighted ? MkTone.primary : MkTone.neutral,
  );
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([data.list, c.w, c.w.auth]),
    builder: (context, _) {
      final list = data.list;
      return MkRefreshIndicator(
        onRefresh: () async {
          await Future.wait([c.w.refresh(), data.refresh()]);
        },
        child: MkSearchList.separated(
          afterSearch: data.count > 0
              ? MkActiveFilters(data.filters, apply, defaults: data.defaults)
              : null,
          search: Row(
            children: [
              Expanded(
                child: MkSearchField(
                  controller: search,
                  label: t('Search reviews'),
                  maxLength: 120,
                  clearLabel: t('Clear review search'),
                  onChanged: changed,
                  onSubmitted: (_) => apply(),
                  onClear: () => changed(''),
                ),
              ),
              const SizedBox(width: MkSpace.sm),
              MkFilterButton(
                count: data.count,
                label: t('Filters'),
                onPressed: filter,
              ),
            ],
          ),
          controller: scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(
            MkSpace.pageEdge,
            0,
            MkSpace.pageEdge,
            MkSpace.md,
          ),
          itemCount: list.items.length + 2,
          separatorBuilder: (_, _) => const SizedBox(height: MkSpace.listGap),
          itemBuilder: (context, i) {
            if (i == 0) {
              return MkMetricPair(
                metric(
                  MkIcons.chat,
                  'Matching reviews',
                  list.total,
                  highlighted: true,
                ),
                metric(
                  MkIcons.arrowBendUpLeft,
                  'Awaiting reply shown',
                  list.total == null && list.items.isEmpty
                      ? null
                      : list.items.where((r) => !_hasReply(r)).length,
                ),
              );
            }
            if (i > list.items.length) {
              final filtered = data.search.isNotEmpty || data.count > 0;
              return _shopListFooter(
                context,
                list,
                t,
                _shopEmpty(
                  t,
                  MkIcons.star,
                  filtered ? 'No reviews found' : 'No reviews yet',
                  'Shop and product reviews will appear here.',
                  clear: filtered
                      ? () {
                          search.clear();
                          apply(Map.of(data.defaults));
                        }
                      : null,
                ),
                'Retry reviews',
              );
            }
            final row = list.items[i - 1], replied = _hasReply(row);
            final action = c.can('ecommerce_process')
                ? MkButton(
                    label: t(replied ? 'Edit reply' : 'Reply'),
                    variant: replied
                        ? MkButtonVariant.secondary
                        : MkButtonVariant.primary,
                    onPressed: () {
                      FocusScope.of(context).unfocus();
                      context.push('/shop/reviews/${row['id']}/edit');
                    },
                  )
                : null;
            return MkPanel(
              key: ValueKey<int>(row['id']),
              child: MkSectionGrid(
                minWidth: 340,
                children: [
                  _ReviewContext(c, row),
                  if (replied)
                    _ReplySnapshot(c, row, action: action)
                  else
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: MkSpace.sm,
                      children: [
                        MkBadge(t('Awaiting reply'), tone: MkTone.warning),
                        ?action,
                      ],
                    ),
                ],
              ),
            );
          },
        ),
      );
    },
  );
}

bool _hasReply(OrderData r) => (r['reply'] ?? '').toString().isNotEmpty;

class _ReviewContext extends StatelessWidget {
  final ShopOrdersController c;
  final OrderData row;
  const _ReviewContext(this.c, this.row);
  @override
  Widget build(BuildContext context) {
    String t(String v) => _t(c, v);
    final product = saleNumber(row['target_id']) > 0;
    final rating = saleNumber(row['rating']).clamp(0, 5);
    final colors = Theme.of(context).colorScheme;
    final stars = Semantics(
      label: '$rating ${t('out of 5 stars')}',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (int i = 1; i <= 5; i++)
            AnimatedSwitcher(
              duration: MkIconStyle.duration(context),
              transitionBuilder: _starTransition,
              child: MkIcon(
                key: ValueKey(i <= rating),
                i <= rating ? MkIcons.starFill : MkIcons.star,
                size: 14,
                color: i <= rating ? colors.primary : colors.outline,
              ),
            ),
          const SizedBox(width: 3),
          Text(
            rating.toStringAsFixed(1),
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
    final compact =
        MediaQuery.sizeOf(context).width < 351 ||
        MediaQuery.textScalerOf(context).scale(12) > 14;
    return MkStack(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if ((row['customer_name'] ?? '').trim().isEmpty)
              const CircleAvatar(
                radius: 16,
                child: MkIcon(MkIcons.customer, size: 18),
              )
            else
              _avatar(context, row, 16),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: MkSpace.labelGap,
                children: [
                  Text(
                    (row['customer_name'] ?? '').trim().isEmpty
                        ? t('Guest customer')
                        : orderBuyer(row),
                    style: MkTypography.listItemTitle,
                  ),
                  _small(
                    context,
                    "${c.date(row['created_at'])} / ${t(product ? 'Product review' : 'Shop review')}",
                  ),
                  if (compact) stars,
                ],
              ),
            ),
            if (!compact) stars,
            SafetyAction(c.w, "$reviewBase/${row['id']}/report"),
          ],
        ),
        if (product) ...[
          Padding(
            padding: const EdgeInsets.all(6),
            child: Row(
              children: [
                Stack(
                  children: [
                    _tileIcon(context, MkIcons.product, size: 47),
                    if (row['photo_url'] != null)
                      Positioned.fill(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(MkRadius.control),
                          child: _OrderImage(
                            c,
                            '$reviewBase/${row['id']}/photo',
                            row['product_name'] ?? t('Product review'),
                            thumbnail: true,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        row['product_name'] ?? t('Product review'),
                        style: MkTypography.listItemTitle,
                      ),
                      if (row['product_unit'] != null)
                        _small(context, row['product_unit']),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
        ],
        if ((row['comment'] ?? '').isEmpty)
          _small(context, t('Rating only'))
        else
          Text(row['comment']),
      ],
    );
  }
}

class _ReplySnapshot extends StatelessWidget {
  final ShopOrdersController c;
  final OrderData row;
  final Widget? action;
  final bool editor;
  const _ReplySnapshot(this.c, this.row, {this.action, this.editor = false});
  @override
  Widget build(BuildContext context) {
    final header = Row(
      children: [
        _tileIcon(context, MkIcons.shop, size: 30),
        const SizedBox(width: 7),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _t(c, editor ? 'Your existing reply' : 'Your reply'),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (row['replied_at'] != null)
                _small(context, c.date(row['replied_at'])),
            ],
          ),
        ),
      ],
    );
    final content = MkStack(
      children: [
        if (action == null)
          header
        else
          LayoutBuilder(
            builder: (context, box) =>
                box.maxWidth < 290 ||
                    MediaQuery.textScalerOf(context).scale(12) > 15
                ? MkStack(
                    children: [
                      header,
                      Align(alignment: Alignment.centerRight, child: action),
                    ],
                  )
                : Row(
                    children: [
                      Expanded(child: header),
                      action!,
                    ],
                  ),
          ),
        Text(row['reply']),
      ],
    );
    if (editor) return MkPanel(child: content);
    return Container(
      padding: MkSpace.cardPadding,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primaryContainer
            .withValues(alpha: .55),
        borderRadius: BorderRadius.circular(MkRadius.control),
      ),
      child: content,
    );
  }
}

class ShopReplyPage extends StatefulWidget {
  final ShopInsights model;
  final int id;
  const ShopReplyPage(this.model, this.id, {super.key});
  @override
  State<ShopReplyPage> createState() => _ReplyState();
}

class _ReplyState extends State<ShopReplyPage> {
  ShopOrdersController get c => widget.model.orders;
  final input = TextEditingController();
  OrderData? row;
  bool busy = false, loading = false;
  String? error, fieldError;
  String t(String v) => _t(c, v);
  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> load() async {
    if (!c.can('ecommerce_process') || busy || loading) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final result = await c.read('$reviewBase/${widget.id}');
      if (!mounted || !c.can('ecommerce_process')) return;
      if (result['id'] != widget.id) {
        throw const ApiException('Review unavailable.');
      }
      if (row == null) input.text = result['reply'] ?? '';
      row = result;
    } catch (e) {
      if (mounted) error = e.toString();
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> save() async {
    if (busy || loading || row == null) return;
    final route = ModalRoute.of(context);
    FocusScope.of(context).unfocus();
    setState(() {
      busy = true;
      error = fieldError = null;
    });
    try {
      await widget.model.saveReply(widget.id, input.text);
      if (mounted && route?.isCurrent == true) context.pop();
    } catch (e) {
      if (mounted) {
        setState(() {
          error = e.toString();
          final errors = e is ApiException
              ? e.payload?['errors']?['reply']
              : null;
          if (errors is List && errors.isNotEmpty) {
            fieldError = errors.first.toString();
          }
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([c.w, c.w.auth]),
    builder: (context, _) {
      if (!c.can('ecommerce_process')) {
        return MkPageBody(
          child: MkNotice(
            message: t('You do not have permission to reply to reviews.'),
            tone: MkTone.danger,
          ),
        );
      }
      final r = row;
      return PopScope(
        canPop: !busy,
        child: Column(
          children: [
            Expanded(
              child: MkPageBody(
                refreshApp: c.w.refresh,
                onRefresh: load,
                child: MkStack(
                  gap: MkSpace.sectionGap,
                  children: [
                    if (error != null)
                      MkNotice(message: error!, tone: MkTone.danger),
                    if (r == null)
                      if (loading)
                        const MkLoadingState()
                      else
                        MkButton(label: t('Retry'), onPressed: load)
                    else ...[
                      MkPanel(child: _ReviewContext(c, r)),
                      if (_hasReply(r)) _ReplySnapshot(c, r, editor: true),
                      MkPanel(
                        child: MkStack(
                          children: [
                            Text(t('Public reply'), style: _strong),
                            Text(
                              t(
                                'This will be visible to the customer on your shop.',
                              ),
                            ),
                            MkTextField(
                              label: t('Public reply'),
                              showLabel: false,
                              controller: input,
                              enabled: !busy,
                              error: fieldError,
                              maxLines: 4,
                              keyboardType: TextInputType.multiline,
                              inputFormatters: [
                                LengthLimitingTextInputFormatter(2000),
                              ],
                            ),
                            ValueListenableBuilder(
                              valueListenable: input,
                              builder: (context, value, _) => Align(
                                alignment: Alignment.centerRight,
                                child: _small(
                                  context,
                                  '${value.text.characters.length}/2000',
                                ),
                              ),
                            ),
                            if (_hasReply(r))
                              MkNotice(
                                tone: MkTone.warning,
                                message:
                                    "${t('Leaving this empty will remove your existing reply.')} ${t('If you want to remove your reply, clear the text and then save.')}",
                              )
                            else
                              _small(
                                context,
                                t(
                                  'Leave blank to keep this review without a reply.',
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (r != null)
              MkFormActions(
                secondary: MkButton(
                  label: t('Cancel'),
                  variant: MkButtonVariant.cancel,
                  onPressed: busy ? null : () => context.pop(),
                ),
                primary: MkButton(
                  label: t('Save reply'),
                  busy: busy,
                  onPressed: busy || loading ? null : save,
                ),
              ),
          ],
        ),
      );
    },
  );
}

Widget _starTransition(Widget child, Animation<double> animation) =>
    ScaleTransition(
      scale: CurvedAnimation(parent: animation, curve: Curves.easeOutBack),
      child: child,
    );
