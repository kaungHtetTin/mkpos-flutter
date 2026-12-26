import 'motion.dart';
import 'mk_icons.dart';
import 'icon_style.dart';
import '../l10n/mk_locale.dart';

import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import 'controls.dart';
import 'progress.dart';

const mkUndoDuration = Duration(seconds: 3);

void showMkSnackBar(
  BuildContext context,
  String message, {
  MkTone tone = MkTone.info,
}) {
  showMkFeedback(ScaffoldMessenger.of(context), message, tone: tone);
}

void showMkFeedback(
  ScaffoldMessengerState messenger,
  String message, {
  required MkTone tone,
  VoidCallback? undo,
}) {
  final context = messenger.context;
  // Docked navigation no longer supplies the bottom bar's snackbar clearance.
  final media = MediaQuery.maybeOf(context);
  final docked =
      media != null &&
      media.size.width - media.padding.horizontal >= AppLayout.workspace;
  final footer = docked
      ? AppLayout.touchTarget + MkActionStyle.footerPadding.vertical
      : 0.0;
  final colors = MkTokens.of(context).tone(context, tone);
  final icon = switch (tone) {
    MkTone.success => MkIcons.checkCircle,
    MkTone.danger => MkIcons.error,
    MkTone.warning => MkIcons.warning,
    _ => MkIcons.info,
  };
  final motion = MkIconStyle.duration(context);
  messenger
    ..removeCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        // Flutter keeps action snackbars open unless persistence is disabled.
        duration: undo == null ? const Duration(seconds: 4) : mkUndoDuration,
        persist: false,
        behavior: SnackBarBehavior.floating,
        backgroundColor: colors.background,
        elevation: 2,
        margin: EdgeInsets.fromLTRB(14, 4, 14, 10 + footer),
        padding: const EdgeInsets.only(left: 14, right: 2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        showCloseIcon: undo == null,
        action: undo == null
            ? null
            : SnackBarAction(
                label: context.tr('Undo'),
                textColor: colors.foreground,
                onPressed: undo,
              ),
        closeIconColor: colors.foreground,
        content: Row(
          children: [
            if (tone == MkTone.success)
              _SuccessMark(colors.foreground, 21)
            else
              MkIconPop(
                child: MkIcon(icon, size: 21, color: colors.foreground),
              ),
            const SizedBox(width: 10),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: MkLabel(
                  message,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: colors.foreground,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      snackBarAnimationStyle: AnimationStyle(
        duration: motion,
        reverseDuration: motion,
      ),
    );
}

class _SuccessMark extends StatelessWidget {
  const _SuccessMark(this.color, this.size);
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return MkDrawnCheck(color: color, size: size, circle: true);
  }
}

class MkBadge extends StatelessWidget {
  final String label;
  final MkTone tone;
  final bool literal;
  final IconData? icon;
  const MkBadge(
    this.label, {
    super.key,
    this.tone = MkTone.neutral,
    this.icon,
    this.literal = false,
  });
  @override
  Widget build(BuildContext context) {
    final colors = MkTokens.of(context).tone(context, tone);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: MkSpace.sm,
        vertical: MkSpace.xs,
      ),
      decoration: BoxDecoration(
        color: colors.background,
        borderRadius: BorderRadius.circular(MkRadius.small),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            MkIcon(
              icon,
              size: icon == MkIcons.dot ? 7 : 14,
              color: colors.foreground,
            ),
            const SizedBox(width: MkSpace.xs),
          ],
          Flexible(
            child: MkLabel(
              label,
              literal: literal,
              style: Theme.of(context).textTheme.labelSmall
                  ?.copyWith(color: colors.foreground),
            ),
          ),
        ],
      ),
    );
  }
}

class MkNotice extends StatelessWidget {
  final String message;
  final MkTone tone;
  final VoidCallback? onDismiss;
  final String dismissLabel;
  const MkNotice({
    super.key,
    required this.message,
    this.tone = MkTone.info,
    this.onDismiss,
    this.dismissLabel = 'Dismiss message',
  });
  @override
  Widget build(BuildContext context) {
    final colors = MkTokens.of(context).tone(context, tone);
    final icon = switch (tone) {
      MkTone.success => MkIcons.checkCircle,
      MkTone.warning => MkIcons.warning,
      MkTone.danger => MkIcons.error,
      _ => MkIcons.info,
    };
    return Semantics(
      liveRegion: true,
      container: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.background,
          borderRadius: BorderRadius.circular(MkRadius.control),
        ),
        child: Padding(
          padding: const EdgeInsets.all(MkSpace.md),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: MkSpace.xs),
                child: tone == MkTone.success
                    ? _SuccessMark(colors.foreground, 20)
                    : MkIcon(icon, color: colors.foreground, size: 20),
              ),
              const SizedBox(width: MkSpace.sm),
              Expanded(
                child: MkLabel(
                  message,
                  style: Theme.of(context).textTheme.bodyMedium
                      ?.copyWith(color: colors.foreground),
                ),
              ),
              if (onDismiss != null)
                MkDismissButton(label: dismissLabel, onPressed: onDismiss),
            ],
          ),
        ),
      ),
    );
  }
}

/// One borderless placeholder for pages, lists, and pickers.
/// Keep this inside the scrollable so refresh and large text remain usable.
class MkEmptyState extends StatelessWidget {
  final String title, message;
  final IconData icon;
  final Widget? action;
  final bool _failed;
  const MkEmptyState({
    super.key,
    required this.title,
    required this.message,
    this.icon = MkIcons.tray,
    this.action,
  }) : _failed = false;
  MkEmptyState.filtered({
    super.key,
    required this.title,
    required this.icon,
    required VoidCallback onClear,
    this.message = 'Try a different search or clear your filters.',
    String clearLabel = 'Clear search and filters',
  }) : _failed = false,
       action = MkButton(
         label: clearLabel,
         onPressed: onClear,
         variant: MkButtonVariant.secondary,
       );

  MkEmptyState.failure({
    super.key,
    this.title = 'Unable to load results',
    required this.message,
    required VoidCallback onRetry,
    String retryLabel = 'Retry',
  }) : _failed = true,
       icon = MkIcons.cloudSlash,
       action = MkButton(
         label: retryLabel,
         onPressed: onRetry,
         variant: MkButtonVariant.secondary,
       );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tone = MkTokens.of(context)
        .tone(context, _failed ? MkTone.danger : MkTone.primary);
    return MkMotion(
      enter: true,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: MkSpace.lg,
              vertical: MkSpace.xl,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ExcludeSemantics(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: tone.background,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(MkSpace.md),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          if (MkIcons.shades[icon] case final shade?)
                            MkIcon(
                              shade,
                              size: 44,
                              color: tone.foreground.withValues(alpha: .22),
                            ),
                          MkIcon(icon, size: 44, color: tone.foreground),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: MkSpace.md),
                MkLabel(
                  title,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleSmall,
                ),
                const SizedBox(height: MkSpace.xs),
                MkLabel(
                  message,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                if (action != null) ...[
                  const SizedBox(height: MkSpace.md),
                  action!,
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

enum MkListStatus { loading, more, failed, exhausted }

/// Presentation only: features own bounded pagination, deduplication and races.
class MkListFooter extends StatelessWidget {
  final MkListStatus status;
  final VoidCallback? onLoadMore;
  final String? error;
  final String loadLabel;
  final String retryLabel;
  final String endLabel;
  final String loadingLabel;
  const MkListFooter({
    super.key,
    required this.status,
    this.onLoadMore,
    this.error,
    this.loadLabel = 'Load more',
    this.retryLabel = 'Retry',
    this.endLabel = 'You’re all caught up',
    this.loadingLabel = 'Loading more…',
  });
  @override
  Widget build(BuildContext context) => switch (status) {
    MkListStatus.loading => MkLoadingMore(label: loadingLabel),
    MkListStatus.more => MkButton(
      label: loadLabel,
      onPressed: onLoadMore,
      variant: MkButtonVariant.secondary,
    ),
    MkListStatus.failed => Column(
      children: [
        MkNotice(
          message: error ?? 'Unable to load more results.',
          tone: MkTone.danger,
        ),
        const SizedBox(height: MkSpace.sm),
        MkButton(
          label: retryLabel,
          onPressed: onLoadMore,
          variant: MkButtonVariant.secondary,
        ),
      ],
    ),
    MkListStatus.exhausted => Padding(
      padding: const EdgeInsets.all(MkSpace.md),
      child: MkLabel(
        endLabel,
        textAlign: TextAlign.center,
        style: MkTypography.caption.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    ),
  };
}
