part of 'orders.dart';

class ShopBuyerPage extends StatefulWidget {
  final ShopCustomersController buyers;
  final String customerKey;
  const ShopBuyerPage(this.buyers, this.customerKey, {super.key});
  @override
  State<ShopBuyerPage> createState() => _ShopBuyerPageState();
}

class _ShopBuyerPageState extends State<ShopBuyerPage> {
  late BuyerProfile p;
  void attach() {
    p = widget.buyers.attach(widget.customerKey);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !p.active) return;
      widget.buyers.changed();
      if (p.customer == null && !p.loading) p.refresh();
    });
  }

  @override
  void initState() {
    super.initState();
    attach();
  }

  @override
  void didUpdateWidget(ShopBuyerPage old) {
    super.didUpdateWidget(old);
    if (old.customerKey != widget.customerKey) {
      old.buyers.detach(p);
      attach();
    }
  }

  @override
  void dispose() {
    widget.buyers.detach(p);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([p, p.orders.w, p.orders.w.auth]),
    builder: (context, _) {
      if (p.customer == null) return _buyerLoading(p);
      return _BuyerList(p.history, key: ValueKey(p.key), profile: p);
    },
  );
}

Widget _buyerLoading(BuyerProfile p) => MkPageBody(
  refreshApp: p.orders.w.refresh,
  onRefresh: p.refresh,
  child: p.error == null
      ? const MkLoadingState()
      : MkStack(
          children: [
            MkNotice(message: p.error!, tone: MkTone.danger),
            MkButton(
              label: _t(p.orders, 'Retry'),
              onPressed: p.loading ? null : p.refresh,
            ),
          ],
        ),
);

Widget _buyerAvatar(BuildContext context, BuyerProfile p) {
  return _chatAvatarImage(context, p.orders, p.customer!);
}

Widget _chatAvatarImage(
  BuildContext context,
  ShopOrdersController c,
  OrderData row,
) {
  final path = Uri.tryParse(row['avatar_url'] ?? '')?.pathSegments.lastOrNull;
  final fallback = _avatar(context, row, 21);
  if (path == null || !RegExp(r'^[a-fA-F0-9-]{36}\.jpg$').hasMatch(path)) {
    return fallback;
  }
  final url = c.w.auth.api.config.endpoint('/ecommerce/customer/avatars/$path');
  return ClipOval(
    child: Image.network(
      url.toString(),
      width: 42,
      height: 42,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => fallback,
    ),
  );
}

class _BuyerSummary extends StatelessWidget {
  final BuyerProfile p;
  const _BuyerSummary(this.p);
  ShopOrdersController get c => p.orders;
  String t(String v) => _t(c, v);
  Future<void> options(BuildContext context) async {
    final row = p.customer!, blocked = row['blocked'] == true;
    final action = await showMkSheet<String>(
      context,
      title: t('Customer options'),
      layout: MkSheetLayout.menu,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 10, 8, 0),
            child: Text(orderBuyer(row), style: _strong),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
            child: Row(
              children: [
                MkIcon(
                  blocked ? MkIcons.prohibit : MkIcons.shieldCheck,
                  size: 20,
                  color: blocked
                      ? Theme.of(context).colorScheme.error
                      : Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _small(context, t('Account status')),
                      Text(
                        t(blocked ? 'Blocked' : 'Not blocked'),
                        style: _strong,
                      ),
                      if (blocked && (row['block_reason'] ?? '') != '')
                        Text(row['block_reason']),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (p.credit)
            MkSheetAction(
              value: 'credit',
              icon: MkIcons.userPlus,
              label: t(
                p.canLink ? 'Link credit contact' : 'Credit contact linked',
              ),
              enabled: p.canLink,
            ),
          if (p.process)
            MkSheetAction(
              value: 'block',
              icon: blocked ? MkIcons.shieldCheck : MkIcons.prohibit,
              label: t(blocked ? 'Unblock customer' : 'Block customer'),
              destructive: !blocked,
            ),
        ],
      ),
    );
    if (context.mounted &&
        action != null &&
        p.active &&
        (action == 'credit' ? p.canLink : p.process)) {
      context.push('${buyerPath(p.key)}/action/$action');
    }
  }

  @override
  Widget build(BuildContext context) {
    final row = p.customer!, report = p.report ?? <String, dynamic>{};
    final currencies = orderRows(report['currencies']);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final identity = MkStack(
      children: [
        Row(
          children: [
            _buyerAvatar(context, p),
            const SizedBox(width: MkSpace.md),
            Expanded(
              child: Wrap(
                spacing: MkSpace.sm,
                runSpacing: MkSpace.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    orderBuyer(row),
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  _buyerBadge(c, row),
                ],
              ),
            ),
          ],
        ),
        Wrap(
          spacing: MkSpace.lg,
          runSpacing: MkSpace.xs,
          children: [
            for (final (field, icon) in [
              ('phone', MkIcons.phone),
              ('email', MkIcons.envelope),
              ('address', MkIcons.mapPin),
            ])
              if ((row[field] ?? '') != '')
                _buyerContact(context, icon, row[field], compact: true),
          ],
        ),
        Wrap(
          spacing: MkSpace.sm,
          runSpacing: MkSpace.xs,
          children: [
            if (row['account_type'] == 'account')
              MkButton(
                label: t('Chat'),
                icon: MkIcons.send,
                busy: p.openingChat,
                onPressed: p.canChat && !p.openingChat
                    ? () => _openBuyerChat(context, p)
                    : null,
              ),
            MkButton(
              label: t('More'),
              variant: MkButtonVariant.secondary,
              icon: MkIcons.dotsThreeBold,
              onPressed: () => options(context),
            ),
          ],
        ),
      ],
    );
    final stats = Container(
      padding: MkSpace.cardPadding,
      decoration: BoxDecoration(
        color: colors.primaryContainer.withValues(alpha: .55),
        borderRadius: BorderRadius.circular(MkRadius.control),
      ),
      child: MkStack(
        children: [
          Row(
            children: [
              MkIcon(MkIcons.wallet, size: 18, color: colors.primary),
              const SizedBox(width: MkSpace.sm),
              Expanded(child: Text(t('Purchase statistics'), style: _strong)),
            ],
          ),
          if (currencies.isEmpty)
            _small(context, t('No completed spending yet.')),
          for (final money in currencies)
            Wrap(
              spacing: MkSpace.sm,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  orderMoney(money, money['completed_spend'] ?? 0),
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: colors.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (currencies.length > 1)
                  _small(
                    context,
                    "${money['purchase_count'] ?? 0} ${t(money['purchase_count'] == 1 ? 'order' : 'orders')}",
                  ),
              ],
            ),
          const Divider(height: 1),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (key, label) in [
                ('total_orders', 'Total orders'),
                ('completed_orders', 'Completed'),
                ('active_orders', 'Active'),
              ])
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(right: MkSpace.xs),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "${report[key] ?? '\u2014'}",
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        _small(context, t(label)),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
    return MkStack(
      children: [
        if (p.error != null) MkNotice(message: p.error!, tone: MkTone.danger),
        MkPanel(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              Padding(
                padding: MkSpace.cardPadding,
                child: LayoutBuilder(
                  builder: (context, box) {
                    final scale =
                        MediaQuery.textScalerOf(context).scale(14) / 14;
                    return box.maxWidth >= 640 * scale.clamp(1, 1.5)
                        ? Row(
                            children: [
                              Expanded(child: identity),
                              const SizedBox(width: MkSpace.lg),
                              Expanded(child: stats),
                            ],
                          )
                        : MkStack(gap: MkSpace.md, children: [identity, stats]);
                  },
                ),
              ),
              const Divider(height: 1),
              ExpansionTile(
                key: PageStorageKey('buyer-details-${p.key}'),
                title: Text(
                  t('Purchase details'),
                  style: theme.textTheme.labelLarge,
                ),
                tilePadding: const EdgeInsets.symmetric(horizontal: MkSpace.md),
                dense: true,
                shape: const Border(),
                collapsedShape: const Border(),
                childrenPadding: const EdgeInsets.fromLTRB(
                  MkSpace.md,
                  0,
                  MkSpace.md,
                  MkSpace.md,
                ),
                children: [
                  LayoutBuilder(
                    builder: (context, box) {
                      final dates = MkStack(
                        children: [
                          for (final (key, label) in [
                            ('first_purchase_at', 'First purchase'),
                            ('last_purchase_at', 'Last purchase'),
                          ])
                            _pair(
                              t(label),
                              report[key] == null
                                  ? '\u2014'
                                  : c.date(report[key]),
                            ),
                          for (final (key, label) in [
                            ('cancelled_orders', 'Cancelled'),
                            ('expired_orders', 'Expired'),
                          ])
                            _pair(t(label), "${report[key] ?? '\u2014'}"),
                        ],
                      );
                      if (currencies.isEmpty) return dates;
                      final totals = MkStack(
                        children: [
                          for (final m in currencies) ...[
                            if (m != currencies.first) const Divider(height: 1),
                            for (final (k, v) in [
                              ('average_purchase', 'Average purchase'),
                              ('refunded', 'Refunded'),
                              ('refund_pending', 'Refund pending'),
                            ])
                              _pair(t(v), orderMoney(m, m[k] ?? 0)),
                          ],
                        ],
                      );
                      return box.maxWidth >= 640
                          ? Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(child: dates),
                                const SizedBox(width: MkSpace.xxl),
                                Expanded(child: totals),
                              ],
                            )
                          : MkStack(
                              children: [
                                dates,
                                const Divider(height: 1),
                                totals,
                              ],
                            );
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
