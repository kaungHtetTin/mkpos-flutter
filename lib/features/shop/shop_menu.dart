import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/ui/mk_ui.dart';
import '../../core/ui/reference_icon.dart';
import '../workspace/workspace_controller.dart';
import '../workspace/workspace_shell.dart';
import 'shop_section.dart';
import 'order_controller.dart';
import 'chat_controller.dart';
import 'shop_insights.dart';

class ShopMenuPage extends StatefulWidget {
  final WorkspaceController workspace;
  final ShopOrdersController orders;
  final ShopChatController chat;
  final ShopInsights insights;
  const ShopMenuPage(
    this.workspace, {
    super.key,
    required this.orders,
    required this.chat,
    required this.insights,
  });

  @override
  State<ShopMenuPage> createState() => _ShopMenuPageState();
}

class _ShopMenuPageState extends State<ShopMenuPage> {
  WorkspaceController get w => widget.workspace;

  bool ordersAllowed = false, requested = false;
  int requests = 0;
  int pending = 0, unanswered = 0, revision = 0;
  Future<void> _refresh({bool activity = true}) async {
    if (!ordersAllowed) return;
    final ticket = ++revision;
    final orders = widget.orders;
    Future<void> count(String url, void Function(int) apply) async {
      try {
        final response = await orders.read('$url&limit=1&offset=0');
        final total = response['total'];
        if (mounted && ticket == revision && total is int) {
          setState(() => apply(total));
        }
      } catch (_) {
        /* Optional counters never block the menu. */
      }
    }

    await Future.wait([
      if (activity) orders.refreshActivity(),
      if (w.chatAllowed) widget.chat.checkUnread(force: true),
      count('$orderBase?status=pending', (n) => pending = n),
      if (orders.can('ecommerce_process'))
        count('$orderBase?requests=1', (n) => requests = n),
      if (w.shopAccess(ShopSection.reviews) && orders.can('ecommerce_process'))
        count('$reviewBase?reply_status=unreplied', (n) => unanswered = n),
    ]);
  }

  void _attention(ShopSection section, {bool review = false}) {
    if (!w.allowed(section.path)) return;
    if (section == ShopSection.orders) {
      final c = widget.orders;
      c.search = '';
      c.filters = {
        ...orderDefaults,
        if (review) 'requests': '1' else 'status': 'pending',
      };
      c.started = false;
    } else if (section == ShopSection.reviews) {
      final r = widget.insights.reviews;
      r.reset();
      r.filters['reply_status'] = 'unreplied';
    } else {
      widget.chat.showUnread();
    }
    _open(section);
  }

  Widget _task(
    ShopSection section,
    String title,
    int count, {
    bool review = false,
  }) => InkWell(
    key: ValueKey(review ? 'attention-requests' : 'attention-${section.id}'),
    onTap: () => _attention(section, review: review),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: MkSpace.cardInset),
        child: Row(
          children: [
            MkReferenceIcon(section.icon, size: 20),
            const SizedBox(width: 10),
            Expanded(child: MkLabel(title)),
            MkBadge('$count', tone: MkTone.primary),
            const SizedBox(width: 6),
            const MkIcon(MkIcons.chevronRight, size: 18),
          ],
        ),
      ),
    ),
  );

  @override
  void initState() {
    super.initState();
    w.addListener(_accessChanged);
    widget.orders.taskChanges.addListener(_changed);
    _accessChanged();
  }

  @override
  void dispose() {
    w.removeListener(_accessChanged);
    widget.orders.taskChanges.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (requested) _refresh(activity: false);
  }

  void _accessChanged() {
    final allowed = w.allowed(ShopSection.orders.path);
    if (allowed == ordersAllowed) return;
    ordersAllowed = allowed;
    revision++;
    requests = pending = unanswered = 0;
    requested = false;
    if (allowed) widget.orders.refreshActivity();
  }

  void _open(ShopSection section) {
    if (!w.allowed(section.path)) return;
    if (section == ShopSection.chat) {
      WorkspaceShell.openShopChat(context);
    } else {
      context.push(section.path);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      w,
      w.auth,
      widget.orders.attention,
      widget.chat.unread,
    ]),
    builder: (context, _) {
      if (ordersAllowed &&
          !requested &&
          ModalRoute.isCurrentOf(context) == true &&
          TickerMode.valuesOf(context).enabled) {
        requested = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _refresh(activity: false);
        });
      }
      final my = w.auth.myanmar;
      final name = w.auth.session?.businessName.trim() ?? '';
      final configure =
          w.shopSubscribed &&
          (w.auth.session?.user['role'] == 'owner' ||
              w.permissions.contains('ecommerce_settings')) &&
          w.shopAccess(ShopSection.storefront);
      final sections = ShopSection.values.where(w.shopAccess).toList();
      final tasks = [
        if (ordersAllowed &&
            requests > 0 &&
            widget.orders.can('ecommerce_process'))
          _task(
            ShopSection.orders,
            'Customer requests',
            requests,
            review: true,
          ),
        if (ordersAllowed && pending > 0)
          _task(ShopSection.orders, 'New orders', pending),
        if (w.chatAllowed && widget.chat.unread.value > 0)
          _task(ShopSection.chat, 'Unread messages', widget.chat.unread.value),
        if (unanswered > 0 &&
            widget.orders.can('ecommerce_process') &&
            w.shopAccess(ShopSection.reviews))
          _task(ShopSection.reviews, 'Reviews awaiting reply', unanswered),
      ];
      return MkPageBody(
        scrollKey: const PageStorageKey('shop-menu'),

        refreshApp: w.refresh,
        onRefresh: () => _refresh(),
        child: MkStack(
          gap: MkSpace.sectionGap,
          children: [
            if (w.error != null)
              MkNotice(message: w.error!, tone: MkTone.warning),
            if (w.auth.error != null)
              MkNotice(message: w.auth.error!, tone: MkTone.danger),
            MkHighlightPanel(
              child: Semantics(
                label: configure
                    ? (my ? 'အွန်လိုင်းဆိုင် ပြင်ဆင်ရန်' : 'Manage storefront')
                    : null,
                button: configure,
                child: InkWell(
                  key: const ValueKey('shop-identity'),
                  onTap: configure ? () => _open(ShopSection.storefront) : null,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 80),
                    child: Padding(
                      padding: MkSpace.cardPadding,
                      child: Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: .16),
                              borderRadius: BorderRadius.circular(
                                MkRadius.control,
                              ),
                            ),
                            child: MkReferenceIcon(
                              'store',
                              size: 27,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(width: MkSpace.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  name.isNotEmpty
                                      ? name
                                      : my
                                      ? 'ကျွန်ုပ်၏ဆိုင်'
                                      : 'My Shop',
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  my
                                      ? 'အွန်လိုင်းဆိုင်ကို စီမံခန့်ခွဲရန်'
                                      : 'Manage your online shop',
                                  style: TextStyle(
                                    fontSize: 12,
                                    height: 1.5,
                                    color: MkSurfaceStyle.onHero,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (configure) ...[
                            const SizedBox(width: MkSpace.md),
                            MkReferenceIcon(
                              'chevron-right',
                              size: 20,
                              color: Colors.white,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (tasks.isNotEmpty)
              MkStack(
                children: [
                  const MkLabel('Needs attention'),
                  MkPanel(
                    padding: EdgeInsets.zero,
                    child: Column(children: tasks),
                  ),
                ],
              ),
            MkSectionGrid(
              children: [
                for (final group in ShopGroup.values)
                  if (sections.any((s) => s.group == group))
                    _ShopGroup(
                      group,
                      sections.where((s) => s.group == group).toList(),
                      my,
                      widget.orders.attention.value,
                      _open,
                    ),
              ],
            ),
            if (sections.isEmpty)
              MkPanel(
                child: Text(
                  my
                      ? 'ဤအကောင့်ဖြင့် ဆိုင်စာမျက်နှာကို အသုံးပြု၍ မရပါ။'
                      : 'This shop page is unavailable for your account.',
                ),
              ),
          ],
        ),
      );
    },
  );
}

class _ShopGroup extends StatelessWidget {
  final ShopGroup group;
  final List<ShopSection> sections;
  final bool my;
  final int count;
  final ValueChanged<ShopSection> open;
  const _ShopGroup(this.group, this.sections, this.my, this.count, this.open);
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return MkStack(
      gap: MkSpace.fieldGap,
      children: [
        Semantics(
          header: true,
          child: Text(
            my ? group.burmese : group.label,
            style: TextStyle(
              fontSize: 12,
              height: 1.5,
              fontWeight: FontWeight.w600,
              color: colors.onSurfaceVariant,
            ),
          ),
        ),
        MkPanel(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (final (index, section) in sections.indexed) ...[
                if (index > 0)
                  const Divider(
                    height: 1,
                    indent:
                        MkSpace.cardInset + MkIconTile.extent + MkIconTile.gap,
                  ),
                Semantics(
                  button: true,
                  child: InkWell(
                    key: ValueKey('shop-${section.id}'),
                    onTap: () => open(section),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 62),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: MkSpace.cardInset,
                          vertical: MkSpace.sm,
                        ),
                        child: Row(
                          children: [
                            MkIconTile(MkIcons.named[section.icon]!),
                            const SizedBox(width: MkIconTile.gap),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    section.title(my),
                                    style: MkTypography.listItemTitle,
                                  ),
                                  Text(
                                    my
                                        ? section.burmeseDescription
                                        : section.description,
                                    style: TextStyle(
                                      fontSize: 11,
                                      height: 1.5,
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (section == ShopSection.orders && count > 0) ...[
                              const SizedBox(width: 10),
                              Badge(
                                label: Text(
                                  count > 99 ? '99+' : '$count',
                                  semanticsLabel: my
                                      ? 'ဆောင်ရွက်ရန် အော်ဒါ $count ခု'
                                      : '$count orders need attention',
                                ),
                              ),
                            ],
                            const SizedBox(width: 10),
                            MkReferenceIcon(
                              'chevron-right',
                              size: 19,
                              color: colors.onSurfaceVariant,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
