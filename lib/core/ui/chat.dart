import 'dart:typed_data';

import 'package:flutter/semantics.dart' show SemanticsService;
import 'package:flutter/services.dart'
    show Clipboard, ClipboardData, LengthLimitingTextInputFormatter;
import 'package:material_ui/material_ui.dart';

import 'mk_ui.dart';

Duration _motion(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context)
    ? Duration.zero
    : const Duration(milliseconds: 180);

Future<void> copyChatText(BuildContext context, String text) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) {
    SemanticsService.sendAnnouncement(
      View.of(context),
      context.tr('Copied'),
      Directionality.of(context),
    );
  }
}

Future<void> chatActions(
  BuildContext context,
  String text, {
  VoidCallback? report,
}) async {
  if (text.isEmpty && report == null) return;
  MkHaptics.selection();
  final choice = await showMkSheet<String>(
    context,
    title: 'Message actions',
    layout: MkSheetLayout.menu,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (text.isNotEmpty)
          const MkSheetAction(
            value: 'copy',
            icon: MkIcons.copy,
            label: 'Copy message',
          ),
        if (report != null)
          const MkSheetAction(
            value: 'report',
            icon: MkIcons.flag,
            label: 'Report content',
            destructive: true,
          ),
      ],
    ),
  );
  if (!context.mounted) return;
  if (choice == 'copy') await copyChatText(context, text);
  if (choice == 'report') report?.call();
}

class MkChatComposer extends StatelessWidget {
  const MkChatComposer({
    super.key,
    required this.input,
    required this.hint,
    required this.onChanged,
    required this.leading,
    required this.sendLabel,
    required this.send,
    required this.limit,
    this.enabled = true,
    this.busy = false,
    this.maxLines = 5,
    this.trailing,
    this.preview,
  });
  final TextEditingController input;
  final String hint, sendLabel;
  final ValueChanged<String> onChanged;
  final Widget leading;
  final Widget? trailing, preview;
  final VoidCallback? send;
  final bool enabled, busy;
  final int limit, maxLines;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surface,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
        child: AnimatedSize(
          duration: _motion(context),
          curve: Curves.easeOutCubic,
          alignment: Alignment.bottomCenter,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (preview != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: preview,
                ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Color.alphaBlend(
                          colors.onSurface.withValues(alpha: .05),
                          colors.surface,
                        ),
                        borderRadius: BorderRadius.circular(
                          AppLayout.isWorkspace(context)
                              ? MkRadius.surface
                              : 24,
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          leading,
                          Expanded(
                            child: TextField(
                              controller: input,
                              enabled: enabled,
                              minLines: 1,
                              maxLines: maxLines,
                              keyboardType: TextInputType.multiline,
                              textCapitalization: TextCapitalization.sentences,
                              inputFormatters: [
                                LengthLimitingTextInputFormatter(limit),
                              ],
                              style: const TextStyle(fontSize: 14, height: 1.5),
                              decoration: InputDecoration(
                                hintText: hint,
                                hintMaxLines: 1,
                                hintStyle: TextStyle(
                                  fontSize: 14,
                                  color: colors.onSurfaceVariant,
                                ),
                                isDense: true,
                                filled: false,
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                disabledBorder: InputBorder.none,
                                contentPadding: EdgeInsets.fromLTRB(
                                  0,
                                  13.5,
                                  trailing == null ? 12 : 0,
                                  13.5,
                                ),
                              ),
                              onChanged: onChanged,
                            ),
                          ),
                          ?trailing,
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Material(
                    shape: const CircleBorder(),
                    clipBehavior: Clip.antiAlias,
                    color: Colors.transparent,
                    child: IconButton.filled(
                      tooltip: sendLabel,
                      style: IconButton.styleFrom(
                        shape: const CircleBorder(),
                        backgroundColor: colors.primary,
                        foregroundColor: colors.onPrimary,
                        disabledBackgroundColor: colors.surfaceContainerHighest,
                        disabledForegroundColor: colors.onSurfaceVariant
                            .withValues(alpha: .55),
                      ),
                      icon: busy
                          ? const MkSpinner(size: 18)
                          : const MkNavigationIcon(MkNavGlyph.send, size: 21),
                      onPressed: send == null
                          ? null
                          : () {
                              MkHaptics.selection();
                              send!();
                            },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class MkChatFeed extends StatefulWidget {
  const MkChatFeed({
    super.key,
    required this.scroll,
    required this.child,
    this.enabled = true,
  });
  final ScrollController scroll;
  final Widget child;
  final bool enabled;
  @override
  State<MkChatFeed> createState() => _ChatFeedState();
}

class _ChatFeedState extends State<MkChatFeed> {
  bool show = false;
  bool update(ScrollNotification n) {
    if (n.depth == 0 && n.metrics.axis == Axis.vertical) {
      final visible = n.metrics.extentBefore > 160;
      if (visible != show) setState(() => show = visible);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      NotificationListener<ScrollNotification>(
        onNotification: update,
        child: widget.child,
      ),
      if (widget.enabled && show)
        Positioned(
          right: 14,
          bottom: 8,
          child: Material(
            color: Theme.of(context).colorScheme.surface,
            elevation: 2,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: IconButton(
              tooltip: context.tr('Jump to latest'),
              style: IconButton.styleFrom(shape: const CircleBorder()),
              onPressed: () {
                if (!widget.scroll.hasClients) return;
                if (MediaQuery.disableAnimationsOf(context)) {
                  widget.scroll.jumpTo(0);
                } else {
                  widget.scroll.animateTo(
                    0,
                    duration: _motion(context),
                    curve: Curves.easeOutCubic,
                  );
                }
              },
              icon: const MkNavigationIcon(MkNavGlyph.jumpDown, size: 20),
            ),
          ),
        ),
    ],
  );
}

class MkChatBubble extends StatelessWidget {
  const MkChatBubble({
    super.key,
    required this.mine,
    required this.child,
    this.grouped = false,
    this.continues = false,
    this.animate = false,
  });
  final bool mine, grouped, continues, animate;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final large = Radius.circular(
      AppLayout.isWorkspace(context) ? MkRadius.card : 18,
    );
    const small = Radius.circular(MkRadius.small);
    final surface = mine
        ? colors.primary
        : Color.alphaBlend(
            colors.onSurface.withValues(alpha: .055),
            colors.surface,
          );
    final foreground = mine ? colors.onPrimary : colors.onSurface;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Padding(
        padding: EdgeInsets.only(top: grouped ? 3 : 12),
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: animate ? 0 : 1, end: 1),
          duration: _motion(context),
          builder: (_, v, body) => Transform.translate(
            offset: Offset(0, (1 - v) * 6),
            child: Opacity(opacity: .65 + v * .35, child: body),
          ),
          child: Container(
            constraints: BoxConstraints(
              maxWidth: (MediaQuery.sizeOf(context).width * .83).clamp(
                0.0,
                AppLayout.maxForm,
              ),
            ),
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.only(
                topLeft: !mine && grouped ? small : large,
                topRight: mine && grouped ? small : large,
                bottomLeft: mine ? large : small,
                bottomRight: mine ? small : large,
              ),
            ),
            padding: EdgeInsets.fromLTRB(13, 9, 13, continues ? 9 : 7),
            child: DefaultTextStyle.merge(
              style: TextStyle(fontSize: 14, height: 1.5, color: foreground),
              child: IconTheme.merge(
                data: IconThemeData(color: foreground),
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

bool groupChatMessages(Map first, Map second) {
  final a = DateTime.tryParse('${first['created_at']}')?.toLocal();
  final b = DateTime.tryParse('${second['created_at']}')?.toLocal();
  return a != null &&
      b != null &&
      DateUtils.isSameDay(a, b) &&
      b.difference(a).abs() < const Duration(minutes: 5) &&
      first['sender'] == second['sender'] &&
      first['role'] == second['role'] &&
      first['is_ai'] == second['is_ai'];
}

class ChatPhoto extends StatelessWidget {
  const ChatPhoto(this.bytes, {super.key, required this.label});
  final Uint8List bytes;
  final String label;
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(
      AppLayout.isWorkspace(context) ? MkRadius.control : 14,
    ),
    child: GestureDetector(
      onTap: () => showDialog<void>(
        context: context,
        builder: (ctx) => Dialog.fullscreen(
          backgroundColor: Colors.black,
          child: SafeArea(
            child: Stack(
              children: [
                Positioned.fill(
                  child: InteractiveViewer(
                    maxScale: 5,
                    child: Image.memory(
                      bytes,
                      semanticLabel: label,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) =>
                          const Center(child: MkLabel('Image unavailable')),
                    ),
                  ),
                ),
                Positioned(
                  right: 8,
                  top: 8,
                  child: IconButton.filled(
                    tooltip: context.tr('Close image'),
                    style: IconButton.styleFrom(shape: const CircleBorder()),
                    icon: const MkIcon(MkIcons.close),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 220),
        child: Image.memory(
          bytes,
          semanticLabel: label,
          cacheWidth: 640,
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) => const MkLabel('Image unavailable'),
        ),
      ),
    ),
  );
}

class ChatTyping extends StatefulWidget {
  const ChatTyping(this.label, {super.key, this.mark});
  final String label;
  final Widget? mark;
  @override
  State<ChatTyping> createState() => _ChatTypingState();
}

class _ChatTypingState extends State<ChatTyping>
    with SingleTickerProviderStateMixin {
  late final pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1050),
  );
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      pulse.stop();
    } else if (!pulse.isAnimating) {
      pulse.repeat();
    }
  }

  @override
  void dispose() {
    pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
    child: Row(
      children: [
        AnimatedBuilder(
          animation: pulse,
          builder: (_, child) {
            double wave(double offset) =>
                1 - ((pulse.value - offset).abs() * 3).clamp(0, 1);
            if (child != null) {
              return Transform.scale(scale: .86 + .14 * wave(.5), child: child);
            }
            return Row(
              children: [
                for (final t in [.25, .5, .75])
                  Padding(
                    padding: const EdgeInsets.all(2),
                    child: Opacity(
                      opacity: .35 + .65 * wave(t),
                      child: CircleAvatar(
                        radius: 3,
                        backgroundColor: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ),
              ],
            );
          },
          child: widget.mark,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            widget.label,
            style: MkTypography.caption.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    ),
  );
}
