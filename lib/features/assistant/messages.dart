part of 'assistant.dart';

class _Preview extends StatefulWidget {
  final AssistantController c;
  final AiRow attachment;
  const _Preview(this.c, this.attachment, {super.key});
  @override
  State<_Preview> createState() => _PreviewState();
}

class _PreviewState extends State<_Preview> {
  late final Future<Object?> image = _fetch();
  Future<Object?> _fetch() async {
    final attachment = widget.attachment;
    if (attachment['bytes'] != null) return attachment['bytes'];
    final path = attachment['preview_path'];
    if (path is! String ||
        !path.startsWith('${widget.c.path}/messages/') ||
        !RegExp(r'/messages/\d+/image$').hasMatch(path) ||
        path.split('/').length != 7) {
      return null;
    }
    return widget.c.api.request(path, image: true);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: image,
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) {
        return const SizedBox(height: 56, child: Center(child: MkSpinner()));
      }
      final bytes = snapshot.data;
      if (bytes is! Uint8List) return const MkLabel('Image unavailable');
      return ChatPhoto(
        bytes,
        label: widget.attachment['name'] ?? context.tr('Chat image'),
      );
    },
  );
}

class _Bubble extends StatelessWidget {
  final AssistantController c;
  final AiRow m;
  final bool grouped, continues, animate;
  const _Bubble(
    this.c,
    this.m, {
    super.key,
    this.grouped = false,
    this.continues = false,
    this.animate = false,
  });
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final user = m['role'] == 'user',
        failed = m['status'] == 'failed',
        sending = m == c.outgoing;
    final attachment = m['attachment'],
        body = m['body']?.toString() ?? '',
        report = m['error_report_request'];
    final time = _date(m['created_at'], timeOnly: true);
    final content = <Widget>[
      if (attachment != null) ...[
        if (attachment['type'] == 'image')
          _Preview(c, attachment, key: ValueKey(attachment['preview_path'])),
        Text(
          attachment['name'] ?? 'Attachment',
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
      ],
      if (body.isNotEmpty)
        if (user) Text(body) else _Reply(c, body),
    ];
    if (user) {
      return GestureDetector(
        onLongPress: () => chatActions(context, body),
        child: MkChatBubble(
          mine: true,
          grouped: grouped,
          continues: continues,
          animate: animate,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            spacing: 4,
            children: [
              ...content,
              if (!continues || sending || failed)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      time,
                      style: TextStyle(
                        fontSize: 11,
                        color: colors.onPrimary.withValues(alpha: .82),
                      ),
                    ),
                    const SizedBox(width: 4),
                    if (sending)
                      const MkSpinner(size: 12)
                    else
                      MkIcon(
                        failed
                            ? MkIcons.error
                            : m['status'] == 'completed'
                            ? MkIcons.checks
                            : MkIcons.check,
                        size: 15,
                        color: colors.onPrimary,
                      ),
                  ],
                ),
              if (failed) ...[
                Text(
                  context.tr('Reply unavailable. Your message is saved.'),
                  style: TextStyle(color: colors.onPrimary, fontSize: 12),
                ),
                MkButton(
                  label: 'Retry message',
                  icon: MkIcons.refresh,
                  variant: MkButtonVariant.secondary,
                  onPressed: c.writable
                      ? () => _sendWithDisclosure(context, c, m)
                      : null,
                ),
              ],
            ],
          ),
        ),
      );
    }
    final plain = body.replaceAllMapped(
      RegExp(r'\[([^\]]+)\]\(#mkpos-screen=[a-z_]+\)'),
      (match) => match[1]!,
    );
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: animate ? 0 : 1, end: 1),
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 180),
      builder: (_, v, child) => Opacity(
        opacity: .65 + .35 * v,
        child: Transform.translate(
          offset: Offset(0, 6 * (1 - v)),
          child: child,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(3, 18, 3, 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const _WyneMark(size: 24),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(c.name, style: MkTypography.listItemTitle),
                ),
                Text(
                  time,
                  style: MkTypography.caption.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ...content,
            if (c.owner && report != null)
              MkButton(
                label: report['report_id'] == null
                    ? 'Review support report'
                    : 'View support report',
                variant: MkButtonVariant.secondary,
                onPressed: c.busy
                    ? null
                    : () => context.push(
                        '/assistant/error-report-requests/${report['id']}',
                      ),
              ),
            Row(
              children: [
                if (plain.isNotEmpty)
                  IconButton(
                    tooltip: context.tr('Copy message'),
                    onPressed: () => copyChatText(context, plain),
                    icon: const MkIcon(MkIcons.copy, size: 17),
                  ),
                if (m['id'] is int && c.id != null)
                  SafetyAction(c.w, "${c.path}/messages/${m['id']}/report"),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Reply extends StatelessWidget {
  final AssistantController c;
  final String text;
  const _Reply(this.c, this.text);
  String? _route(String key) {
    final page = _screens[key];
    if (page == null ||
        page.$2 && !c.owner ||
        !c.w.allowed(page.$1) ||
        page.$3 != null && !c.can(page.$3!)) {
      return null;
    }
    return page.$1;
  }

  @override
  Widget build(BuildContext context) {
    final links = <String, String>{};
    final markdown = text.replaceAllMapped(
      RegExp(r'\[([^\]\n]+)\]\(#mkpos-screen=([a-z_]+)\)'),
      (m) {
        final key = m[2]!;
        if (_route(key) == null) return m[1]!;
        links[key] = m[1]!;
        return '';
      },
    ).trim();
    const heading = TextStyle(fontWeight: FontWeight.w700, fontSize: 16);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (markdown.isNotEmpty)
          MarkdownBody(
            data: markdown,
            shrinkWrap: true,
            softLineBreak: true,
            extensionSet: md.ExtensionSet.gitHubFlavored,
            styleSheet: MarkdownStyleSheet(
              p: const TextStyle(fontSize: 15, height: 1.6),
              strong: const TextStyle(fontWeight: FontWeight.w700),
              tableHead: const TextStyle(fontWeight: FontWeight.w700),
              tableCellsPadding: const EdgeInsets.symmetric(
                horizontal: 8,
                vertical: 7,
              ),
              tableBorder: TableBorder.all(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
              a: TextStyle(
                color: Theme.of(context).colorScheme.primary,
                decoration: TextDecoration.underline,
              ),
              h1: heading,
              h2: heading,
              h3: heading,
              blockSpacing: 8,
            ),
            imageBuilder: (_, _, alt) => Text(alt ?? ''),
          ),
        for (final link in links.entries)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: MkButton(
              label: link.value,
              variant: MkButtonVariant.secondary,
              icon: MkIcons.arrowRight,
              onPressed: c.busy
                  ? null
                  : () {
                      final path = _route(link.key);
                      if (path != null) context.go(path);
                    },
            ),
          ),
      ],
    );
  }
}

class _Proposals extends StatelessWidget {
  final AssistantController c;
  const _Proposals(this.c);
  @override
  Widget build(BuildContext context) {
    final actions = rows(c.actions['items']);
    Widget card(AiRow item, String kind, String title) => MkPanel(
      child: MkStack(
        gap: MkSpace.fieldGap,
        children: [
          Row(
            children: [
              MkIcon(
                MkIcons.edit,
                color: Theme.of(context).colorScheme.primary,
                size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              MkBadge(_label(item['status'])),
            ],
          ),
          if (item['preview']?['total'] != null)
            Text(
              '${item['preview']['total']} ${item['preview']['total'] == 1 ? 'change' : 'changes'}',
            ),
          if (item['target_names'] is List)
            Text((item['target_names'] as List).join(', ')),
          MkButton(
            label: 'Review',
            variant: MkButtonVariant.secondary,
            onPressed: c.busy || c.paging
                ? null
                : () => context.push('/assistant/$kind/${item['id']}'),
          ),
        ],
      ),
    );
    return MkStack(
      children: [
        if (actions.isNotEmpty) ...[
          const MkLabel(
            'Business changes',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
          ),
          const MkLabel(
            'Changes are saved only after you review and confirm them here.',
          ),
          for (final action in actions)
            card(
              action,
              'actions',
              titles[action['operation']] ?? _label(action['operation']),
            ),
          if (c.actions['has_more'] == true)
            MkButton(
              label: 'Load more changes',
              busy: c.paging,
              variant: MkButtonVariant.secondary,
              onPressed: c.busy ? null : () => c.older(proposals: true),
            ),
        ],
      ],
    );
  }
}
