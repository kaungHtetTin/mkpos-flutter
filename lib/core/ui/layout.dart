import 'controls.dart' show MkKeyboardScope;
import 'mk_icons.dart';
import 'icon_style.dart';
import '../l10n/mk_locale.dart';

import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import 'progress.dart';
import 'navigation_icon.dart';

const mkBrandName = 'MKPOS';
const mkAppName = '$mkBrandName Plus';

class MkBrand extends StatelessWidget {
  const MkBrand({super.key});
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Image.asset(
        'assets/branding/mktransparenticon.png',
        width: 36,
        height: 36,
        excludeFromSemantics: true,
      ),
      const SizedBox(width: MkSpace.sm),
      Expanded(
        child: Text(
          mkAppName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.titleLarge,
        ),
      ),
    ],
  );
}

class MkPageScaffold extends StatelessWidget {
  final String title;
  final Widget body;
  final bool showBrand;
  final List<Widget> actions;
  final Widget? bottomBar;
  const MkPageScaffold({
    super.key,
    required this.title,
    required this.body,
    this.showBrand = false,
    this.actions = const [],
    this.bottomBar,
  });
  @override
  Widget build(BuildContext context) {
    final inset = MkAppBarStyle.inset(MediaQuery.sizeOf(context).width);
    final canBack = Navigator.of(context).canPop();
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        toolbarHeight: MkAppBarStyle.height(context),
        leadingWidth: inset + MkAppBarStyle.target,
        titleSpacing: canBack ? MkAppBarStyle.titleGap : inset,
        actionsPadding: EdgeInsets.only(right: inset),
        leading: canBack
            ? Padding(
                padding: EdgeInsets.only(left: inset),
                child: IconButton(
                  tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                  style: MkAppBarStyle.icon(Theme.of(context).colorScheme),
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const MkNavigationIcon(MkNavGlyph.back),
                ),
              )
            : null,
        title: showBrand
            ? const MkBrand()
            : MkLabel(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: actions,
      ),
      body: SafeArea(child: body),
      bottomNavigationBar: bottomBar,
    );
  }
}

/// Bound task content independently of the surrounding scroll viewport.
/// Keep the same subtree when the viewport, keyboard or sidebar changes.
class MkContentFrame extends StatelessWidget {
  const MkContentFrame({
    super.key,
    required this.child,
    this.maxWidth = AppLayout.maxContent,
  });
  final double maxWidth;
  final Widget child;
  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    heightFactor: 1,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: child,
    ),
  );
}

/// Static pages own one scroll surface. Dynamic lists use native builders.
class MkPageBody extends StatefulWidget {
  final Widget child;
  final double maxWidth;
  final PageStorageKey<String>? scrollKey;
  final Future<void> Function()? onRefresh;
  final Future<void> Function()? refreshApp;
  const MkPageBody({
    super.key,
    required this.child,
    this.maxWidth = AppLayout.maxContent,
    this.scrollKey,
    this.onRefresh,
    this.refreshApp,
  });
  @override
  State<MkPageBody> createState() => _MkPageBodyState();
}

class _MkPageBodyState extends State<MkPageBody> {
  Future<void>? _refresh;
  Future<void> _reload() => _refresh ??= Future.wait<void>([
    if (widget.refreshApp != null) Future.sync(widget.refreshApp!),
    if (widget.onRefresh != null) Future.sync(widget.onRefresh!),
  ]).then<void>((_) {}).whenComplete(() => _refresh = null);
  @override
  Widget build(BuildContext context) {
    final scroll = SingleChildScrollView(
      key: widget.scrollKey,
      physics: const AlwaysScrollableScrollPhysics(),
      child: MkContentFrame(
        maxWidth: widget.maxWidth,
        child: Padding(padding: MkSpace.pagePadding, child: widget.child),
      ),
    );
    return widget.onRefresh == null && widget.refreshApp == null
        ? scroll
        : MkRefreshIndicator(onRefresh: _reload, child: scroll);
  }
}

class MkPageHeading extends StatelessWidget {
  final String title;
  final String? subtitle;
  final String? eyebrow;
  final Widget? action;
  const MkPageHeading({
    super.key,
    required this.title,
    this.subtitle,
    this.eyebrow,
    this.action,
  });
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (eyebrow != null) ...[
          MkLabel(
            eyebrow!,
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.primary,
            ),
          ),
          const SizedBox(height: MkSpace.sm),
        ],
        Semantics(
          header: true,
          child: MkLabel(title, style: theme.textTheme.headlineMedium),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: MkSpace.sm),
          MkLabel(
            subtitle!,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
        if (action != null) ...[const SizedBox(height: MkSpace.md), action!],
      ],
    );
  }
}

class MkPanel extends StatelessWidget {
  final String? title;
  final String? subtitle;
  final Widget child;
  final EdgeInsetsGeometry? padding;
  const MkPanel({
    super.key,
    this.title,
    this.subtitle,
    required this.child,
    this.padding,
  });
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: padding ?? EdgeInsets.all(MkTokens.of(context).panelPadding),
      child: CardTheme(
        data: Theme.of(context).cardTheme.copyWith(
          elevation: 0,
          shape: MkSurfaceStyle.cardShape.copyWith(
            side: BorderSide(
              color: Theme.of(context).colorScheme.outlineVariant,
              width: .5,
            ),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (title != null) ...[
              Semantics(
                header: true,
                child: MkLabel(
                  title!,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: MkSpace.labelGap),
                MkLabel(
                  subtitle!,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
              SizedBox(height: MkTokens.of(context).itemGap),
            ],
            child,
          ],
        ),
      ),
    ),
  );
}

class MkStack extends StatelessWidget {
  final List<Widget> children;
  final double? gap;
  const MkStack({super.key, required this.children, this.gap});
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (var i = 0; i < children.length; i++) ...[
        if (i > 0) SizedBox(height: gap ?? MkTokens.of(context).itemGap),
        children[i],
      ],
    ],
  );
}

class MkResponsiveColumns extends StatelessWidget {
  final Widget primary;
  final Widget secondary;
  final double breakpoint;
  const MkResponsiveColumns({
    super.key,
    required this.primary,
    required this.secondary,
    this.breakpoint = AppLayout.wide,
  });

  const MkResponsiveColumns.inPanel({
    super.key,
    required this.primary,
    required this.secondary,
  }) : breakpoint =
           AppLayout.workspace - 2 * (MkSpace.pageEdge + MkSpace.cardInset + 1);

  const MkResponsiveColumns.form({
    super.key,
    required this.primary,
    required this.secondary,
  }) : breakpoint = AppLayout.workspace - 2 * MkSpace.pageEdge;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      // Preserve form focus and validation state when the sections reflow.
      final scale = (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(
        1.0,
        1.6,
      );
      final width = box.maxWidth >= breakpoint * scale
          ? (box.maxWidth - MkSpace.md) / 2
          : box.maxWidth;
      return Wrap(
        spacing: MkSpace.md,
        runSpacing: MkSpace.md,
        children: [
          SizedBox(width: width, child: primary),
          SizedBox(width: width, child: secondary),
        ],
      );
    },
  );
}

class MkAdaptiveGrid extends StatelessWidget {
  final List<Widget> children;
  final double minItemWidth;
  const MkAdaptiveGrid({
    super.key,
    required this.children,
    this.minItemWidth = 240,
  });
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final gap = MkTokens.of(context).itemGap;
      final available =
          ((box.maxWidth + gap) /
                  (minItemWidth *
                          (MediaQuery.textScalerOf(context).scale(14) / 14)
                              .clamp(1.0, 1.6) +
                      gap))
              .floor()
              .clamp(1, 4);
      final count = children.isNotEmpty && children.length < available
          ? children.length
          : available;
      final width = (box.maxWidth - gap * (count - 1)) / count;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final child in children) SizedBox(width: width, child: child),
        ],
      );
    },
  );
}

/// Keep server-submitting forms on full pages, with these shared safe actions.
class MkFormActions extends StatelessWidget {
  final Widget primary;
  final Widget? secondary;
  final bool primaryFirst;
  final bool keepInline;
  const MkFormActions({
    super.key,
    required this.primary,
    this.secondary,
    this.primaryFirst = false,
    this.keepInline = false,
  });
  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.surface,
    child: DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: MkActionStyle.footerPadding,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: MkActionStyle.footerWidth,
              ),
              child: LayoutBuilder(
                builder: (context, box) {
                  final other = secondary;
                  if (other == null) {
                    return SizedBox(width: double.infinity, child: primary);
                  }
                  if (!keepInline && box.maxWidth < 280) {
                    return MkStack(gap: MkSpace.sm, children: [primary, other]);
                  }
                  final enlarged =
                      MediaQuery.textScalerOf(context).scale(13) >
                      (primaryFirst ? 17 : 20);
                  final row = Row(
                    crossAxisAlignment: enlarged
                        ? CrossAxisAlignment.stretch
                        : CrossAxisAlignment.center,
                    children: [
                      Expanded(child: primaryFirst ? primary : other),
                      const SizedBox(width: MkSpace.md),
                      Expanded(child: primaryFirst ? other : primary),
                    ],
                  );
                  // Normal actions retain their 42px painted surface and padded
                  // 48px target. Stretching the outer target enlarged the surface.
                  return enlarged ? IntrinsicHeight(child: row) : row;
                },
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Zero-based progress indicator. Only completed steps can be reopened.
class MkFormSteps extends StatelessWidget {
  final int step;
  final List<String> labels;
  final ValueChanged<int>? onStep;
  const MkFormSteps({
    super.key,
    required this.step,
    required this.labels,
    this.onStep,
  });
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), colors = theme.colorScheme;
    if (MkKeyboardScope.shown(context) &&
        MediaQuery.sizeOf(context).height < 480) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: MkSpace.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: Semantics(
                selected: i == step,
                button: true,
                child: InkWell(
                  onTap: i < step && onStep != null ? () => onStep!(i) : null,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minHeight: AppLayout.touchTarget,
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: i == 0
                                  ? const SizedBox()
                                  : Divider(
                                      color: i <= step
                                          ? colors.primary
                                          : colors.outlineVariant,
                                    ),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: MkSpace.xs,
                              ),
                              child: AnimatedContainer(
                                duration: MkIconStyle.duration(context),
                                curve: Curves.easeOutCubic,
                                width: 28,
                                height: 28,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: i <= step
                                      ? colors.primary
                                      : colors.surface,
                                  border: Border.all(
                                    color: i <= step
                                        ? colors.primary
                                        : colors.outline,
                                  ),
                                ),
                                child: i < step
                                    ? MkIcon(
                                        MkIcons.check,
                                        color: colors.onPrimary,
                                        size: 16,
                                      )
                                    : Text(
                                        '${i + 1}',
                                        textScaler: TextScaler.noScaling,
                                        style: theme.textTheme.labelMedium
                                            ?.copyWith(
                                              color: i <= step
                                                  ? colors.onPrimary
                                                  : colors.onSurfaceVariant,
                                            ),
                                      ),
                              ),
                            ),
                            Expanded(
                              child: i == labels.length - 1
                                  ? const SizedBox()
                                  : Divider(
                                      color: i < step
                                          ? colors.primary
                                          : colors.outlineVariant,
                                    ),
                            ),
                          ],
                        ),
                        const SizedBox(height: MkSpace.labelGap),
                        MkLabel(
                          labels[i],
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall?.copyWith(
                            height: 1.3,
                            color: i == step
                                ? colors.primary
                                : colors.onSurfaceVariant,
                            fontWeight: i == step
                                ? FontWeight.w600
                                : FontWeight.w400,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Underlined tabs for switching between retained lists.
class MkSectionTabs extends StatelessWidget {
  const MkSectionTabs({
    super.key,
    required this.labels,
    required this.initialIndex,
    required this.onTap,
    this.padding = const EdgeInsets.symmetric(horizontal: MkSpace.pageEdge),
    this.labelPadding,
  });
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? labelPadding;
  final List<String> labels;
  final int initialIndex;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final wide = AppLayout.isWorkspace(context);
    return Padding(
      padding: padding,
      child: DefaultTabController(
        key: ValueKey(labels.length),
        length: labels.length,
        initialIndex: initialIndex,
        child: TabBar(
          onTap: onTap,
          isScrollable: wide,
          tabAlignment: wide ? TabAlignment.start : TabAlignment.fill,
          labelPadding: wide
              ? const EdgeInsets.symmetric(horizontal: MkSpace.xl)
              : labelPadding,
          indicatorSize: TabBarIndicatorSize.tab,
          indicator: UnderlineTabIndicator(
            borderSide: BorderSide(
              color: Theme.of(context).colorScheme.primary,
              width: 2.5,
            ),
            borderRadius: BorderRadius.circular(MkRadius.small),
          ),
          labelColor: Theme.of(context).colorScheme.primary,
          unselectedLabelColor: Theme.of(context).colorScheme.onSurfaceVariant,
          labelStyle: Theme.of(context).textTheme.labelLarge,
          unselectedLabelStyle: Theme.of(context).textTheme.labelLarge
              ?.copyWith(fontWeight: FontWeight.w500),
          dividerHeight: .75,
          tabs: [for (final label in labels) Tab(text: context.tr(label))],
        ),
      ),
    );
  }
}

/// A single primary figure or identity per section. Ink keeps tap feedback
/// visible over the solid accent, including on the storefront shortcut.
class MkHighlightPanel extends StatelessWidget {
  final Widget child;
  const MkHighlightPanel({super.key, required this.child});

  @override
  Widget build(BuildContext context) => Card(
    shape: MkSurfaceStyle.cardShape,
    clipBehavior: Clip.antiAlias,
    child: Ink(
      color: Theme.of(context).brightness == Brightness.dark
          ? MkSurfaceStyle.darkHero
          : MkSurfaceStyle.hero,
      child: DefaultTextStyle.merge(
        style: const TextStyle(color: Colors.white),
        child: child,
      ),
    ),
  );
}

/// Grouped dashboard sections retain their order and intrinsic heights.
class MkSectionGrid extends StatelessWidget {
  const MkSectionGrid({super.key, required this.children, this.minWidth = 300});
  final List<Widget> children;
  final double minWidth;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      const gap = MkSpace.sectionGap;
      final large = AppLayout.isWorkspace(context);
      final min =
          minWidth *
          (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(1.0, 1.6);
      final available = large
          ? ((box.maxWidth + gap) / (min + gap)).floor().clamp(1, 3)
          : 1;
      // Four panels read more naturally as two pairs than as three plus one.
      final count = children.length == 4 && available == 3
          ? 2
          : available.clamp(1, children.isEmpty ? 1 : children.length);
      final width = (box.maxWidth - gap * (count - 1)) / count;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final section in children)
            SizedBox(width: width, child: section),
        ],
      );
    },
  );
}

/// A stable right pane lets focused inputs survive a rail appearing on resize.
class MkSectionPane extends StatelessWidget {
  const MkSectionPane({
    super.key,
    required this.sections,
    required this.icons,
    required this.selected,
    required this.choose,
    required this.child,
  });
  final Map<String, String> sections;
  final Map<String, IconData> icons;
  final String selected;
  final ValueChanged<String> choose;
  final Widget child;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final visible = box.maxWidth >= 740 && sections.isNotEmpty;
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: visible ? (box.maxWidth * .23).clamp(196.0, 272.0) : 0,
            child: visible
                ? Material(
                    color: Theme.of(context).colorScheme.surface,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border(
                          right: BorderSide(
                            color: Theme.of(context).colorScheme.outlineVariant,
                          ),
                        ),
                      ),
                      child: ListView(
                        primary: false,
                        padding: const EdgeInsets.all(MkSpace.sm),
                        children: [
                          for (final e in sections.entries)
                            Padding(
                              padding: const EdgeInsets.only(
                                bottom: MkSpace.xs,
                              ),
                              child: ListTile(
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(
                                    MkRadius.control,
                                  ),
                                ),
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: MkSpace.md,
                                ),
                                minLeadingWidth: 20,
                                horizontalTitleGap: MkSpace.sm,
                                leading: MkIcon(icons[e.key]!, size: 20),
                                selected: e.key == selected,
                                selectedTileColor: MkSurfaceStyle.selectedFill(
                                  Theme.of(context).colorScheme,
                                ),
                                title: MkLabel(
                                  e.value,
                                  style: Theme.of(context).textTheme.labelLarge
                                      ?.copyWith(
                                        color: e.key == selected
                                            ? Theme.of(context)
                                                  .colorScheme
                                                  .primary
                                            : Theme.of(context)
                                                  .colorScheme
                                                  .onSurface,
                                        fontWeight: e.key == selected
                                            ? FontWeight.w700
                                            : FontWeight.w500,
                                      ),
                                ),
                                onTap: e.key == selected
                                    ? null
                                    : () => choose(e.key),
                              ),
                            ),
                        ],
                      ),
                    ),
                  )
                : null,
          ),
          Expanded(child: child),
        ],
      );
    },
  );
}

/// Shared column geometry for product editors. Each row remains a separate
/// list child so long purchases can still be built lazily.
class MkLineEditor extends StatelessWidget {
  const MkLineEditor({
    super.key,
    required this.first,
    required this.columns,
    required this.cells,
    required this.remove,
    required this.card,
    this.details,
  });
  final bool first;
  final List<(String, int)> columns;
  final List<Widget> Function() cells;
  final Widget remove;
  final Widget Function() card;
  final Widget? details;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final scale = (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(
        1.0,
        1.6,
      );
      if (box.maxWidth < 680 * scale) return card();
      final theme = Theme.of(context);
      Widget line(List<Widget> fields, Widget? action) => Row(
        children: [
          for (final (i, column) in columns.indexed)
            Expanded(
              flex: column.$2,
              child: Padding(
                padding: const EdgeInsets.only(left: MkSpace.sm),
                child: fields[i],
              ),
            ),
          SizedBox(width: AppLayout.touchTarget, child: action),
        ],
      );
      return Material(
        color: theme.colorScheme.surface,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (first)
              Semantics(
                header: true,
                child: Container(
                  color: theme.colorScheme.surfaceContainerHigh,
                  padding: const EdgeInsets.symmetric(vertical: MkSpace.md),
                  child: line([
                    for (final col in columns)
                      MkLabel(col.$1, style: theme.textTheme.labelMedium),
                  ], null),
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: MkSpace.sm),
              child: line(cells(), remove),
            ),
            if (details != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  MkSpace.sm,
                  0,
                  MkSpace.sm,
                  MkSpace.sm,
                ),
                child: details!,
              ),
            const Divider(height: 1),
          ],
        ),
      );
    },
  );
}
