part of 'orders.dart';

class ShopConversation extends StatefulWidget {
  final ShopChatController chat;
  final String uuid;
  final String? customerKey;
  const ShopConversation(this.chat, this.uuid, {super.key, this.customerKey});
  @override
  State<ShopConversation> createState() => _ConversationState();
}

class _ConversationState extends State<ShopConversation>
    with WidgetsBindingObserver, ChatUpdates<ShopConversation> {
  @override
  ShopChatController get chat => widget.chat;
  @override
  String get threadId => widget.uuid;
  ShopOrdersController get c => chat.orders;
  String t(String v) => _t(c, v);
  late final thread = ChatThread(chat, threadId, widget.customerKey);
  late final input = TextEditingController(text: thread.draft.text);
  final scroll = ScrollController();
  bool picking = false;
  @override
  void initState() {
    super.initState();
    thread.visible = () =>
        visible && (!scroll.hasClients || scroll.offset < 60);
    scroll.addListener(markRead);
    load();
  }

  void markRead() {
    if (scroll.offset < 60) thread.markRead();
  }

  Future<void> load({bool refresh = false}) async {
    await chat.configure(refresh: refresh);
    if (mounted && thread.active && chat.enabled) {
      ready();
      await thread.fetch();
    }
  }

  @override
  Future<void> updateChat() =>
      thread.error == null ? thread.fetch() : Future.value();
  @override
  void dispose() {
    scroll.dispose();
    input.dispose();
    thread.dispose();
    super.dispose();
  }

  Future<void> send() async {
    sendTyping(false);
    if (await thread.send() && mounted) {
      input.clear();
      if (scroll.hasClients) scroll.jumpTo(0);
    }
  }

  Future<void> pickProduct() async {
    FocusScope.of(context).unfocus();
    final item = await showMkSheet<OrderData>(
      context,
      title: t('Choose product'),
      layout: MkSheetLayout.picker,
      child: _ProductPicker(thread),
    );
    if (mounted && thread.writable && item != null) {
      setState(() {
        thread.draft.product = item;
        thread.sendError = null;
      });
    }
  }

  Future<void> pickImage() async {
    if (picking || !thread.writable) return;
    setState(() => picking = true);
    try {
      final image = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        requestFullMetadata: false,
      );
      if (image == null) return;
      if (await image.length() > 2 * 1024 * 1024) throw const FormatException();
      final bytes = await image.readAsBytes();
      final ext = await chatImageType(bytes);
      if (ext == null) throw const FormatException();
      if (mounted && thread.writable) {
        setState(() {
          thread.draft.image = bytes;
          thread.draft.name = 'chat.$ext';
          thread.sendError = null;
        });
      }
    } catch (e) {
      if (mounted) {
        showMkSnackBar(
          context,
          t(
            e is FormatException
                ? 'Choose a PNG, JPG or WebP up to 2 MB and 4096 pixels per side.'
                : 'Could not open image.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => picking = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      thread,
      c.w,
      c.w.auth,
      chat,
      chat.inbox.list,
    ]),
    builder: (context, _) {
      if (!thread.active) {
        return MkNotice(
          message: t('This action is unavailable for your account.'),
        );
      }
      if (!chat.enabled) return _chatStatus(chat, () => load(refresh: true));
      final row = thread.row, ai = row?['sales_ai'];
      final ids = thread.messages.keys.toList()..sort((a, b) => b.compareTo(a));
      final colors = Theme.of(context).colorScheme;
      final compact =
          MediaQuery.sizeOf(context).height -
              MediaQuery.viewInsetsOf(context).bottom <
          425;
      return _ConversationPane(
        chat: chat,
        selected: threadId,
        showInbox: widget.customerKey == null,
        child: ColoredBox(
          color: colors.surface,
          child: MkContentFrame(
            maxWidth: AppLayout.splitView,
            child: Column(
              children: [
                Expanded(
                  child: MkChatFeed(
                    scroll: scroll,
                    child: MkRefreshIndicator(
                      onRefresh: () async {
                        await Future.wait([c.w.refresh(), load(refresh: true)]);
                      },
                      child: Align(
                        alignment: Alignment.topCenter,
                        child: ListView.builder(
                          controller: scroll,
                          reverse: true,
                          shrinkWrap: ids.length < 20,
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: MkSpace.pagePadding,
                          itemCount: ids.length + 1,
                          itemBuilder: (context, i) {
                            if (i == ids.length) {
                              if (thread.error != null) {
                                return const SizedBox.shrink();
                              }
                              if (row == null) return const MkLoadingState();
                              if (ids.isEmpty) {
                                return _shopEmpty(
                                  t,
                                  MkIcons.chat,
                                  'No messages yet.',
                                  'Messages in this conversation will appear here.',
                                );
                              }
                              if (!thread.more) return const SizedBox.shrink();
                              if (thread.reading) return const MkLoadingMore();
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                if (mounted &&
                                    thread.more &&
                                    thread.error == null &&
                                    visible) {
                                  thread.fetch(older: true);
                                }
                              });
                              return TextButton(
                                onPressed: () => thread.fetch(older: true),
                                child: Text(t('Load older messages')),
                              );
                            }
                            final message = thread.messages[ids[i]]!;
                            final date = _chatDay(c, message['created_at']);
                            final first =
                                i == ids.length - 1 ||
                                date !=
                                    _chatDay(
                                      c,
                                      thread.messages[ids[i +
                                          1]]?['created_at'],
                                    );
                            return Column(
                              key: ValueKey(ids[i]),
                              children: [
                                if (first && date.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 12,
                                    ),
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        color: colors.surfaceContainerLow,
                                        borderRadius: BorderRadius.circular(
                                          MkRadius.control,
                                        ),
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 5,
                                        ),
                                        child: _small(context, date),
                                      ),
                                    ),
                                  ),
                                bubble(
                                  context,
                                  message,
                                  grouped:
                                      i + 1 < ids.length &&
                                      groupChatMessages(
                                        thread.messages[ids[i + 1]]!,
                                        message,
                                      ),
                                  continues:
                                      i > 0 &&
                                      groupChatMessages(
                                        message,
                                        thread.messages[ids[i - 1]]!,
                                      ),
                                  animate: i == 0 && !thread.reading,
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ),
                if (thread.writable ||
                    thread.error != null ||
                    typing ||
                    ai?['responding'] == true)
                  LayoutBuilder(
                    builder: (context, _) => ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight:
                            (MediaQuery.sizeOf(context).height -
                                    MediaQuery.viewInsetsOf(context).bottom -
                                    150)
                                .clamp(72, compact ? 118 : 300)
                                .toDouble(),
                      ),
                      child: SingleChildScrollView(
                        reverse: true,
                        child: Column(
                          children: [
                            if (thread.error != null)
                              retry(
                                thread.error!,
                                t('Retry messages'),
                                () => thread.fetch(older: thread.failedOlder),
                              ),
                            if (ai?['enabled'] == true &&
                                ai['mode'] == 'ai' &&
                                ai['responding'] == true)
                              ChatTyping(
                                "${ai['name'] ?? t('Sales assistant')} · ${t('Preparing a reply…')}",
                              ),
                            if (typing &&
                                row?['sales_ai_channel'] != 'telegram')
                              ChatTyping(t('Customer is typing…')),
                            if (thread.writable) ...[
                              if (thread.sendError != null)
                                retry(thread.sendError!, t('Retry send'), send),
                              composer(context, compact),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );
  Widget retry(String error, String label, VoidCallback action) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12),
    child: Row(
      children: [
        Expanded(
          child: Text(
            error,
            style: TextStyle(
              color: Theme.of(context).colorScheme.error,
              fontSize: 12,
            ),
          ),
        ),
        TextButton(
          onPressed: thread.working ? null : action,
          child: Text(label),
        ),
      ],
    ),
  );
  Future<void> replies() async {
    final key = WorkStore.key(c.w.workScope, 'chatReplies');
    try {
      final saved = (await WorkStore.read(key) as List? ?? [])
          .cast<String>()
          .toList();
      if (!mounted) return;
      String text = '';
      final answer = await showMkSheet<String>(
        context,
        title: 'Quick replies',
        child: StatefulBuilder(
          builder: (ctx, update) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                maxLines: 3,
                maxLength: 500,
                onChanged: (v) => text = v.trim(),
                decoration: InputDecoration(
                  hintText: context.tr('New quick reply'),
                ),
              ),
              TextButton(
                onPressed: () async {
                  if (text.isEmpty) return;
                  saved.remove(text);
                  saved.insert(0, text);
                  await WorkStore.write(key, saved);
                  if (ctx.mounted) Navigator.pop(ctx, text);
                },
                child: const MkLabel('Save and insert'),
              ),
              for (final s in saved)
                ListTile(
                  title: Text(s),
                  onTap: () => Navigator.pop(ctx, s),
                  trailing: IconButton(
                    tooltip: context.tr('Delete'),
                    onPressed: () async {
                      if (!await showMkConfirmation(
                        ctx,
                        title: 'Delete quick reply',
                        message: s,
                        confirmLabel: 'Delete',
                      )) {
                        return;
                      }
                      saved.remove(s);
                      await WorkStore.write(key, saved);
                      if (ctx.mounted) update(() {});
                    },
                    icon: const MkIcon(MkIcons.delete),
                  ),
                ),
            ],
          ),
        ),
      );
      if (!mounted || answer == null || !thread.writable) return;
      final value = [input.text, answer].where((s) => s.isNotEmpty).join(' ');
      if (value.length > 2000) {
        showMkSnackBar(context, 'Message too long', tone: MkTone.warning);
        return;
      }
      setState(() {
        thread.draft.text = value;
        input.value = TextEditingValue(
          text: value,
          selection: TextSelection.collapsed(offset: value.length),
        );
      });
    } catch (_) {
      if (mounted) {
        showMkSnackBar(
          context,
          'Draft storage unavailable',
          tone: MkTone.warning,
        );
      }
    }
  }

  Widget composer(BuildContext context, bool compact) {
    final d = thread.draft, busy = thread.working || picking;
    final colors = Theme.of(context).colorScheme;
    return MkChatComposer(
      input: input,
      enabled: !busy,
      busy: thread.working,
      sendLabel: t('Send message'),
      hint: t('Write a message'),
      maxLines: compact ? 2 : 5,
      limit: 2000,
      send: busy || d.empty ? null : send,
      onChanged: (v) {
        setState(() {
          d.text = v;
          thread.sendError = null;
        });
        sendTyping(v.trim().isNotEmpty);
      },
      leading: IconButton(
        tooltip: context.tr('Attachments'),
        icon: const MkNavigationIcon(MkNavGlyph.add, size: 22),
        style: IconButton.styleFrom(shape: const CircleBorder()),
        onPressed: busy
            ? null
            : () async {
                FocusScope.of(context).unfocus();
                final action = await showMkSheet<String>(
                  context,
                  title: 'Attachments',
                  layout: MkSheetLayout.menu,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const MkSheetAction(
                        value: 'quick',
                        label: 'Quick replies',
                        icon: MkIcons.chat,
                      ),
                      if (thread.row?['customer_key'] != null &&
                          c.w.allowed(buyerPath(thread.row!['customer_key'])))
                        const MkSheetAction(
                          value: 'history',
                          label: 'Order history',
                          icon: MkIcons.history,
                        ),
                      MkSheetAction(
                        value: 'photo',
                        label: t('Attach image'),
                        literal: true,
                        icon: MkIcons.imageSquare,
                      ),
                      MkSheetAction(
                        value: 'product',
                        label: t('Share product'),
                        literal: true,
                        icon: MkIcons.product,
                      ),
                    ],
                  ),
                );
                if (!mounted || !thread.writable || thread.working) return;
                if (action == 'quick') await replies();
                if (context.mounted &&
                    action == 'history' &&
                    thread.row?['customer_key'] != null) {
                  context.push(buyerPath(thread.row!['customer_key']));
                }
                if (action == 'photo') await pickImage();
                if (action == 'product') await pickProduct();
              },
      ),
      trailing: IconButton(
        key: const ValueKey('share-product'),
        tooltip: t('Share product'),
        onPressed: busy ? null : pickProduct,
        style: IconButton.styleFrom(shape: const CircleBorder()),
        icon: const MkNavigationIcon(MkNavGlyph.shareProduct, size: 22),
      ),
      preview: d.image == null && d.product == null
          ? null
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (d.image != null)
                  Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image.memory(
                          d.image!,
                          semanticLabel: t('Selected chat image'),
                          height: 48,
                          width: 56,
                          cacheWidth: 144,
                          fit: BoxFit.cover,
                        ),
                      ),
                      const Spacer(),
                      MkDismissButton(
                        label: t('Remove image'),
                        onPressed: busy
                            ? null
                            : () => setState(() {
                                d.image = null;
                                d.name = null;
                                thread.sendError = null;
                              }),
                      ),
                    ],
                  ),
                if (d.product != null)
                  Container(
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(MkRadius.control),
                    ),
                    margin: const EdgeInsets.only(bottom: 4),
                    padding: const EdgeInsets.fromLTRB(9, 0, 0, 4),
                    child: Row(
                      children: [
                        _productPhoto(d.product!),
                        const SizedBox(width: 10),
                        Expanded(child: _productText(context, d.product!)),
                        MkDismissButton(
                          label: t('Remove product'),
                          onPressed: busy
                              ? null
                              : () => setState(() {
                                  d.product = null;
                                  thread.sendError = null;
                                }),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }

  Widget bubble(
    BuildContext context,
    OrderData message, {
    required bool grouped,
    required bool continues,
    required bool animate,
  }) {
    final mine = message['sender'] == 'owner',
        colors = Theme.of(context).colorScheme;
    final id = message['id'] as int;
    final image = message['image'],
        expires = DateTime.tryParse(image?['expires_at'] ?? '');
    final telegram = thread.row?['sales_ai_channel'] == 'telegram';
    final time = _chatTime(c, message['created_at']);
    final expired =
        image?['status'] == 'expired' ||
        expires != null && !expires.isAfter(DateTime.now());
    final body = message['body']?.toString() ?? '';
    final seen = (thread.row?['customer_read_id'] ?? 0) >= id;
    final meta = mine
        ? colors.onPrimary.withValues(alpha: .82)
        : colors.onSurfaceVariant;
    Widget content(VoidCallback? report) => GestureDetector(
      behavior: HitTestBehavior.opaque,
      onLongPress: () => chatActions(context, body, report: report),
      child: MkChatBubble(
        mine: mine,
        grouped: grouped,
        continues: continues,
        animate: animate,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          spacing: 4,
          children: [
            if (message['is_ai'] == true && !grouped)
              Text(
                "${message['ai_name'] ?? t('Sales assistant')} · AI",
                style: TextStyle(
                  fontSize: 11,
                  color: meta,
                  fontWeight: FontWeight.w600,
                ),
              ),
            if (message['product'] != null)
              _sharedProduct(context, c, message['product']),
            if (image != null)
              if (expired)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const MkIcon(MkIcons.imageBroken),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        t('Image expired. Images are deleted after 14 days.'),
                      ),
                    ),
                  ],
                )
              else
                _OrderImage(
                  c,
                  '${thread.path}/messages/$id/image',
                  t('Chat image'),
                  chat: true,
                ),
            if (body.isNotEmpty) Text(body),
            if (!continues && (time.isNotEmpty || mine))
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    time,
                    style: TextStyle(fontSize: 11, height: 1.3, color: meta),
                  ),
                  if (mine && !telegram) ...[
                    const SizedBox(width: 4),
                    MkIcon(
                      seen ? MkIcons.checks : MkIcons.check,
                      semanticLabel: t(seen ? 'Seen' : 'Sent'),
                      size: 15,
                      color: meta,
                    ),
                  ],
                ],
              ),
            if (mine && telegram) ...[
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _telegramIcon(c, message, color: meta),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      t(_telegramLabel(message)),
                      style: TextStyle(fontSize: 11, color: meta),
                    ),
                  ),
                ],
              ),
              if (thread.writable &&
                  message['telegram_delivery']?['can_retry'] == true)
                TextButton(
                  onPressed: thread.working
                      ? null
                      : () async {
                          try {
                            await thread.action('retry', id: id);
                          } catch (e) {
                            if (context.mounted) {
                              showMkSnackBar(
                                context,
                                e.toString(),
                                tone: MkTone.danger,
                              );
                            }
                          }
                        },
                  style: TextButton.styleFrom(
                    foregroundColor: colors.onPrimary,
                  ),
                  child: Text(t('Retry delivery')),
                ),
            ],
          ],
        ),
      ),
    );
    if (mine && message['is_ai'] != true) return content(null);
    return SafetyAction(
      c.w,
      '${thread.path}/messages/$id/report',
      builder: content,
    );
  }
}

String _telegramLabel(OrderData m) => m['telegram_delivery']?['partial'] == true
    ? 'Partly sent to Telegram'
    : switch (m['telegram_delivery']?['status']) {
        'sent' => 'Sent to Telegram',
        'pending' => 'Queued for Telegram',
        'sending' => 'Sending to Telegram',
        'failed' => 'Telegram send failed',
        'suppressed' || 'not_sent' || null => 'Not sent to Telegram',
        _ => 'Telegram delivery unconfirmed',
      };
Widget _telegramIcon(ShopOrdersController c, OrderData m, {Color? color}) =>
    MkIcon(
      switch (m['telegram_delivery']?['status']) {
        'sent' => MkIcons.check,
        'pending' || 'sending' => MkIcons.clock,
        _ => MkIcons.error,
      },
      color: color,
      semanticLabel: _t(c, _telegramLabel(m)),
      size: 14,
    );
