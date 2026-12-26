import '../auth/safety_action.dart';
import '../workspace/assistant_shortcut.dart';

import 'dart:math' as math;

import 'shop_insights.dart';
import 'catalog_model.dart';
import '../inventory/inventory_widgets.dart' show inventoryAction;

import 'package:timezone/timezone.dart' as tz;

import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show listEquals, mapEquals;
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import 'chat_controller.dart';
import 'chat_updates.dart';

import 'dart:typed_data';

import 'package:flutter/services.dart' show LengthLimitingTextInputFormatter;
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/network/api_client.dart';
import '../../core/theme/filter_theme.dart';
import '../../core/theme/navigation_theme.dart';
import '../../core/ui/mk_ui.dart';
import '../../core/ui/reference_icon.dart';
import '../sell/sale_models.dart';
import '../transactions/transactions.dart' show MkFilterDates;
import '../../core/network/paged_controller.dart';
import 'customer_controller.dart';
import 'order_controller.dart';
import 'order_documents.dart';
part 'order_filters.dart';
part 'catalog_list.dart';
part 'catalog_editor.dart';
part 'promotion_form.dart';
part 'promotion_picker.dart';
part 'shop_reviews.dart';
part 'shop_report.dart';
part 'shop_trend.dart';
part 'order_detail.dart';
part 'order_forms.dart';
part 'order_copy.dart';
part 'shop_customers.dart';
part 'buyer_profile.dart';
part 'buyer_actions.dart';
part 'buyer_conversation.dart';
part 'chat_inbox.dart';
part 'chat_products.dart';

String _t(ShopOrdersController c, String text) =>
    c.w.auth.myanmar ? (_translations[text] ?? myanmarText(text)) : text;
const _strong = TextStyle(fontSize: 14, fontWeight: FontWeight.w700);
Widget _small(BuildContext context, String value) => Text(
  value,
  style: TextStyle(
    fontSize: 11,
    height: 1.55,
    color: Theme.of(context).colorScheme.onSurfaceVariant,
  ),
);

Widget orderHeader(ShopOrdersController c, List<String> parts) =>
    ListenableBuilder(
      listenable: Listenable.merge([c, c.w.auth]),
      builder: (context, _) {
        final id = parts.length > 2 ? int.tryParse(parts[2]) : null;
        final row = c.id == id ? c.detail : null;
        final title = switch (parts.length) {
          2 => 'Orders',
          3 => row == null ? 'Order #$id' : orderRef(row),
          4 => 'Customer',
          5 => actionLabel(row ?? {}, parts.last),
          _ => 'Review customer request',
        };
        return Text(_t(c, title), maxLines: 1, overflow: TextOverflow.ellipsis);
      },
    );

class OrderToolbar extends StatefulWidget {
  final ShopOrdersController c;
  final int? id;
  const OrderToolbar(this.c, this.id, {super.key});
  @override
  State<OrderToolbar> createState() => _OrderToolbarState();
}

class _OrderToolbarState extends State<OrderToolbar> {
  bool busy = false;
  late final Timer activity;
  @override
  void initState() {
    super.initState();
    activity = Timer.periodic(const Duration(seconds: 30), (_) {
      if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
        return;
      }
      final route = widget.id;
      widget.c.refreshActivity(
        poll: true,
        openId: route,
        active: () => mounted && widget.id == route,
      );
    });
  }

  @override
  void dispose() {
    activity.cancel();
    super.dispose();
  }

  Future<void> run() async {
    final c = widget.c, epoch = c.epoch, id = widget.id;
    if (busy || !c.enabled) return;
    setState(() => busy = true);
    try {
      if (id == null) {
        final message = await saveOrders(c);
        if (mounted && epoch == c.epoch && message != null) {
          showMkSnackBar(context, message);
        }
      } else if (c.id == id && c.detail != null) {
        await printOrder(c, c.detail!);
      }
    } catch (e) {
      if (mounted && epoch == c.epoch) {
        showMkSnackBar(
          context,
          e is ApiException
              ? e.message
              : id == null
              ? 'Unable to export orders.'
              : 'Unable to print order.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.c,
    builder: (context, _) {
      final export = widget.id == null;
      return IconButton(
        tooltip: _t(widget.c, export ? 'Export CSV' : 'Print order'),
        onPressed:
            busy ||
                !export &&
                    (widget.c.id != widget.id ||
                        widget.c.detail == null ||
                        widget.c.loading ||
                        widget.c.saving)
            ? null
            : run,
        icon: busy
            ? const MkSpinner()
            : export
            ? const MkNavigationIcon(MkNavGlyph.export)
            : const MkNavigationIcon(MkNavGlyph.printer),
      );
    },
  );
}

class ShopOrdersPage extends StatefulWidget {
  final ShopOrdersController c;
  const ShopOrdersPage(this.c, {super.key});
  @override
  State<ShopOrdersPage> createState() => _ShopOrdersPageState();
}

class _ShopOrdersPageState extends State<ShopOrdersPage> {
  ShopOrdersController get c => widget.c;
  late final input = TextEditingController(text: c.search);
  final scroll = ScrollController();
  Timer? debounce;
  @override
  void initState() {
    super.initState();
    if (!c.started) {
      c.reload();
    } else {
      c.list.refreshLoaded();
    }
  }

  @override
  void dispose() {
    debounce?.cancel();
    input.dispose();
    scroll.dispose();
    super.dispose();
  }

  void search(String value) {
    debounce?.cancel();
    if (value.trim() == c.search) return;
    if (value.trim().isEmpty) {
      apply();
      return;
    }
    debounce = Timer(const Duration(milliseconds: 300), apply);
  }

  void apply([Map<String, String>? filters]) {
    if (!mounted || !c.enabled) return;
    debounce?.cancel();
    if (scroll.hasClients) scroll.jumpTo(0);
    if (filters != null) c.filters = filters;
    c.search = input.text.trim();
    c.reload();
  }

  Future<void> filter() async {
    FocusScope.of(context).unfocus();
    final ticket = c.epoch;
    final result = await _orderFilters(context, c);
    if (mounted && ticket == c.epoch && result != null) apply(result);
  }

  static const _table = MkRecordTable(
    [
      ('Order', 28),
      ('Customer', 23),
      ('Order status', 17),
      ('Payment status', 18),
      ('Total', 14),
    ],
    numeric: {4},
    minWidth: AppLayout.tablet + 2 * MkSpace.pageEdge,
  );
  @override
  Widget build(BuildContext context) => _table.layout(_orders);
  Widget _orders(bool table) => ListenableBuilder(
    listenable: Listenable.merge([c.list, c.w.auth]),
    builder: (context, _) {
      final list = c.list, n = list.items.length, total = list.total;
      final count = c.filterCount;
      return Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: double.infinity),
          child: MkRefreshIndicator(
            onRefresh: () async {
              await Future.wait([c.w.refresh(), list.refreshLoaded()]);
            },
            child: MkSearchList.separated(
              afterSearch: count == 0
                  ? null
                  : MkActiveFilters(c.filters, apply, defaults: orderDefaults),
              search: Row(
                children: [
                  Expanded(
                    child: MkSearchField(
                      controller: input,
                      onChanged: search,
                      label: _t(c, 'Search orders'),
                      clearLabel: _t(c, 'Clear order search'),
                      onSubmitted: (_) => apply(),
                      onClear: () => search(''),
                    ),
                  ),
                  const SizedBox(width: MkSpace.sm),
                  MkFilterButton(
                    count: count,
                    label: _t(c, 'Filters'),
                    onPressed: filter,
                  ),
                ],
              ),
              controller: scroll,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
              itemCount: n + 2,
              separatorBuilder: (_, _) => table
                  ? const SizedBox.shrink()
                  : const SizedBox(height: MkSpace.listGap),
              itemBuilder: (context, i) {
                if (i == 0) {
                  if (table && n > 0) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (total != null) _small(context, '$n / $total'),
                        _table.header(),
                      ],
                    );
                  }
                  if (total == null) return const SizedBox.shrink();
                  return _small(
                    context,
                    c.w.auth.myanmar
                        ? 'အော်ဒါ $total ခု${n < total ? ' အနက် $n ခု' : ''}'
                        : '${n < total ? '$n of ' : ''}$total ${total == 1 ? 'order' : 'orders'}',
                  );
                }
                if (i <= n) {
                  final row = list.items[i - 1];
                  if (table) {
                    final itemCount =
                        row['item_count'] ??
                        orderRows(row['item_previews'] ?? row['items']).length;
                    final fulfillment = _t(c, prettyOrder(row['fulfillment']));
                    final unit = _t(c, itemCount == 1 ? 'item' : 'items');
                    return _table.row(
                      context,
                      onTap: () => context.push('/shop/orders/${row['id']}'),
                      action: IconButton(
                        tooltip: context.tr('Order actions'),
                        onPressed: c.saving
                            ? null
                            : () => _quickOrder(context, c, row),
                        icon: const MkIcon(MkIcons.more),
                      ),
                      cells: [
                        MkStack(
                          gap: MkSpace.xs,
                          children: [
                            Text(
                              orderRef(row),
                              style: MkTypography.listItemTitle,
                            ),
                            _small(context, c.date(row['created_at'])),
                          ],
                        ),
                        MkStack(
                          gap: MkSpace.xs,
                          children: [
                            Text(orderBuyer(row)),
                            _small(
                              context,
                              '$fulfillment \u00b7 $itemCount $unit',
                            ),
                          ],
                        ),
                        _Status(c, row['status']),
                        _Status(c, row['payment_status']),
                        Text(
                          orderMoney(row),
                          textAlign: TextAlign.end,
                          style: MkTypography.listItemTitle,
                        ),
                      ],
                    );
                  }
                  return _OrderCard(c, row, key: ValueKey(row['id']));
                }
                final filtered = c.search.isNotEmpty || count > 0;
                return _shopListFooter(
                  context,
                  list,
                  (text) => _t(c, text),
                  _shopEmpty(
                    (text) => _t(c, text),
                    MkIcons.shoppingBag,
                    filtered
                        ? 'No orders match these filters.'
                        : 'No orders yet',
                    'Online orders will appear here.',
                    clear: filtered
                        ? () {
                            input.clear();
                            apply(Map.of(orderDefaults));
                          }
                        : null,
                  ),
                  'Retry orders',
                );
              },
            ),
          ),
        ),
      );
    },
  );
}

class _OrderCard extends StatelessWidget {
  final ShopOrdersController c;
  final OrderData row;
  final VoidCallback? open;
  const _OrderCard(this.c, this.row, {this.open, super.key});
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final items = orderRows(row['item_previews'] ?? row['items']),
        count = row['item_count'] ?? items.length;
    final requests = saleNumber(row['request_count']).toInt(),
        delivery = row['fulfillment'] == 'delivery';
    final narrow = MediaQuery.sizeOf(context).width <= 360;
    return Semantics(
      button: true,
      label: 'View order ${orderRef(row)}',
      child: MkPanel(
        padding: EdgeInsets.zero,
        child: InkWell(
          onTap:
              open ??
              () {
                FocusScope.of(context).unfocus();
                context.push('/shop/orders/${row['id']}');
              },
          child: Padding(
            padding: MkSpace.cardPadding,
            child: MkStack(
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            orderRef(row),
                            style: MkTypography.listItemTitle,
                          ),
                          _small(context, c.date(row['created_at'])),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: _Status(c, row['status'], icon: true),
                      ),
                    ),
                    if (open == null)
                      IconButton(
                        tooltip: context.tr('Order actions'),
                        onPressed: c.saving
                            ? null
                            : () => _quickOrder(context, c, row),
                        icon: const MkIcon(MkIcons.more),
                      ),
                  ],
                ),
                Row(
                  children: [
                    _avatar(context, row, narrow ? 15 : 18),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            orderBuyer(row),
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          _small(
                            context,
                            '$count ${_t(c, count == 1 ? 'item' : 'items')}',
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: narrow ? 108 : 130),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            orderMoney(row),
                            textAlign: TextAlign.right,
                            style: _strong.copyWith(fontSize: narrow ? 12 : 14),
                          ),
                          const SizedBox(height: 4),
                          _Status(c, row['payment_status']),
                        ],
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    Expanded(
                      flex: 11,
                      child: Wrap(
                        spacing: MkSpace.sm,
                        runSpacing: 5,
                        children: [
                          for (final (i, item) in items.take(4).indexed)
                            _ItemPhoto(
                              c,
                              row,
                              item,
                              size: narrow ? 29 : 34,
                              extra: i == 3 && count > 4 ? count - 3 : 0,
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      flex: 10,
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 36),
                        padding: const EdgeInsets.only(left: 10),
                        decoration: BoxDecoration(
                          border: Border(
                            left: BorderSide(color: colors.outlineVariant),
                          ),
                        ),
                        child: Row(
                          children: [
                            MkReferenceIcon(
                              delivery ? 'truck' : 'store',
                              size: 20,
                              color: colors.onSurfaceVariant,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                _t(c, prettyOrder(row['fulfillment'])),
                                style: TextStyle(
                                  fontSize: 12,
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ),
                            MkReferenceIcon(
                              'chevron-right',
                              size: 17,
                              color: colors.onSurfaceVariant,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                if (requests > 0)
                  Row(
                    children: [
                      MkIcon(MkIcons.chat, size: 16, color: colors.primary),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          c.w.auth.myanmar
                              ? 'စစ်ဆေးရန် ဖောက်သည်တောင်းဆိုချက် $requests ခု'
                              : '$requests customer request${requests == 1 ? '' : 's'} to review',
                          style: TextStyle(
                            color: colors.primary,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Widget _avatar(BuildContext context, Map row, double radius) {
  final name = orderBuyer(row)
      .replaceFirst(RegExp(r'\s*\(Telegram\)$', caseSensitive: false), '')
      .trim();
  return CircleAvatar(
    radius: radius,
    backgroundColor: Theme.of(context).colorScheme.primaryContainer,
    child: Padding(
      padding: const EdgeInsets.all(3),
      child: FittedBox(
        child: Text(
          name
              .split(RegExp(r'\s+'))
              .where((word) => word.isNotEmpty)
              .take(2)
              .map((s) => s.characters.first)
              .join()
              .toUpperCase(),
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
      ),
    ),
  );
}

class _Status extends StatelessWidget {
  final ShopOrdersController c;
  final String? value;
  final bool icon;
  const _Status(this.c, this.value, {this.icon = false});
  @override
  Widget build(BuildContext context) {
    return MkBadge(
      _t(c, prettyOrder(value)),
      literal: true,
      tone: mkStatusTone(value),
      icon: icon
          ? switch (value) {
              'completed' || 'paid' => MkIcons.checkCircle,
              'packing' => MkIcons.product,
              'dispatched' => MkIcons.truck,
              'cancelled' || 'rejected' => MkIcons.error,
              _ => MkIcons.clock,
            }
          : MkIcons.dot,
    );
  }
}

class _ItemPhoto extends StatelessWidget {
  final ShopOrdersController c;
  final OrderData order, item;
  final double size;
  final int extra;
  const _ItemPhoto(
    this.c,
    this.order,
    this.item, {
    this.size = 42,
    this.extra = 0,
  });
  @override
  Widget build(BuildContext context) {
    final url = item['photo_url'];
    final expected =
        '$orderBase/${order['id']}/items/${item['product_id']}/photo';
    return ClipRRect(
      borderRadius: BorderRadius.circular(MkRadius.small),
      child: SizedBox.square(
        dimension: size,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(
              color: Theme.of(context).scaffoldBackgroundColor,
              child: const Center(child: MkReferenceIcon('package', size: 20)),
            ),
            if (url is String && url.split('?').first == expected)
              _OrderImage(c, url, item['name'] ?? '', thumbnail: true),
            if (extra > 0)
              ColoredBox(
                color: Colors.black54,
                child: Center(
                  child: Text(
                    '+$extra',
                    style: const TextStyle(color: Colors.white, fontSize: 11),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _OrderImage extends StatefulWidget {
  final ShopOrdersController c;
  final String path, label;
  final bool thumbnail, chat;
  const _OrderImage(
    this.c,
    this.path,
    this.label, {
    this.thumbnail = false,
    this.chat = false,
  });
  @override
  State<_OrderImage> createState() => _OrderImageState();
}

class _OrderImageState extends State<_OrderImage> {
  late Future<Uint8List> data = _load();
  Future<Uint8List> _load() async => widget.c.image(widget.path);
  @override
  void didUpdateWidget(_OrderImage old) {
    super.didUpdateWidget(old);
    if (old.path != widget.path) data = _load();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List>(
    future: data,
    builder: (context, s) {
      if (s.connectionState == ConnectionState.waiting) {
        return widget.thumbnail
            ? const SizedBox()
            : const Center(child: MkSpinner());
      }
      if (s.data == null) {
        return widget.thumbnail
            ? const SizedBox()
            : TextButton(
                onPressed: () => setState(() => data = _load()),
                child: Text(_t(widget.c, 'Retry image')),
              );
      }
      if (widget.chat) return ChatPhoto(s.data!, label: widget.label);
      return Image.memory(
        s.data!,
        semanticLabel: widget.label,
        cacheWidth: widget.thumbnail ? 120 : 1600,
        fit: widget.thumbnail ? BoxFit.cover : BoxFit.contain,
        errorBuilder: (_, _, _) => widget.thumbnail
            ? const SizedBox()
            : const MkLabel('Image unavailable'),
      );
    },
  );
}

bool _canChatOrder(ShopOrdersController c, Map row) =>
    c.w.chatAllowed &&
    c.can('ecommerce_process') &&
    row['customer_key'].toString().startsWith('account:');
Future<void> _orderChat(
  BuildContext context,
  ShopOrdersController c,
  Map row,
) async {
  if (!_canChatOrder(c, row)) return;
  final key = row['customer_key'].toString(), epoch = c.epoch;
  try {
    final result = await c.w.auth.api.request(
      '$buyerBase/${Uri.encodeComponent(key)}/chat',
      method: 'POST',
      body: {},
    );
    c.guard(epoch);
    if (result is! Map) throw const ApiException('Chat is unavailable.');
    final uuid = result['thread']?['uuid'];
    if (uuid is! String || !RegExp(r'^[a-fA-F0-9-]{36}$').hasMatch(uuid)) {
      throw const ApiException('Chat is unavailable.');
    }
    if (!context.mounted ||
        ModalRoute.of(context)?.isCurrent != true ||
        !_canChatOrder(c, row)) {
      return;
    }
    c.prepareChat?.call(
      uuid,
      '${_t(c, 'Order')} ${orderRef(row)} · ${orderMoney(row)}\n',
    );
    context.push('${buyerPath(key)}/chat/$uuid');
  } catch (e) {
    if (context.mounted) {
      showMkSnackBar(context, e.toString(), tone: MkTone.warning);
    }
  }
}

Future<void> _quickOrder(
  BuildContext context,
  ShopOrdersController c,
  OrderData row,
) async {
  final id = row['id'] as int;
  await c.load(id);
  if (!context.mounted ||
      ModalRoute.of(context)?.isCurrent != true ||
      c.id != id) {
    return;
  }
  final detail = c.detail;
  if (detail == null || c.error != null) {
    showMkSnackBar(
      context,
      c.error ?? 'Order unavailable.',
      tone: MkTone.warning,
    );
    return;
  }
  final selected = await showMkSheet<String>(
    context,
    title: orderRef(detail),
    localizeTitle: false,
    layout: MkSheetLayout.menu,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const MkSheetAction(
          value: 'view',
          icon: MkIcons.eye,
          label: 'View order',
        ),
        if (_canChatOrder(c, detail))
          const MkSheetAction(
            value: 'chat',
            icon: MkIcons.chat,
            label: 'Chat with customer',
          ),
        for (final key in availableActions(detail, c.can))
          MkSheetAction(
            value: key,
            icon: MkIcons.chevronRight,
            label: _t(c, actionLabel(detail, key)),
            literal: true,
            enabled: c.canAct(detail, key),
          ),
      ],
    ),
  );
  if (!context.mounted || selected == null || c.id != id || !c.enabled) return;
  if (selected == 'chat') {
    await _orderChat(context, c, detail);
    return;
  }
  if (selected == 'view' || c.canAct(detail, selected)) {
    context.push(
      '/shop/orders/$id${selected == 'view' ? '' : '/action/$selected'}',
    );
  }
}
