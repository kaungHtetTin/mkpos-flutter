import '../auth/safety_action.dart';

import 'package:flutter_svg/flutter_svg.dart';

import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/services.dart'
    show LengthLimitingTextInputFormatter, FilteringTextInputFormatter;
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:go_router/go_router.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:material_ui/material_ui.dart';

import '../../core/network/api_client.dart';
import '../../core/network/paged_controller.dart';
import '../../core/theme/navigation_theme.dart';
import '../../core/ui/mk_ui.dart';
import 'controller.dart';

part 'copy.dart';
part 'history.dart';
part 'messages.dart';
part 'review.dart';

String _date(dynamic value, {bool timeOnly = false, bool reset = false}) {
  final date = DateTime.tryParse('$value');
  if (date == null) return '';
  final d = reset
      ? date.toUtc().add(const Duration(minutes: 390))
      : date.toLocal();
  final time =
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  if (timeOnly) return time;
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
  const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  final short = '${months[d.month - 1]} ${d.day}';
  return reset ? '${days[d.weekday - 1]}, $short' : '$short, ${d.year}  $time';
}

Future<void> _sendWithDisclosure(
  BuildContext context,
  AssistantController c, [
  AiRow? retry,
]) async {
  if (!c.writable) return;
  if (!c.aiDisclosureAccepted) {
    final generation = c.generation;
    final agree = await showMkConfirmation(
      context,
      title: 'Use AI assistance?',
      message: 'Wyne Wyne sends your messages, selected files, chat context and relevant business data to AI providers to generate replies. Only share information you are authorized to use. Do not send passwords or PINs.',
      confirmLabel: 'Agree and send',
    );
    if (!agree ||
        !context.mounted ||
        generation != c.generation ||
        !c.writable) {
      return;
    }
    c.aiDisclosureAccepted = true;
  }
  await c.send(retry);
}

class AssistantTitle extends StatelessWidget {
  final AssistantController c;
  const AssistantTitle(this.c, {super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: c,
    builder: (context, _) {
      final usage = c.config['weekly_usage'];
      final num limit = usage?['limit'] ?? 0;
      final double? left = limit > 0 && usage['remaining'] is num
          ? ((usage['remaining'] as num) / limit).clamp(0.0, 1.0)
          : null;
      final tenths = ((left ?? 0) * 1000).round();
      final reset = _date(usage?['resets_at'], reset: true);
      final colors = Theme.of(context).colorScheme;
      return MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.25,
        child: LayoutBuilder(
          builder: (context, box) => Row(
            children: [
              if (box.maxWidth >= (left == null ? 145 : 192)) ...[
                const _WyneMark(size: 32),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      c.name,
                      style: TextStyle(
                        color: colors.onSurface,
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ),
              if (left != null)
                InkWell(
                  borderRadius: BorderRadius.circular(
                    AppLayout.isWorkspace(context) ? MkRadius.control : 24,
                  ),
                  onTap: () => showMkSheet<void>(
                    context,
                    title: 'Weekly usage',
                    child: MkStack(
                      children: [
                        Text(
                          c.my
                              ? 'တစ်ပတ်စာ $limit စောင်အနက် ${usage['remaining']} စောင် ကျန်ပါသည်'
                              : '${usage['remaining']} of $limit weekly messages left',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        LinearProgressIndicator(
                          value: left,
                          borderRadius: BorderRadius.circular(6),
                          minHeight: 6,
                        ),
                        if (reset.isNotEmpty)
                          Text(c.my ? 'ပြန်စမည့်နေ့ $reset' : 'Resets $reset'),
                      ],
                    ),
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    child: Center(
                      child: Tooltip(
                        message: context.tr('Weekly usage'),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: left < .15
                                ? colors.errorContainer
                                : colors.primaryContainer,
                            borderRadius: BorderRadius.circular(
                              AppLayout.isWorkspace(context)
                                  ? MkRadius.control
                                  : 20,
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 4,
                            ),
                            child: Text(
                              '${tenths % 10 == 0 ? tenths ~/ 10 : tenths / 10}%',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: left < .15
                                    ? colors.onErrorContainer
                                    : colors.onPrimaryContainer,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}

class _WyneMark extends StatelessWidget {
  const _WyneMark({required this.size});
  final double size;
  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xff24b58e), Color(0xff00614d)],
        ),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: .16),
            blurRadius: size * .35,
            offset: Offset(0, size * .1),
          ),
        ],
      ),
      child: SizedBox.square(
        dimension: size,
        child: Center(
          child: SvgPicture.asset(
            'assets/navigation/wyne-wyne.svg',
            width: size * .55,
            height: size * .55,
            excludeFromSemantics: true,
            colorFilter: const ColorFilter.mode(Colors.white, BlendMode.srcIn),
          ),
        ),
      ),
    );
  }
}

class AssistantPage extends StatefulWidget {
  final AssistantController controller;
  const AssistantPage(this.controller, {super.key});
  @override
  State<AssistantPage> createState() => _AssistantPageState();
}

class _AssistantPageState extends State<AssistantPage>
    with WidgetsBindingObserver {
  AssistantController get c => widget.controller;
  final input = TextEditingController();
  final scroll = ScrollController();
  bool active = false, foreground = true;
  String? thread;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    c.addListener(_changed);
    input.text = c.draft;
    scroll.addListener(_older);
  }

  void _older() {
    if (active &&
        scroll.hasClients &&
        scroll.position.extentAfter < 100 &&
        c.before != null &&
        c.error == null &&
        !c.busy &&
        !c.paging) {
      unawaited(c.older());
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    active = TickerMode.valuesOf(context).enabled;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) c.visible(active && foreground);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    c.visible(active && foreground);
  }

  void _changed() {
    if (!mounted) return;
    if (input.text != c.draft) {
      input.value = TextEditingValue(
        text: c.draft,
        selection: TextSelection.collapsed(offset: c.draft.length),
      );
    }
    final reset = thread != c.id || c.sending;
    thread = c.id;
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !scroll.hasClients) return;
      if (reset && scroll.offset > 0) scroll.jumpTo(0);
      _older();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    c.removeListener(_changed);
    c.visible(false);
    input.dispose();
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final sending = c.outgoing;
    final messages = [
      for (final row in c.messages)
        if (sending == null || row['client_id'] != sending['client_id']) row,
      ?sending,
    ];
    final proposals = c.owner && rows(c.actions['items']).isNotEmpty;
    final children = <Widget>[
      if (c.before != null)
        MkButton(
          label: 'Load older messages',
          busy: c.paging,
          variant: MkButtonVariant.ghost,
          onPressed: c.busy ? null : () => c.older(),
        ),
      if (c.loading) const MkLoadingState(label: 'Loading messages…'),
      if (!c.loading && messages.isEmpty)
        _Introduction(c, (prompt) {
          if (input.text.trim().isNotEmpty || !c.writable || c.file != null) {
            return;
          }
          MkHaptics.selection();
          c.draft = prompt;
          _changed();
          _sendWithDisclosure(context, c);
        }),
      for (final (i, m) in messages.indexed)
        _Bubble(
          c,
          m,
          key: ValueKey(m['id'] ?? m['client_id']),
          grouped: i > 0 && groupChatMessages(messages[i - 1], m),
          continues:
              i + 1 < messages.length &&
              groupChatMessages(m, messages[i + 1]) &&
              m['status'] == 'completed',
          animate: i == messages.length - 1 && !c.paging,
        ),
      if (proposals) _Proposals(c),
    ];
    final empty = messages.isEmpty;
    return Material(
      color: colors.surface,
      child: MkContentFrame(
        maxWidth: AppLayout.splitView,
        child: Column(
          children: [
            Expanded(
              child: MkChatFeed(
                scroll: scroll,
                enabled: !empty,
                key: ValueKey(c.id),
                child: MkRefreshIndicator(
                  onRefresh: () async {
                    await Future.wait([c.w.refresh(), c.refresh()]);
                  },
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: ListView.separated(
                      key: ValueKey(c.id),
                      controller: scroll,
                      reverse: !empty,
                      shrinkWrap: true,
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(12),
                      itemCount: children.length,
                      separatorBuilder: (_, _) => const SizedBox.shrink(),
                      itemBuilder: (_, i) =>
                          children[empty ? i : children.length - i - 1],
                    ),
                  ),
                ),
              ),
            ),
            if (c.pending != null || c.sending)
              ChatTyping(
                c.my
                    ? '${c.name} ပြန်လည်ဖြေကြားနေပါတယ်...'
                    : '${c.name} is preparing a reply...',
                mark: const _WyneMark(size: 22),
              ),
            if (c.error != null ||
                !c.entitled ||
                c.config.isNotEmpty && !c.ready)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: [
                    Expanded(
                      child: MkLabel(
                        c.error ??
                            (!c.entitled
                                ? (c.my
                                      ? 'ဝိုင်းဝိုင်းကို သက်တမ်းရှိသော အခမဲ့အစမ်းသုံးကာလ သို့မဟုတ် ဝန်ဆောင်မှုအစီအစဉ်ဖြင့်သာ အသုံးပြုနိုင်ပါတယ်။'
                                      : c.owner
                                      ? 'Wyne Wyne is available with an active free trial or valid subscription.'
                                      : 'Your current plan does not include assistant access.')
                                : 'AI assistant is not available yet. Please contact platform support.'),
                        maxLines: 4,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: colors.error),
                      ),
                    ),
                    if (!c.entitled && c.owner && c.w.allowed('/billing'))
                      TextButton(
                        onPressed: () => context.go('/billing'),
                        child: const MkLabel('Billing'),
                      ),
                    IconButton(
                      tooltip: context.tr('Refresh chat'),
                      onPressed: c.busy ? null : c.refresh,
                      icon: const MkIcon(MkIcons.refresh),
                    ),
                  ],
                ),
              ),
            MkChatComposer(
              input: input,
              hint: c.my ? '${c.name}ကို မေးပါ' : 'Ask ${c.name}',
              limit: c.limit,
              enabled: c.ready && !c.busy,
              sendLabel: context.tr('Send AI message'),
              leading: IconButton(
                tooltip: context.tr('Attach image or product CSV'),
                icon: const MkNavigationIcon(MkNavGlyph.attach, size: 22),
                onPressed: c.writable ? c.attach : null,
                style: IconButton.styleFrom(shape: const CircleBorder()),
              ),
              send:
                  c.writable &&
                      !c.paging &&
                      (input.text.trim().isNotEmpty || c.file != null)
                  ? () => _sendWithDisclosure(context, c)
                  : null,
              onChanged: (v) => setState(() => c.draft = v),
              maxLines:
                  MediaQuery.sizeOf(context).height -
                          MediaQuery.viewInsetsOf(context).bottom <
                      420
                  ? 2
                  : 5,
              preview: c.file != null && !c.sending
                  ? Padding(
                      padding: const EdgeInsets.only(left: 12, right: 6),
                      child: Row(
                        children: [
                          if (c.file!.field == 'image')
                            Image.memory(
                              c.file!.bytes,
                              width: 44,
                              height: 44,
                              cacheWidth: 100,
                              errorBuilder: (_, _, _) =>
                                  const MkIcon(MkIcons.imageBroken),
                            )
                          else
                            const MkIcon(MkIcons.table),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              c.file!.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          MkDismissButton(
                            label: 'Remove attachment',
                            onPressed: c.busy ? null : c.removeFile,
                          ),
                        ],
                      ),
                    )
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}
