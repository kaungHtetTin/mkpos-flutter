import 'mk_icons.dart';
import 'haptics.dart';
import 'icon_style.dart';
import '../l10n/mk_locale.dart';

import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import 'controls.dart';

/// Let the drawer leave the screen before the caller updates its list.
Future<T?> showMkFilterDrawer<T>(
  BuildContext context,
  RawDialogRoute<T> route,
) async {
  final result = await Navigator.of(context, rootNavigator: true).push(route);
  await route.completed;
  return result;
}

enum MkSheetLayout { content, menu, picker }

/// For confirmations, read-only detail and non-submitting choices only.
/// Create/edit/payment/settings submissions belong on full-page routes.
Future<T?> showMkSheet<T>(
  BuildContext context, {
  required String title,
  required Widget child,
  bool localizeTitle = true,
  String closeLabel = 'Close panel',
  MkSheetLayout layout = MkSheetLayout.content,
}) => showModalBottomSheet<T>(
  context: context,
  useRootNavigator: true,
  sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
      ? AnimationStyle.noAnimation
      : const AnimationStyle(
          duration: Duration(milliseconds: 220),
          reverseDuration: Duration(milliseconds: 180),
        ),
  showDragHandle: false,
  isScrollControlled: true,
  useSafeArea: true,
  constraints: BoxConstraints(
    maxWidth: switch (layout) {
      MkSheetLayout.menu => AppLayout.fieldWidth,
      MkSheetLayout.content => AppLayout.maxSheet,
      MkSheetLayout.picker => AppLayout.tablet,
    },
  ),
  builder: (context) {
    final picker = layout == MkSheetLayout.picker;
    final theme = Theme.of(context);
    final panel = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: MkSpace.sm),
          child: Container(
            width: 32,
            height: 3,
            decoration: BoxDecoration(
              color: theme.colorScheme.outline,
              borderRadius: BorderRadius.circular(MkRadius.pill),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(left: MkSpace.lg, right: MkSpace.sm),
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    localizeTitle ? context.tr(title) : title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              MkDismissButton(
                label: context.tr(closeLabel),
                onPressed: () => Navigator.maybePop(context),
              ),
            ],
          ),
        ),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: MkSpace.sm),
          child: Divider(height: 1),
        ),
        if (picker)
          Expanded(child: child)
        else
          Flexible(
            child: SingleChildScrollView(
              padding: layout == MkSheetLayout.menu
                  ? const EdgeInsets.fromLTRB(
                      MkSpace.sm,
                      0,
                      MkSpace.sm,
                      MkSpace.sm,
                    )
                  : MkSpace.pagePadding,
              child: child,
            ),
          ),
      ],
    );
    return SafeArea(
      top: false,
      child: AnimatedPadding(
        duration: MkIconStyle.duration(context),
        curve: Curves.easeOutCubic,
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: LayoutBuilder(
          builder: (context, box) {
            final minHeight = picker ? 320.0 : 160.0;
            if (box.maxHeight < minHeight) {
              return SingleChildScrollView(
                child: SizedBox(height: minHeight, child: panel),
              );
            }
            if (!picker) {
              return ConstrainedBox(
                constraints: BoxConstraints(maxHeight: box.maxHeight * .95),
                child: panel,
              );
            }
            return SizedBox(
              height: (box.maxHeight * .95).clamp(minHeight, 880.0),
              child: panel,
            );
          },
        ),
      ),
    );
  },
);

class MkSheetAction<T> extends StatelessWidget {
  const MkSheetAction({
    super.key,
    required this.value,
    required this.icon,
    required this.label,
    this.literal = false,
    this.destructive = false,
    this.selected,
    this.subtitle,
    this.enabled = true,
  });

  final T value;
  final IconData icon;
  final String label;
  final bool literal;
  final bool destructive;
  final bool? selected;
  final String? subtitle;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final action = Semantics(
      button: enabled,
      selected: selected,
      child: Ink(
        decoration: BoxDecoration(
          color: enabled && selected == true ? colors.primaryContainer : null,
          borderRadius: BorderRadius.circular(MkRadius.control),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(MkRadius.control),
          onTap: enabled ? () => Navigator.pop(context, value) : null,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AppLayout.touchTarget),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: MkSpace.sm,
                vertical: MkSpace.xs,
              ),
              child: Row(
                children: [
                  SizedBox.square(
                    dimension: 32,
                    child: Center(
                      child: MkIcon(
                        icon,
                        size: 21,
                        color: !enabled
                            ? theme.disabledColor
                            : destructive
                            ? colors.error
                            : selected == true
                            ? colors.primary
                            : MkIconStyle.neutral(colors),
                      ),
                    ),
                  ),
                  const SizedBox(width: MkSpace.md),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        MkLabel(
                          label,
                          literal: literal,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: selected == true
                                ? FontWeight.w600
                                : FontWeight.w500,
                            color: !enabled
                                ? theme.disabledColor
                                : destructive
                                ? colors.error
                                : selected == true
                                ? colors.onPrimaryContainer
                                : colors.onSurface,
                          ),
                        ),
                        if (subtitle != null)
                          MkLabel(subtitle!, style: theme.textTheme.bodySmall),
                      ],
                    ),
                  ),
                  if (selected == true && enabled)
                    MkIconPop(
                      child: MkIcon(
                        MkIcons.check,
                        size: 18,
                        color: colors.primary,
                      ),
                    )
                  else if (enabled && !destructive && selected == null)
                    MkIcon(
                      MkIcons.chevronRight,
                      size: 18,
                      color: colors.onSurfaceVariant,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (!destructive) return action;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Divider(height: 0, indent: MkSpace.sm, endIndent: MkSpace.sm),
        action,
      ],
    );
  }
}

/// Confirmations and draft decisions share one width and keyboard policy.
class MkDecisionDialog extends StatelessWidget {
  const MkDecisionDialog({
    super.key,
    required this.title,
    this.content,
    required this.actions,
  });
  final Widget title;
  final Widget? content;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final available =
        media.size.height - media.viewInsets.vertical - media.padding.vertical;
    final scrollActions = available < 360 || media.textScaler.scale(14) > 21;
    return AlertDialog(
      scrollable: true,
      constraints: const BoxConstraints(maxWidth: AppLayout.maxDialog),
      insetPadding: EdgeInsets.symmetric(
        horizontal: media.size.width < 360 ? MkSpace.md : MkSpace.xl,
        vertical: MkSpace.md,
      ),
      titlePadding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
      contentPadding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
      actionsPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      title: title,
      content: scrollActions
          ? Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (content != null) ...[
                  content!,
                  const SizedBox(height: MkSpace.md),
                ],
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: MkSpace.sm,
                  runSpacing: MkSpace.xs,
                  children: actions,
                ),
              ],
            )
          : content,
      actions: scrollActions ? null : actions,
    );
  }
}

Future<bool> showMkConfirmation(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Confirm',
  String cancelLabel = 'Cancel',
  bool danger = false,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => MkDecisionDialog(
        title: Row(
          children: [
            MkIcon(
              danger ? MkIcons.warning : MkIcons.info,
              color: danger
                  ? Theme.of(context).colorScheme.error
                  : Theme.of(context).colorScheme.primary,
              size: 21,
            ),
            const SizedBox(width: MkSpace.sm),
            Expanded(
              child: MkLabel(
                title,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ],
        ),
        content: MkLabel(
          message,
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
        actions: [
          MkButton(
            label: cancelLabel,
            variant: MkButtonVariant.ghost,
            onPressed: () => Navigator.pop(context, false),
          ),
          MkButton(
            label: confirmLabel,
            variant: danger ? MkButtonVariant.danger : MkButtonVariant.primary,
            onPressed: () {
              if (danger) MkHaptics.warning();
              Navigator.pop(context, true);
            },
          ),
        ],
      ),
    ) ??
    false;
