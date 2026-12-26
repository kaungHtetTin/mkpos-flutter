import 'package:material_ui/material_ui.dart';

import 'mk_icons.dart';

/// Keep the icon separate from its tap target and inherit button contrast.
class MkIcon extends Icon {
  const MkIcon(
    super.icon, {
    super.key,
    super.size,
    super.color,
    super.semanticLabel,
    super.textDirection,
    super.shadows,
  });
}

abstract final class MkIconStyle {
  static Duration duration(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context)
      ? Duration.zero
      : const Duration(milliseconds: 160);

  static Widget actionPress(
    BuildContext context,
    Set<WidgetState> states,
    Widget? child,
  ) => AnimatedScale(
    scale: states.contains(WidgetState.pressed) ? .975 : 1,
    duration: duration(context),
    curve: Curves.easeOutCubic,
    child: child,
  );

  static Widget press(
    BuildContext context,
    Set<WidgetState> states,
    Widget? child,
  ) => AnimatedScale(
    scale: states.contains(WidgetState.pressed) ? .94 : 1,
    duration: duration(context),
    curve: Curves.easeOutCubic,
    child: child,
  );

  static Color neutral(ColorScheme colors) =>
      colors.brightness == Brightness.dark
      ? const Color(0xffcbd5e1)
      : const Color(0xff475569);

  static Color tone(ColorScheme colors, IconData icon) {
    final dark = colors.brightness == Brightness.dark;
    return switch (icon) {
      MkIcons.checkCircle ||
      MkIcons.check ||
      MkIcons.shieldCheck ||
      MkIcons.payment =>
        dark ? const Color(0xff6ee7b7) : const Color(0xff059669),
      MkIcons.warning ||
      MkIcons.clock ||
      MkIcons.star => dark ? const Color(0xfffbbf24) : const Color(0xffb45309),
      MkIcons.delete || MkIcons.error => colors.error,
      _ => colors.primary,
    };
  }
}

/// Soft plate for feature and settings rows. Navigation stays unboxed.
class MkIconTile extends StatelessWidget {
  const MkIconTile(this.icon, {super.key});
  static const extent = 36.0;
  static const gap = 10.0;
  final IconData icon;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final ink = MkIconStyle.tone(colors, icon);
    return Container(
      width: extent,
      height: extent,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: ink.withValues(
          alpha: colors.brightness == Brightness.dark ? .14 : .075,
        ),
        borderRadius: BorderRadius.circular(10),
      ),
      child: MkIcon(icon, size: 21, color: ink),
    );
  }
}

class MkDisclosureIcon extends StatelessWidget {
  const MkDisclosureIcon(this.expanded, {super.key, this.sideways = false});
  final bool expanded, sideways;
  @override
  Widget build(BuildContext context) => AnimatedRotation(
    turns: expanded ? (sideways ? .25 : .5) : 0,
    duration: MkIconStyle.duration(context),
    curve: Curves.easeOutCubic,
    child: MkIcon(sideways ? MkIcons.chevronRight : MkIcons.expand, size: 20),
  );
}

/// Animate only an icon entering a selected or successful state.
class MkIconPop extends StatelessWidget {
  const MkIconPop({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: .72, end: 1),
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutBack,
      builder: (_, scale, icon) => Transform.scale(scale: scale, child: icon),
      child: child,
    );
  }
}

/// Change emphasis without keeping the previous control tappable or visible
/// to accessibility services. The child always owns its final layout bounds.
class MkReveal extends StatelessWidget {
  const MkReveal({
    super.key,
    required this.child,
    this.value,
    this.alignment = Alignment.center,
  });
  final Widget child;
  final Object? value;
  final Alignment alignment;
  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return AnimatedSwitcher(
      duration: MkIconStyle.duration(context),
      switchInCurve: Curves.easeOutCubic,
      layoutBuilder: (current, _) => current ?? const SizedBox.shrink(),
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation.drive(Tween(begin: .5, end: 1.0)),
        child: ScaleTransition(
          scale: animation.drive(Tween(begin: .92, end: 1.0)),
          alignment: alignment,
          child: child,
        ),
      ),
      child: KeyedSubtree(key: ValueKey(value), child: child),
    );
  }
}
