part of 'orders.dart';

String _chatTime(ShopOrdersController c, dynamic value) =>
    c.date(value).split(', ').last;
String _chatDay(ShopOrdersController c, dynamic value) {
  final d = c.date(value).split(', ').first.split('/');
  if (d.length != 3) return '';
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${months[int.parse(d[1]) - 1]} ${int.parse(d[0])}, ${d[2]}';
}

String _chatName(ShopOrdersController c, OrderData row) =>
    (row['customer_name'] ?? '').trim().isEmpty
    ? _t(c, 'Customer conversation')
    : orderBuyer(row);

Widget _presence(BuildContext context, ShopOrdersController c, OrderData row) {
  final online = row['customer_active'] == true,
      telegram = row['sales_ai_channel'] == 'telegram';
  final last = c.date(
    telegram ? row['telegram_last_message_at'] : row['customer_last_seen_at'],
  );
  return Text(
    telegram
        ? ['Telegram', if (last.isNotEmpty) last].join(' · ')
        : online
        ? _t(c, 'Active now')
        : last.isEmpty
        ? _t(c, 'Offline')
        : last,
    style: TextStyle(
      fontSize: 11,
      height: 1.4,
      fontWeight: FontWeight.normal,
      color: online
          ? Theme.of(context).colorScheme.primary
          : Theme.of(context).colorScheme.onSurfaceVariant,
    ),
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
  );
}

Widget _chatAvatar(
  BuildContext context,
  ShopOrdersController c,
  OrderData row,
) => Stack(
  children: [
    _chatAvatarImage(context, c, row),
    if (row['customer_active'] == true && row['sales_ai_channel'] != 'telegram')
      Positioned(
        bottom: 1,
        right: 1,
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Theme.of(context).colorScheme.primary,
            border: Border.all(
              width: 2,
              color: Theme.of(context).colorScheme.surface,
            ),
          ),
          child: const SizedBox.square(dimension: 12),
        ),
      ),
  ],
);

Widget chatHeader(ShopChatController chat, String? id, String? key) =>
    ListenableBuilder(
      listenable: Listenable.merge([chat, chat.orders.w.auth]),
      builder: (context, _) {
        final c = chat.orders;
        if (id == null) return Text(_t(c, 'Chat'));
        final thread = chat.lookup(id, key);
        final row = thread?.row;
        if (row == null) {
          return Text(
            _t(c, 'Customer conversation'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _strong,
          );
        }
        final customer = row['customer_key'];
        final canView =
            customer is String &&
            RegExp(r'^account:[1-9]\d*$').hasMatch(customer);
        final header = Row(
          children: [
            if (MediaQuery.sizeOf(context).width >= 350) ...[
              _chatAvatar(context, c, row),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _chatName(c, row),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: MkTypography.listItemTitle,
                  ),
                  _presence(context, c, row),
                ],
              ),
            ),
          ],
        );
        if (!canView) return header;
        return Semantics(
          label: _t(c, 'View customer'),
          button: true,
          child: InkWell(
            key: const ValueKey('chat-customer'),
            onTap: () {
              FocusScope.of(context).unfocus();
              if (key == customer && context.canPop()) {
                context.pop();
              } else {
                context.push(buyerPath(customer));
              }
            },
            child: Padding(
              padding: const EdgeInsets.only(right: 6),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: header,
              ),
            ),
          ),
        );
      },
    );
Widget chatToolbar(
  ShopChatController chat,
  String? id,
  String? key,
) => ListenableBuilder(
  listenable: Listenable.merge([chat, chat.orders.w]),
  builder: (context, _) {
    String t(String v) => _t(chat.orders, v);
    if (id == null) {
      if (!chat.canBulk) return const SizedBox.shrink();
      return IconButton(
        tooltip: t('Hand over all to AI'),
        onPressed: chat.bulk
            ? null
            : () async {
                try {
                  final count = await chat.handoverAll();
                  if (context.mounted) {
                    showMkSnackBar(
                      context,
                      count == 0
                          ? t('All conversations already use AI.')
                          : '$count ${t('handed over to AI')}',
                    );
                  }
                } catch (e) {
                  if (context.mounted) {
                    showMkSnackBar(context, e.toString(), tone: MkTone.danger);
                  }
                }
              },
        icon: chat.bulk
            ? const MkSpinner()
            : const Stack(
                clipBehavior: Clip.none,
                children: [
                  MkReferenceIcon('bot'),
                  Positioned(
                    right: -5,
                    bottom: -6,
                    child: MkIcon(MkIcons.arrowsLeftRight, size: 15),
                  ),
                ],
              ),
      );
    }
    final thread = chat.lookup(id, key), ai = thread?.row?['sales_ai'];
    if (thread == null || ai?['enabled'] != true) {
      return const SizedBox.shrink();
    }
    final auto = ai['mode'] == 'ai';
    if (!thread.writable) {
      return SizedBox(
        width: 82,
        child: Text(
          t(
            auto
                ? 'AI replies'
                : ai['mode'] == 'waiting_owner'
                ? 'Needs human'
                : 'Human replies',
          ),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 11),
        ),
      );
    }
    final colors = Theme.of(context).colorScheme;
    final automated = MkTokens.of(context).automated;
    return Semantics(
      toggled: auto,
      label: t('AI replies'),
      child: TextButton(
        key: const ValueKey('chat-ai'),
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          minimumSize: const Size(48, 48),
          shape: const StadiumBorder(),
        ),
        onPressed: thread.working
            ? null
            : () async {
                try {
                  await thread.action('handoff');
                } catch (e) {
                  if (context.mounted) {
                    showMkSnackBar(context, e.toString(), tone: MkTone.danger);
                  }
                }
              },
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: auto ? automated.background : colors.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(
              AppLayout.isWorkspace(context) ? MkRadius.control : 32,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Text(
              context.tr(auto ? 'AI On' : 'AI Off'),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: auto ? automated.foreground : colors.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ),
    );
  },
);

class ShopChatInbox extends StatefulWidget {
  final ShopChatController chat;
  const ShopChatInbox(this.chat, {super.key});
  @override
  State<ShopChatInbox> createState() => _InboxState();
}

class _InboxState extends State<ShopChatInbox>
    with WidgetsBindingObserver, ChatUpdates<ShopChatInbox> {
  @override
  ShopChatController get chat => widget.chat;
  @override
  String? get threadId => null;
  BuyerResults get data => chat.inbox;
  ShopOrdersController get c => chat.orders;
  String t(String v) => _t(c, v);
  late final input = TextEditingController(text: data.search);
  final scroll = ScrollController();
  Timer? debounce;
  @override
  void initState() {
    super.initState();
    chat.onUnreadShortcut = _unread;
    load();
  }

  void _unread() {
    debounce?.cancel();
    input.clear();
    if (scroll.hasClients) scroll.jumpTo(0);
    load();
  }

  Future<void> load({bool refresh = false}) async {
    await chat.configure(refresh: refresh);
    if (!mounted || !chat.enabled) return;
    ready();
    if (refresh || !data.started) await data.refresh();
  }

  @override
  Future<void> updateChat() async {
    if (chat.enabled &&
        !data.list.loading &&
        !data.list.refreshing &&
        !chat.bulk &&
        data.list.error == null) {
      await data.refresh();
    }
  }

  @override
  void dispose() {
    if (chat.onUnreadShortcut == _unread) chat.onUnreadShortcut = null;
    debounce?.cancel();
    input.dispose();
    scroll.dispose();
    super.dispose();
  }

  void apply([Map<String, String>? filters]) {
    debounce?.cancel();
    if (!mounted || !chat.enabled) return;
    if (filters != null) data.filters = filters;
    chat.conversationOffset = 0;
    data.search = input.text.trim();
    if (scroll.hasClients) scroll.jumpTo(0);
    data.reload();
  }

  void search(String v) {
    debounce?.cancel();
    if (v.trim() == data.search) return;
    if (v.trim().isEmpty) {
      apply();
      return;
    }
    debounce = Timer(const Duration(milliseconds: 300), apply);
  }

  Future<void> filter() async {
    FocusScope.of(context).unfocus();
    final result = await _orderFilters(context, c, data);
    if (mounted && result != null) apply(result);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([chat, data.list, c.w.auth]),
    builder: (context, _) {
      final list = data.list;
      if (!chat.enabled) return _chatStatus(chat, () => load(refresh: true));
      final colors = Theme.of(context).colorScheme;
      return MkRefreshIndicator(
        onRefresh: () async {
          await Future.wait([c.w.refresh(), load(refresh: true)]);
        },
        child: MkSearchList.separated(
          search: Row(
            children: [
              Expanded(
                child: MkSearchField(
                  label: t('Customer name or phone'),
                  clearLabel: t('Clear chat search'),
                  controller: input,
                  onChanged: search,
                  onSubmitted: (_) => apply(),
                  onClear: () => search(''),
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
          afterSearch: Column(
            children: [
              if (data.count > 0)
                MkActiveFilters(data.filters, apply, defaults: data.defaults),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      t('Conversations'),
                      style: TextStyle(
                        color: colors.primary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (list.total != null)
                    MkBadge('${list.total}', tone: MkTone.primary),
                ],
              ),
            ],
          ),
          controller: scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: MkSpace.pageEdge),
          itemCount: list.items.length + 1,
          separatorBuilder: (_, _) => const SizedBox(height: MkSpace.listGap),
          itemBuilder: (context, i) {
            if (i == list.items.length) {
              return _shopListFooter(
                context,
                list,
                t,
                _shopEmpty(
                  t,
                  MkIcons.chats,
                  data.search.isNotEmpty || data.count > 0
                      ? 'No conversations found.'
                      : 'No conversations yet',
                  'Customer messages will appear here.',
                  clear: data.search.isNotEmpty || data.count > 0
                      ? () {
                          input.clear();
                          apply(Map.of(data.defaults));
                        }
                      : null,
                ),
                'Retry chats',
              );
            }
            final row = list.items[i],
                last = row['last_message'],
                unread = row['unread'] ?? 0;
            final preview = (last?['body'] ?? '').isNotEmpty
                ? last['body']
                : last?['image'] != null
                ? t('Image')
                : last?['product'] != null
                ? '${t('Product')}: ${last['product']['name']}'
                : t('No messages yet');
            return MkPanel(
              key: ValueKey(row['uuid']),
              padding: EdgeInsets.zero,
              child: InkWell(
                customBorder: MkSurfaceStyle.cardShape,
                onTap: () {
                  FocusScope.of(context).unfocus();
                  chat.conversationOffset = 0;
                  context.push('/shop/chat/${row['uuid']}');
                },
                child: Ink(
                  decoration: ShapeDecoration(
                    shape: MkSurfaceStyle.cardShape,
                    color: colors.surface,
                  ),
                  padding: MkSpace.cardPadding,
                  child: Row(
                    children: [
                      _chatAvatar(context, c, row),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _chatName(c, row),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: MkTypography.listItemTitle.copyWith(
                                color: colors.onSurface,
                                fontWeight: unread > 0
                                    ? FontWeight.w700
                                    : FontWeight.w600,
                              ),
                            ),
                            _presence(context, c, row),
                            Text(
                              preview,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontWeight: unread > 0
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                                fontSize: 12,
                              ),
                            ),
                            if (row['sales_ai']?['mode'] == 'waiting_owner')
                              MkBadge(t('Needs human'), tone: MkTone.warning)
                            else if (row['sales_ai']?['enabled'] == true &&
                                row['sales_ai']?['mode'] == 'ai')
                              MkBadge(
                                t('AI replies'),
                                literal: true,
                                icon: MkIcons.sparkle,
                                tone: MkTone.automated,
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          // Keep the row stable when opening a thread clears its badge.
                          minHeight: 64,
                          maxWidth: MediaQuery.sizeOf(context).width * .26,
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          spacing: MkSpace.labelGap,
                          children: [
                            if (last != null)
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (row['sales_ai_channel'] == 'telegram' &&
                                      last['sender'] == 'owner')
                                    _telegramIcon(c, last),
                                  Flexible(
                                    child: _small(
                                      context,
                                      _chatTime(c, last['created_at']),
                                    ),
                                  ),
                                ],
                              ),
                            if (unread > 0)
                              DecoratedBox(
                                decoration: BoxDecoration(
                                  color: colors.primary,
                                  borderRadius: BorderRadius.circular(
                                    MkRadius.pill,
                                  ),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 2,
                                    horizontal: 6,
                                  ),
                                  child: Text(
                                    '$unread ${t('unread')}',
                                    style: MkTypography.badge.copyWith(
                                      color: colors.onPrimary,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      );
    },
  );
}

Widget _chatStatus(ShopChatController chat, Future<void> Function() retry) =>
    MkPageBody(
      refreshApp: chat.orders.w.refresh,
      onRefresh: retry,
      child: chat.error != null
          ? MkStack(
              children: [
                MkNotice(message: chat.error!, tone: MkTone.danger),
                MkButton(label: _t(chat.orders, 'Retry'), onPressed: retry),
              ],
            )
          : chat.config == null
          ? const MkLoadingState()
          : Text(_t(chat.orders, 'Chat is currently unavailable.')),
    );

MkEmptyState _shopEmpty(
  String Function(String) t,
  IconData icon,
  String title,
  String message, {
  VoidCallback? clear,
  Widget? action,
}) => clear == null
    ? MkEmptyState(
        title: t(title),
        message: t(message),
        icon: icon,
        action: action,
      )
    : MkEmptyState.filtered(
        title: t(title),
        icon: icon,
        message: t('Try another search or adjust your filters.'),
        clearLabel: t('Clear search and filters'),
        onClear: clear,
      );

Widget _shopListFooter(
  BuildContext context,
  PagedController list,
  String Function(String) t,
  Widget empty,
  String retry,
) {
  if (list.error != null) {
    final retryAction = list.exhausted ? list.refreshLoaded : list.loadMore;
    if (list.items.isEmpty) {
      return MkEmptyState.failure(
        title: t('Unable to load results'),
        message: list.error!,
        retryLabel: t(retry),
        onRetry: retryAction,
      );
    }
    return MkListFooter(
      status: MkListStatus.failed,
      error: list.error,
      retryLabel: t(retry),
      onLoadMore: retryAction,
    );
  }
  if (list.refreshing) return const MkLoadingState();
  if (list.hasMore && !list.loading) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (context.mounted && list.hasMore && list.error == null) {
        list.loadMore();
      }
    });
  }
  if (list.items.isEmpty) {
    return list.loading || list.hasMore ? const MkLoadingState() : empty;
  }
  return MkListFooter(
    status: list.hasMore ? MkListStatus.loading : MkListStatus.exhausted,
    endLabel: t('You’re all caught up'),
  );
}

class ChatUnreadIcon extends StatefulWidget {
  final ShopChatController chat;
  const ChatUnreadIcon(this.chat, {super.key});
  @override
  State<ChatUnreadIcon> createState() => _ChatUnreadIconState();
}

class _ChatUnreadIconState extends State<ChatUnreadIcon> {
  late final Timer timer;
  @override
  void initState() {
    super.initState();
    // Keep badge requests off the startup path and out of background tabs.
    timer = Timer.periodic(const Duration(seconds: 5), (_) {
      final state = WidgetsBinding.instance.lifecycleState;
      if ((state == null || state == AppLifecycleState.resumed) &&
          TickerMode.valuesOf(context).enabled) {
        widget.chat.checkUnread();
      }
    });
  }

  @override
  void dispose() {
    timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: widget.chat.unread,
    builder: (context, count, _) => MkMotion(
      effect: MkEffect.pulse,
      value: count,
      child: Badge(
        backgroundColor: Theme.of(context).colorScheme.primary,
        textColor: Theme.of(context).colorScheme.onPrimary,
        isLabelVisible: count > 0,
        label: Text(count > 99 ? '99+' : '$count'),
        child: const MkNavigationIcon(MkNavGlyph.chat),
      ),
    ),
  );
}

class _ConversationPane extends StatelessWidget {
  const _ConversationPane({
    required this.chat,
    required this.selected,
    required this.showInbox,
    required this.child,
  });
  final ShopChatController chat;
  final String selected;
  final bool showInbox;
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final visible =
          showInbox && box.maxWidth >= 740 && chat.inbox.list.items.isNotEmpty;
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: visible ? (box.maxWidth * .32).clamp(260.0, 320.0) : 0,
            child: visible ? _ConversationList(chat, selected) : null,
          ),
          Expanded(child: child),
        ],
      );
    },
  );
}

class _ConversationList extends StatefulWidget {
  const _ConversationList(this.chat, this.selected);
  final ShopChatController chat;
  final String selected;
  @override
  State<_ConversationList> createState() => _ConversationListState();
}

class _ConversationListState extends State<_ConversationList> {
  late final scroll = ScrollController(
    initialScrollOffset: widget.chat.conversationOffset,
  );
  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final chat = widget.chat;
    final list = chat.inbox.list;
    return Material(
      color: colors.surface,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(right: BorderSide(color: colors.outlineVariant)),
        ),
        child: ListView.builder(
          controller: scroll,
          padding: EdgeInsets.zero,
          itemCount: list.items.length + 1,
          itemBuilder: (context, index) {
            if (index == list.items.length) {
              if (!list.hasMore && list.error == null) {
                return const SizedBox.shrink();
              }
              return _shopListFooter(
                context,
                list,
                (label) => _t(chat.orders, label),
                const SizedBox.shrink(),
                'Retry chats',
              );
            }
            final row = list.items[index];
            final id = row['uuid'];
            if (id is! String || id.isEmpty) return const SizedBox.shrink();
            return _ConversationTile(
              key: ValueKey('conversation-$id'),
              c: chat.orders,
              row: row,
              selected: id == widget.selected,
              open: () {
                chat.conversationOffset = scroll.offset;
                FocusScope.of(context).unfocus();
                context.pushReplacement('/shop/chat/$id');
              },
            );
          },
        ),
      ),
    );
  }
}

class _ConversationTile extends StatelessWidget {
  const _ConversationTile({
    super.key,
    required this.c,
    required this.row,
    required this.selected,
    required this.open,
  });
  final ShopOrdersController c;
  final OrderData row;
  final bool selected;
  final VoidCallback open;

  String preview(OrderData? last) {
    final body = (last?['body'] as String? ?? '').trim().replaceAll(
      RegExp(r'\s+'),
      ' ',
    );
    final parts = [
      if (last?['product'] != null)
        "${_t(c, 'Product')}: ${last!['product']['name']}",
      if (last?['image'] != null)
        _t(
          c,
          last!['image']['status'] == 'expired' ? 'Image expired' : 'Image',
        ),
      if (body.isNotEmpty) body,
    ];
    return parts.isEmpty ? _t(c, 'No messages yet') : parts.join(' \u00b7 ');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final last = row['last_message'] as OrderData?;
    final time = _chatTime(c, last?['created_at']);
    final unread = (row['unread'] as int?) ?? 0;
    final waiting = row['sales_ai']?['mode'] == 'waiting_owner';
    final strong = selected || unread > 0;
    final seen =
        last?['id'] is int && (row['customer_read_id'] ?? 0) >= last!['id'];
    return Semantics(
      selected: selected,
      button: true,
      child: Ink(
        decoration: BoxDecoration(
          color: selected
              ? Color.alphaBlend(
                  colors.primary.withValues(alpha: .12),
                  colors.surface,
                )
              : null,
          border: Border(
            left: BorderSide(
              width: 3,
              color: selected ? colors.primary : Colors.transparent,
            ),
            bottom: BorderSide(color: colors.outlineVariant),
          ),
        ),
        child: InkWell(
          onTap: selected ? null : open,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: MkSpace.sm,
              vertical: MkSpace.md,
            ),
            child: Row(
              spacing: MkSpace.sm,
              children: [
                _chatAvatar(context, c, row),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: MkSpace.xs,
                    children: [
                      Row(
                        spacing: MkSpace.xs,
                        children: [
                          Expanded(
                            child: Text(
                              _chatName(c, row),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: strong
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: selected
                                    ? colors.primary
                                    : colors.onSurface,
                              ),
                            ),
                          ),
                          if (time.isNotEmpty)
                            Text(
                              time,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: unread > 0
                                    ? colors.primary
                                    : colors.onSurfaceVariant,
                              ),
                            ),
                        ],
                      ),
                      Row(
                        spacing: MkSpace.xs,
                        children: [
                          if (last != null && last['sender'] == 'owner')
                            if (row['sales_ai_channel'] == 'telegram')
                              _telegramIcon(c, last)
                            else
                              MkIcon(
                                seen ? MkIcons.checks : MkIcons.check,
                                size: 14,
                                color: seen
                                    ? colors.primary
                                    : colors.onSurfaceVariant,
                                semanticLabel: _t(c, seen ? 'Seen' : 'Sent'),
                              ),
                          Expanded(
                            child: Text(
                              preview(last),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: unread > 0
                                    ? colors.onSurface
                                    : colors.onSurfaceVariant,
                                fontWeight: unread > 0
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                              ),
                            ),
                          ),
                          if (unread > 0)
                            Semantics(
                              label: "$unread ${_t(c, 'unread')}",
                              excludeSemantics: true,
                              child: Badge(
                                backgroundColor: colors.primary,
                                textColor: colors.onPrimary,
                                label: Text(unread > 99 ? '99+' : '$unread'),
                              ),
                            ),
                        ],
                      ),
                      if (waiting)
                        MkBadge(_t(c, 'Needs human'), tone: MkTone.warning),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
