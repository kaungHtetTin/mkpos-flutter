part of 'assistant.dart';

class AssistantHistoryButton extends StatelessWidget {
  final AssistantController c;
  const AssistantHistoryButton(this.c, {super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: c,
    builder: (context, _) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (c.id != null)
          IconButton(
            tooltip: context.tr('New chat'),
            icon: const MkNavigationIcon(MkNavGlyph.compose),
            onPressed: c.busy
                ? null
                : () async {
                    if (c.draft.isNotEmpty || c.file != null) {
                      final generation = c.generation;
                      if (!await showMkConfirmation(
                            context,
                            title: 'New chat',
                            message: 'Discard the current draft?',
                            confirmLabel: 'New chat',
                          ) ||
                          generation != c.generation) {
                        return;
                      }
                    }
                    await c.choose(null);
                  },
          ),
        IconButton(
          tooltip: context.tr('Conversation history'),
          icon: const MkNavigationIcon(MkNavGlyph.history),
          onPressed: c.busy
              ? null
              : () async {
                  final identity = c.w.identity;
                  final id = await showMkFilterDrawer<String>(
                    context,
                    RawDialogRoute<String>(
                      barrierDismissible: true,
                      barrierLabel: 'Close conversations',
                      barrierColor: AppTheme.primary.withValues(alpha: .42),
                      transitionDuration:
                          MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 220),
                      transitionBuilder: (_, a, _, child) => SlideTransition(
                        position: Tween(
                          begin: const Offset(1, 0),
                          end: Offset.zero,
                        ).animate(a),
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
                            child: SafeArea(child: _History(c)),
                          ),
                        ),
                      ),
                    ),
                  );
                  if (id != null && identity == c.w.identity) {
                    await c.choose(id.isEmpty ? null : id);
                  }
                },
        ),
      ],
    ),
  );
}

class _History extends StatefulWidget {
  final AssistantController c;
  const _History(this.c);
  @override
  State<_History> createState() => _HistoryState();
}

class _HistoryState extends State<_History> {
  late final list = PagedController(
    fetch: (q) async {
      final data = await widget.c.get(
        '$conversations?limit=${q['limit']}&offset=${q['offset']}',
      );
      return {
        ...data,
        if (data['has_more'] == false)
          'total': int.parse(q['offset']!) + rows(data['items']).length,
      };
    },
  );
  @override
  void initState() {
    super.initState();
    list.reload();
  }

  @override
  void dispose() {
    list.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 6, 4),
          child: Row(
            children: [
              MkIcon(MkIcons.history, color: colors.primary, size: 21),
              const SizedBox(width: 9),
              const Expanded(
                child: MkLabel(
                  'Conversations',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
              ),
              MkDismissButton(
                label: 'Close conversations',
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.all(12),
          child: SizedBox(
            width: double.infinity,
            child: MkButton(
              label: 'New chat',
              icon: MkIcons.add,
              variant: MkButtonVariant.secondary,
              onPressed: () => Navigator.pop(context, ''),
            ),
          ),
        ),
        Expanded(
          child: ListenableBuilder(
            listenable: list,
            builder: (context, _) => MkRefreshIndicator(
              onRefresh: list.reload,
              child: MkSearchList.separated(
                search: null,
                localShortcut: true,
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                itemCount: list.items.length + 1,
                separatorBuilder: (_, _) => const SizedBox(height: 6),
                itemBuilder: (_, index) {
                  if (index == list.items.length) {
                    if (list.error != null) {
                      if (index == 0) {
                        return MkEmptyState.failure(
                          message: list.error!,
                          onRetry: list.loadMore,
                        );
                      }
                      return MkStack(
                        children: [
                          MkNotice(message: list.error!, tone: MkTone.danger),
                          MkButton(label: 'Retry', onPressed: list.loadMore),
                        ],
                      );
                    }
                    if (list.loading && index > 0 && !list.refreshing) {
                      return const MkLoadingMore();
                    }
                    if (list.loading || list.refreshing) {
                      return const MkLoadingState(label: 'Loading history…');
                    }
                    if (list.hasMore) {
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (mounted && list.error == null) list.loadMore();
                      });
                      return index == 0
                          ? const MkLoadingState()
                          : const MkLoadingMore();
                    }
                    return index == 0
                        ? const MkEmptyState(
                            title: 'No conversations yet',
                            message:
                                'Your chats with Wyne Wyne will appear here.',
                            icon: MkIcons.chats,
                          )
                        : const SizedBox.shrink();
                  }
                  final row = list.items[index],
                      active = row['id'] == widget.c.id;
                  return Material(
                    color: active
                        ? colors.primaryContainer.withValues(alpha: .45)
                        : colors.surface,
                    shape: RoundedRectangleBorder(
                      side: BorderSide(
                        color: active ? colors.primary : colors.outlineVariant,
                      ),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => Navigator.pop(context, row['id']),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          children: [
                            MkIcon(
                              MkIcons.chat,
                              size: 19,
                              color: colors.primary,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    (row['title'] ?? '')
                                            .toString()
                                            .trim()
                                            .isEmpty
                                        ? 'Untitled conversation'
                                        : row['title'],
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  if (row['updated_at'] != null)
                                    Text(
                                      _date(row['updated_at']),
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: colors.onSurfaceVariant,
                                      ),
                                    ),
                                  if (active)
                                    const MkBadge(
                                      'Current chat',
                                      tone: MkTone.success,
                                    ),
                                ],
                              ),
                            ),
                            const MkIcon(MkIcons.chevronRight, size: 18),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ],
    );
  }
}
