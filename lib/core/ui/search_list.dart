import 'package:flutter/rendering.dart' show FloatingHeaderSnapConfiguration;
import 'package:material_ui/material_ui.dart';

import 'mk_ui.dart';

const _shortcutDistance = 1.5;

/// The active list owns its input, debounce and filter callbacks. The shell
/// provides the single toolbar slot, analogous to React's AppBarSearch.
typedef MkToolbarEntry = ({Object owner, String path, Widget tools});

class MkToolbarSlot extends ValueNotifier<MkToolbarEntry?> {
  MkToolbarSlot() : super(null);
  void release(Object owner) {
    if (hasListeners && value?.owner == owner) value = null;
  }
}

class MkToolbarScope extends InheritedWidget {
  const MkToolbarScope({
    super.key,
    required this.path,
    required this.search,
    required this.action,
    required super.child,
  });
  final String? path;
  final MkToolbarSlot search, action;
  @override
  bool updateShouldNotify(MkToolbarScope oldWidget) =>
      oldWidget.path != path ||
      oldWidget.search != search ||
      oldWidget.action != action;
}

/// Publish after layout, never during the parent build. Nested routes, sheets
/// and inactive branches must not replace the current page's controls.
class MkToolbarItem extends StatefulWidget {
  const MkToolbarItem({
    super.key,
    required this.child,
    this.action = false,
    this.sliver = false,
  });
  final Widget child;
  final bool action, sliver;
  @override
  State<MkToolbarItem> createState() => _ToolbarItemState();
}

class _ToolbarItemState extends State<MkToolbarItem> {
  MkToolbarSlot? slot;
  String? path;
  bool queued = false;
  @override
  Widget build(BuildContext context) {
    final host = context.dependOnInheritedWidgetOfExactType<MkToolbarScope>();
    // A dropdown temporarily becomes the current route. Keep the existing
    // toolbar mounted until the page, branch or active tab actually changes.
    final current = ModalRoute.isCurrentOf(context) == true;
    final retained = slot?.value?.owner == this && path == host?.path;
    path =
        host?.path != null &&
            (current || retained) &&
            TickerMode.valuesOf(context).enabled
        ? host!.path
        : null;
    final next = path == null
        ? null
        : widget.action
        ? host!.action
        : host!.search;
    if (slot != next) {
      final previous = slot;
      slot = next;
      if (previous != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (slot != previous) previous.release(this);
        });
      }
    }
    if (next == null) {
      return widget.sliver ? _LocalSearch(child: widget.child) : widget.child;
    }
    if (!queued) {
      queued = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        queued = false;
        if (!mounted || slot == null || path == null) return;
        slot!.value = (owner: this, path: path!, tools: widget.child);
      });
    }
    return widget.sliver
        ? const SliverToBoxAdapter(child: SizedBox.shrink())
        : const SizedBox.shrink();
  }

  @override
  void dispose() {
    final previous = slot;
    if (previous != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        previous.release(this);
      });
    }
    super.dispose();
  }
}

/// Only the search controls return on reverse scroll. Summaries and counts
/// stay in document order and never cover the results.
class MkFloatingSearch extends StatelessWidget {
  const MkFloatingSearch({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      MkToolbarItem(sliver: true, child: child);
}

class _LocalSearch extends StatelessWidget {
  const _LocalSearch({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final bar = Material(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: MkSpace.pageEdge,
          vertical: 6,
        ),
        child: child,
      ),
    );
    // The catalogue can grow a second row of history and active filter chips.
    if (child is CatalogSearch) {
      return SliverFloatingHeader(
        animationStyle: AnimationStyle(
          duration: mkDuration(context),
          reverseDuration: mkDuration(context),
          curve: Curves.easeOutCubic,
        ),
        child: bar,
      );
    }
    // Fixed-height controls can snap without measuring a child during a
    // ballistic scroll when a new page of results changes the viewport.
    return SliverPersistentHeader(
      floating: true,
      delegate: _SearchDelegate(
        bar,
        Scrollable.of(context).position.context.vsync,
        mkDuration(context),
      ),
    );
  }
}

class _SearchDelegate extends SliverPersistentHeaderDelegate {
  _SearchDelegate(this.bar, this.vsync, this.duration);
  final Duration duration;
  final Widget bar;
  @override
  final TickerProvider vsync;
  @override
  double get minExtent => AppLayout.touchTarget + 12;
  @override
  double get maxExtent => minExtent;
  @override
  FloatingHeaderSnapConfiguration get snapConfiguration =>
      FloatingHeaderSnapConfiguration(
        duration: duration,
        curve: Curves.easeOutCubic,
      );
  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) => ExcludeFocus(
    // Returning from a detail route must not refocus an offscreen field
    // and automatically scroll the list back to its search bar.
    excluding: shrinkOffset >= maxExtent,
    child: bar,
  );
  @override
  bool shouldRebuild(_SearchDelegate oldDelegate) =>
      oldDelegate.bar != bar || oldDelegate.vsync != vsync;
}

class MkSearchList extends ListView {
  MkSearchList({
    super.key,
    super.controller,
    super.padding,
    super.physics,
    required super.children,
    required this.search,
    this.beforeSearch,
    this.pinned,
    this.afterSearch,
    this.localShortcut = false,
  });

  MkSearchList.builder({
    super.primary,
    super.key,
    super.controller,
    super.padding,
    super.physics,
    required super.itemCount,
    required super.itemBuilder,
    required this.search,
    this.beforeSearch,
    this.pinned,
    this.afterSearch,
    this.localShortcut = false,
  }) : super.builder();

  MkSearchList.separated({
    super.key,
    super.controller,
    super.padding,
    super.physics,
    required super.itemCount,
    required super.itemBuilder,
    required super.separatorBuilder,
    required this.search,
    this.beforeSearch,
    this.pinned,
    this.afterSearch,
    this.localShortcut = false,
  }) : super.separated();

  final Widget? search;
  final Widget? beforeSearch;
  final Widget? pinned;
  final Widget? afterSearch;
  // Sheets and embedded lists don't use the workspace's scroll action.
  final bool localShortcut;

  @override
  List<Widget> buildSlivers(BuildContext context) => [
    if (beforeSearch != null)
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            MkSpace.pageEdge,
            12,
            MkSpace.pageEdge,
            6,
          ),
          child: beforeSearch,
        ),
      ),
    if (pinned != null)
      PinnedHeaderSliver(
        child: Material(
          color: Theme.of(context).scaffoldBackgroundColor,
          child: pinned,
        ),
      ),
    if (search != null) MkFloatingSearch(child: search!),
    if (afterSearch != null)
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            MkSpace.pageEdge,
            4,
            MkSpace.pageEdge,
            10,
          ),
          child: afterSearch,
        ),
      ),
    ...super.buildSlivers(context),
    // Keep the last result and retry action clear of the floating button.
    // Short lists should not gain a blank, scrollable tail.
    SliverLayoutBuilder(
      builder: (context, constraints) {
        final inset = padding?.resolve(Directionality.of(context)).bottom ?? 0;
        final long =
            constraints.precedingScrollExtent >
            constraints.viewportMainAxisExtent * (1 + _shortcutDistance);
        return SliverToBoxAdapter(
          child: SizedBox(height: long && inset < 72 ? 72 - inset : 0),
        );
      },
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final list = super.build(context);
    return localShortcut ? _LocalShortcut(child: list) : list;
  }
}

bool showScrollTop(ScrollPosition? p) =>
    p != null &&
    p.hasPixels &&
    p.hasContentDimensions &&
    p.extentBefore > p.viewportDimension * _shortcutDistance;

void scrollToStart(BuildContext context, ScrollableState? scroll) {
  if (scroll == null || !scroll.mounted) return;
  final p = scroll.position;
  if (!p.hasPixels || !p.hasContentDimensions) return;
  if (MediaQuery.disableAnimationsOf(context)) {
    p.jumpTo(p.minScrollExtent);
  } else {
    p.animateTo(
      p.minScrollExtent,
      duration: const Duration(milliseconds: 290),
      curve: Curves.easeOutCubic,
    );
  }
}

class MkScrollTopButton extends StatelessWidget {
  const MkScrollTopButton({super.key, required this.onPressed});
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => MkMotion(
    enter: true,
    child: Material(
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      color: Theme.of(context).colorScheme.surface,
      elevation: 2,
      child: IconButton(
        style: IconButton.styleFrom(shape: const CircleBorder()),
        tooltip: context.tr('Scroll to top'),
        onPressed: onPressed,
        icon: const MkIcon(MkIcons.arrowUp, size: 20),
      ),
    ),
  );
}

class _LocalShortcut extends StatefulWidget {
  const _LocalShortcut({required this.child});
  final Widget child;
  @override
  State<_LocalShortcut> createState() => _LocalShortcutState();
}

class _LocalShortcutState extends State<_LocalShortcut> {
  ScrollableState? scroll;
  bool visible = false;
  bool pending = false;

  bool track(Notification notice) {
    if (notice is! ScrollEndNotification &&
        notice is! ScrollMetricsNotification) {
      return false;
    }
    if (notice is ViewportNotificationMixin && notice.depth != 0) return false;
    final origin = notice is ScrollMetricsNotification
        ? notice.context
        : (notice as ScrollEndNotification).context;
    if (origin == null) return false;
    scroll = Scrollable.maybeOf(origin, axis: Axis.vertical);
    if (!pending) {
      pending = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        pending = false;
        if (!mounted) return;
        final next = scroll?.mounted == true && showScrollTop(scroll!.position);
        if (next != visible) setState(() => visible = next);
      });
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      NotificationListener<Notification>(
        onNotification: track,
        child: widget.child,
      ),
      if (visible && MediaQuery.viewInsetsOf(context).bottom == 0)
        Positioned(
          left: 0,
          right: 0,
          bottom: 12,
          child: Center(
            child: MkScrollTopButton(
              onPressed: () => scrollToStart(context, scroll),
            ),
          ),
        ),
    ],
  );
}
