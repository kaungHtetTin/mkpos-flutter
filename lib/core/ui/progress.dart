import 'package:material_ui/material_ui.dart';

import '../l10n/mk_locale.dart';
import '../theme/design_tokens.dart';

/// Shared track for initial requests and refresh. Pagination uses a spinner.
/// The label is announced without adding another row to the list.
class MkLoadingState extends StatelessWidget {
  final String label;
  const MkLoadingState({super.key, this.label = 'Loading…'});

  @override
  Widget build(BuildContext context) {
    if (_PullScope.active(context)) return const SizedBox.shrink();
    final colors = Theme.of(context).colorScheme;
    return Align(
      alignment: Alignment.topCenter,
      heightFactor: 1,
      child: Semantics(
        liveRegion: true,
        label: context.tr(label),
        excludeSemantics: true,
        child: LinearProgressIndicator(
          minHeight: 3,
          borderRadius: BorderRadius.circular(MkRadius.pill),
          color: colors.primary,
          backgroundColor: colors.primaryContainer,
          value: MediaQuery.disableAnimationsOf(context) ? .6 : null,
        ),
      ),
    );
  }
}

/// Keep Flutter's gesture handling, but paint the bar over the viewport so
/// pulling to refresh never moves the retained rows or adds a second bar.
class MkRefreshIndicator extends StatefulWidget {
  final Future<void> Function() onRefresh;
  final Widget child;
  const MkRefreshIndicator({
    super.key,
    required this.onRefresh,
    required this.child,
  });

  @override
  State<MkRefreshIndicator> createState() => _MkRefreshIndicatorState();
}

class _MkRefreshIndicatorState extends State<MkRefreshIndicator> {
  bool active = false;

  void _status(RefreshIndicatorStatus? status) {
    final show =
        status == RefreshIndicatorStatus.drag ||
        status == RefreshIndicatorStatus.armed ||
        status == RefreshIndicatorStatus.snap ||
        status == RefreshIndicatorStatus.refresh;
    if (mounted && active != show) setState(() => active = show);
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.passthrough,
    children: [
      RefreshIndicator.noSpinner(
        onRefresh: widget.onRefresh,
        onStatusChange: _status,
        child: _PullScope(active, child: widget.child),
      ),
      if (active)
        const Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: IgnorePointer(child: MkLoadingState()),
        ),
    ],
  );
}

class _PullScope extends InheritedWidget {
  final bool refreshing;
  const _PullScope(this.refreshing, {required super.child});
  static bool active(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_PullScope>()?.refreshing ??
      false;
  @override
  bool updateShouldNotify(_PullScope oldWidget) =>
      refreshing != oldWidget.refreshing;
}

/// Existing rows stay visible while the next page is requested.
class MkLoadingMore extends StatelessWidget {
  final String label;
  const MkLoadingMore({super.key, this.label = 'Loading more\u2026'});

  @override
  Widget build(BuildContext context) {
    if (_PullScope.active(context)) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: MkSpace.md),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const MkSpinner(size: 16),
          const SizedBox(width: MkSpace.sm),
          Flexible(
            child: MkLabel(label, style: Theme.of(context).textTheme.bodySmall),
          ),
        ],
      ),
    );
  }
}

/// Surrounding button/status text supplies the accessible loading label.
class MkSpinner extends StatelessWidget {
  final double size;
  const MkSpinner({super.key, this.size = 20});
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox.square(
      dimension: size,
      child: CircularProgressIndicator(
        strokeWidth: 2,
        value: MediaQuery.disableAnimationsOf(context) ? .6 : null,
      ),
    ),
  );
}
