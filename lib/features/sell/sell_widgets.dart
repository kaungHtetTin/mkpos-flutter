import 'package:material_ui/material_ui.dart';

import 'product_art.dart';
import '../../core/network/request_id.dart';

import '../../core/ui/mk_ui.dart';
import '../../core/ui/reference_icon.dart';
import '../../core/theme/sell_theme.dart';
import '../../core/network/paged_controller.dart';
import 'sell_controller.dart';
import 'sell_copy.dart';
import 'sale_models.dart';
part 'cart_actions.dart';

class SellPanel extends StatelessWidget {
  final Widget child;
  const SellPanel({super.key, required this.child});
  @override
  Widget build(BuildContext context) => MkPanel(child: child);
}

class SellConnection extends StatelessWidget {
  final SellController controller;
  const SellConnection({super.key, required this.controller});
  @override
  Widget build(BuildContext context) {
    final t = SellCopy(controller.workspace.auth.myanmar),
        colors = Theme.of(context).colorScheme;
    final pos = controller.local;
    final unavailable =
        controller.products.error != null || controller.metaError != null;
    return Padding(
      padding: const EdgeInsets.only(top: MkSpace.sm),
      child: Row(
        children: [
          MkMotion(
            value: (unavailable, controller.offline),
            effect: MkEffect.pulse,
            child: Container(
              width: 9,
              height: 9,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: unavailable || controller.offline
                    ? colors.error
                    : colors.primary,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              unavailable
                  ? t('connectionUnavailable', 'Connection unavailable')
                  : pos?.syncing == true
                  ? context.tr('Syncing offline sales…')
                  : pos?.downloading == true
                  ? context.tr('Updating offline catalog…')
                  : pos?.message != null
                  ? context.tr(pos!.message!)
                  : controller.offline && (pos?.waiting ?? 0) > 0
                  ? '${t('offlineMode', 'Offline mode')} · ${context.tr('Waiting to sync')} (${pos!.waiting})'
                  : '${controller.offline ? t('offlineMode', 'Offline mode') : t('onlineStatus', 'Online')} · ${controller.local?.ready == true ? t('cacheReady', 'Offline cache ready') : t('cacheNotReady', 'Offline cache not ready')}',
              style: MkSellStyle.label.copyWith(color: colors.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }
}

class SellNotices extends StatelessWidget {
  final SellController controller;
  const SellNotices({super.key, required this.controller});
  @override
  Widget build(BuildContext context) {
    final c = controller, t = SellCopy(c.workspace.auth.myanmar);
    return MkStack(
      children: [
        if (c.receipt?['offline'] == true)
          MkNotice(
            message: t(
              'offlineSaleSaved',
              'Saved on this device. Stock is checked during sync.',
            ),
          )
        else if (c.offline) ...[
          MkNotice(
            message:
                '${t('offlineFullyPaid', 'Offline · fully paid sale')} · ${t('offlineWalkInOnly', 'Walk-in customer only. This invoice will sync automatically.')}',
            tone: MkTone.warning,
          ),
          if (c.customer != null)
            MkButton(
              label: 'Use walk-in customer',
              onPressed: () => c.chooseCustomer(null),
            ),
        ],
        if (c.workspace.error != null && !c.offline)
          MkNotice(message: c.workspace.error!, tone: MkTone.warning),
        if (c.metaError != null) ...[
          MkNotice(message: c.metaError!, tone: MkTone.warning),
          TextButton(
            onPressed: c.metaLoading ? null : () => c.refresh(),
            child: const MkLabel('Retry'),
          ),
        ],
        if (c.notice != null)
          MkNotice(
            message: c.notice!,
            tone: c.completed ? MkTone.warning : MkTone.danger,
            onDismiss: c.dismissNotice,
          ),
        if (c.priceType.toLowerCase() != 'retail' ||
            c.cart.any((line) => line.priceType.toLowerCase() != 'retail'))
          MkNotice(
            message:
                '${t('nonRetailPricing', 'Non-Retail pricing')} — ${t('nonRetailPricingMessage', 'Using {names} prices. Check prices before completing this sale.', {'names': t.option(c.priceType)})}',
            tone: MkTone.warning,
          ),
      ],
    );
  }
}

class SellAddButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  const SellAddButton({
    super.key,
    required this.label,
    required this.onPressed,
  });
  @override
  Widget build(BuildContext context) => Tooltip(
    message: label,
    child: Semantics(
      button: true,
      label: label,
      enabled: onPressed != null,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(MkRadius.control),
        child: SizedBox.square(
          dimension: 48,
          child: Align(
            alignment: Alignment.centerRight,
            child: Container(
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: MkSellStyle.addButtonDecoration(
                Theme.of(context),
                onPressed != null,
              ),
              child: MkReferenceIcon(
                'plus',
                size: 18,
                color: onPressed != null
                    ? Colors.white
                    : Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class SellStockBadge extends StatelessWidget {
  final double stock;
  final SellCopy t;
  final bool showLabel;
  const SellStockBadge({
    super.key,
    required this.stock,
    required this.t,
    this.showLabel = true,
  });
  @override
  Widget build(BuildContext context) {
    return MkBadge(
      !showLabel
          ? quantityLabel(stock)
          : stock <= 0
          ? t('outOfStock', 'Out of stock')
          : t('inStock', '{stock} in stock', {'stock': quantityLabel(stock)}),
      literal: true,
      icon: MkIcons.product,
      tone: stock <= 0 ? MkTone.danger : MkTone.success,
    );
  }
}

class ProductPriceLine extends StatelessWidget {
  final String? price;
  final String unit;
  const ProductPriceLine({super.key, required this.price, required this.unit});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Wrap(
      spacing: MkSpace.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        MkLabel(
          price ?? 'Not set',
          literal: price != null,
          style: MkSellStyle.price.copyWith(
            color: price == null ? colors.onSurfaceVariant : colors.primary,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        if (price != null)
          MkLabel(
            'per $unit',
            style: MkSellStyle.small.copyWith(color: colors.onSurfaceVariant),
          ),
      ],
    );
  }
}

class SellPhoto extends StatefulWidget {
  final SellController controller;
  final Map product;
  final double width, height;
  const SellPhoto({
    super.key,
    required this.controller,
    required this.product,
    required this.width,
    required this.height,
  });
  @override
  State<SellPhoto> createState() => _SellPhotoState();
}

class _SellPhotoState extends State<SellPhoto> {
  late final _headers = widget.controller.photoHeaders();

  @override
  Widget build(BuildContext context) {
    final category = (widget.product['category'] ?? '')
        .toString()
        .trim()
        .toLowerCase();
    final colors = Theme.of(context).colorScheme;
    final ink = ProductArt.ink(colors, category);
    final placeholder = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(MkRadius.surface),
        border: Border.all(color: ink.withValues(alpha: .12), width: .75),
      ),
      child: Center(
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (MkIcons.shades[ProductArt.icon(category)] case final shade?)
              MkIcon(
                shade,
                size: (widget.width * .46).clamp(18, 38).toDouble(),
                color: ink.withValues(alpha: .22),
              ),
            MkIcon(
              ProductArt.icon(category),
              size: (widget.width * .46).clamp(18, 38).toDouble(),
              color: ink,
            ),
          ],
        ),
      ),
    );
    Widget content = placeholder;
    final path = widget.product['photo_url']?.toString() ?? '';
    if (RegExp(r'^/products/\d+/photo(?:\?|$)').hasMatch(path)) {
      final uri = widget.controller.api.config.endpoint(path);
      final scoped = uri.replace(
        queryParameters: {
          ...uri.queryParameters,
          'mkpos_image_scope': widget.controller.workspace.identity,
        },
      );
      content = FutureBuilder<Map<String, String>>(
        future: _headers,
        builder: (context, snapshot) => snapshot.hasData
            ? Image(
                image: ResizeImage(
                  NetworkImage(scoped.toString(), headers: snapshot.data),
                  width: (widget.width * MediaQuery.devicePixelRatioOf(context))
                      .ceil()
                      .clamp(1, 1024),
                  height:
                      (widget.height * MediaQuery.devicePixelRatioOf(context))
                          .ceil()
                          .clamp(1, 1024),
                  policy: ResizeImagePolicy.fit,
                ),
                fit: BoxFit.cover,
                frameBuilder: (context, image, frame, sync) {
                  if (sync) return image;
                  if (frame == null) return placeholder;
                  if (MediaQuery.disableAnimationsOf(context)) return image;
                  return TweenAnimationBuilder<double>(
                    key: ValueKey(scoped),
                    tween: Tween(begin: 0, end: 1),
                    duration: const Duration(milliseconds: 160),
                    builder: (_, value, child) =>
                        Opacity(opacity: value, child: child),
                    child: image,
                  );
                },
                errorBuilder: (_, _, _) => placeholder,
              )
            : placeholder,
      );
    }
    return ExcludeSemantics(
      child: Container(
        width: widget.width,
        height: widget.height,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: Color.alphaBlend(
            ink.withValues(
              alpha: colors.brightness == Brightness.dark ? .14 : .08,
            ),
            Theme.of(context).colorScheme.surface,
          ),
          borderRadius: BorderRadius.circular(MkRadius.surface),
        ),
        child: content,
      ),
    );
  }
}

class SellListFooter extends StatelessWidget {
  final PagedController list;
  final SellCopy t;
  final String noun;
  final MkEmptyState empty;
  const SellListFooter({
    super.key,
    required this.list,
    required this.t,
    required this.noun,
    required this.empty,
  });
  @override
  Widget build(BuildContext context) => list.refreshing
      ? const SizedBox.shrink()
      : list.items.isEmpty && list.loading
      ? const MkLoadingState()
      : list.items.isEmpty && list.error != null
      ? MkEmptyState.failure(
          title: t('loadFailed', 'Unable to load results'),
          message: list.error!,
          onRetry: list.exhausted ? list.refreshLoaded : list.loadMore,
          retryLabel: t('tryAgain', 'Try again'),
        )
      : list.items.isEmpty && !list.loading && list.exhausted
      ? empty
      : Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: MkListFooter(
            status: list.loading
                ? MkListStatus.loading
                : list.error != null
                ? MkListStatus.failed
                : list.hasMore
                ? MkListStatus.more
                : MkListStatus.exhausted,
            error: list.error,
            onLoadMore: list.exhausted ? list.refreshLoaded : list.loadMore,
            loadLabel: t('loadMore', 'Load more'),
            retryLabel: t('tryAgain', 'Try again'),
            loadingLabel: t('loadingMore', 'Loading more…'),
            endLabel:
                '${t('allCaughtUp', 'You’re all caught up')} · ${list.items.length} $noun',
          ),
        );
}

class SellSummaryBar extends StatelessWidget {
  final String label, amount, action;
  final VoidCallback? onPressed;
  final bool busy;
  final bool singleLineAction;
  const SellSummaryBar({
    super.key,
    required this.label,
    required this.amount,
    required this.action,
    required this.onPressed,
    this.busy = false,
    this.singleLineAction = false,
  });
  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.surface,
    child: Container(
      padding: MkActionStyle.footerPadding,
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 2,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: MkTypography.caption),
                MkAmount(amount, style: MkSellStyle.price),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: singleLineAction ? 4 : 3,
            child: Align(
              alignment: Alignment.centerRight,
              child: MkButton(
                label: action,
                singleLine: singleLineAction,
                trailing: const MkReferenceIcon(
                  'arrow-right',
                  color: Colors.white,
                  size: 23,
                ),
                onPressed: onPressed,
                busy: busy,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class SellQuantityControl extends StatefulWidget {
  final double value;
  final String label;
  final bool enabled;
  final ValueChanged<double> onChanged;
  const SellQuantityControl({
    super.key,
    required this.value,
    required this.label,
    required this.onChanged,
    this.enabled = true,
  });
  @override
  State<SellQuantityControl> createState() => _SellQuantityControlState();
}

class _SellQuantityControlState extends State<SellQuantityControl> {
  late final TextEditingController _text;
  final _focus = FocusNode();
  @override
  void initState() {
    super.initState();
    _text = TextEditingController(text: quantityLabel(widget.value));
  }

  @override
  void didUpdateWidget(covariant SellQuantityControl oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (saleNumber(_text.text) != widget.value) {
      _text.text = quantityLabel(widget.value);
    }
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Container(
    decoration: MkSurfaceStyle.controlDecoration(Theme.of(context).colorScheme),
    child: Row(
      children: [
        SizedBox(
          width: 28,
          height: 36,
          child: IconButton(
            tooltip: context.tr('Decrease ${widget.label}'),
            padding: EdgeInsets.zero,
            onPressed: widget.enabled
                ? () => widget.onChanged(
                    (widget.value - 1).clamp(0, double.infinity),
                  )
                : null,
            icon: const MkReferenceIcon('minus', size: 17),
          ),
        ),
        Expanded(
          child: TextField(
            controller: _text,
            focusNode: _focus,
            enabled: widget.enabled,
            textAlign: TextAlign.center,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: const TextStyle(fontSize: 13),
            decoration: InputDecoration(
              labelText: null,
              hintText: null,
              semanticCounterText: widget.label,
              filled: false,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 8),
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              disabledBorder: InputBorder.none,
            ),
            onChanged: (value) {
              if (value.isEmpty) {
                widget.onChanged(0);
              } else if (RegExp(r'^\d*\.?\d{0,3}$').hasMatch(value)) {
                widget.onChanged(saleNumber(value));
              }
            },
            onEditingComplete: () {
              _text.text = quantityLabel(widget.value);
              _focus.unfocus();
            },
          ),
        ),
        SizedBox(
          width: 28,
          height: 36,
          child: IconButton(
            tooltip: context.tr('Increase ${widget.label}'),
            padding: EdgeInsets.zero,
            onPressed: widget.enabled
                ? () => widget.onChanged(widget.value + 1)
                : null,
            icon: const MkReferenceIcon('plus', size: 17),
          ),
        ),
      ],
    ),
  );
}

class CartTarget extends InheritedWidget {
  const CartTarget({super.key, required this.anchor, required super.child});
  final GlobalKey anchor;
  @override
  bool updateShouldNotify(CartTarget oldWidget) => oldWidget.anchor != anchor;
}
