import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart' show OverflowBoxFit;
import 'package:material_ui/material_ui.dart';

import '../l10n/mk_locale.dart';
import '../theme/app_theme.dart';
import 'work_actions.dart';

/// A shared column definition for the header and each lazily built list row.
/// Widths are relative weights. Numeric columns align on their right edge.
class MkRecordTable {
  final List<(String, int)> columns;
  final Set<int> numeric;
  final bool actions;
  final double minWidth;
  final bool fitWidth;
  final bool actionFirst;
  const MkRecordTable(
    this.columns, {
    this.numeric = const {},
    this.actions = true,
    this.minWidth = 0,
    this.fitWidth = false,
    this.actionFirst = false,
  });

  Widget layout(Widget Function(bool table) buildList) => LayoutBuilder(
    builder: (context, box) {
      final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
      final table =
          AppLayout.isWorkspace(context) &&
          scale <= 1.5 &&
          box.maxWidth >= minWidth * scale.clamp(1.0, 1.5);
      if (fitWidth) return buildList(table);
      return _TableViewport(child: buildList(table));
    },
  );

  Widget header() => Builder(
    builder: (context) => Semantics(
      header: true,
      child: Material(
        color: Theme.of(context).colorScheme.surfaceContainerHigh,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(MkRadius.control),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: MkSpace.md),
          child: _line([
            for (final column in columns)
              MkLabel(
                column.$1,
                style: Theme.of(context).textTheme.labelMedium,
              ),
          ], null),
        ),
      ),
    ),
  );

  Widget row(
    BuildContext context, {
    required List<Widget> cells,
    Widget? action,
    VoidCallback? onTap,
    VoidCallback? onActions,
    bool selected = false,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: selected ? MkSurfaceStyle.selectedFill(colors) : colors.surface,
      child: RecordActions(
        open: onActions,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: AppLayout.touchTarget),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: colors.outlineVariant)),
            ),
            padding: const EdgeInsets.symmetric(vertical: MkSpace.sm),
            child: _line(cells, action),
          ),
        ),
      ),
    );
  }

  Widget _line(List<Widget> cells, Widget? action) {
    assert(cells.length == columns.length);
    return _TableLine(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: MkSpace.sm),
        child: Row(
          children: [
            if (actions && actionFirst)
              SizedBox(width: AppLayout.touchTarget, child: action),
            for (var i = 0; i < columns.length; i++)
              Expanded(
                flex: columns[i].$2,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: MkSpace.sm),
                  child: Align(
                    alignment: numeric.contains(i)
                        ? Alignment.centerRight
                        : Alignment.centerLeft,
                    child: numeric.contains(i)
                        ? DefaultTextStyle.merge(
                            textAlign: TextAlign.end,
                            style: const TextStyle(
                              fontFeatures: MkTypography.figures,
                            ),
                            child: cells[i],
                          )
                        : cells[i],
                  ),
                ),
              ),
            if (actions && !actionFirst)
              SizedBox(width: AppLayout.touchTarget, child: action),
          ],
        ),
      ),
    );
  }
}

// Share only the horizontal offset. The outer sliver keeps owning vertical
// scrolling, pagination and row creation. Headers and mounted rows move together.
class _TableViewport extends StatefulWidget {
  const _TableViewport({required this.child});
  final Widget child;

  @override
  State<_TableViewport> createState() => _TableViewportState();
}

class _TableViewportState extends State<_TableViewport> {
  final offset = ValueNotifier(0.0);
  @override
  void dispose() {
    offset.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _TableScope(offset: offset, child: widget.child);
}

class _TableScope extends InheritedWidget {
  const _TableScope({required this.offset, required super.child});
  final ValueNotifier<double> offset;
  @override
  bool updateShouldNotify(_TableScope oldWidget) => offset != oldWidget.offset;
}

class _TableLine extends StatelessWidget {
  const _TableLine({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final offset = context
        .dependOnInheritedWidgetOfExactType<_TableScope>()
        ?.offset;
    if (offset == null) return child;
    return LayoutBuilder(
      builder: (context, box) {
        final width =
            700.0 *
            (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(1.0, 1.5);
        if (box.maxWidth >= width) return child;
        final limit = width - box.maxWidth;
        void move(double delta) => offset.value =
            (offset.value.clamp(0.0, limit) + delta).clamp(0.0, limit);
        return Listener(
          onPointerSignal: (event) {
            if (event is PointerScrollEvent && event.scrollDelta.dx != 0) {
              move(event.scrollDelta.dx);
            }
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragUpdate: (d) => move(-d.delta.dx),
            child: ClipRect(
              child: ValueListenableBuilder<double>(
                valueListenable: offset,
                child: child,
                builder: (context, x, row) => OverflowBox(
                  alignment: Alignment.centerLeft,
                  fit: OverflowBoxFit.deferToChild,
                  minWidth: width,
                  maxWidth: width,
                  child: Transform.translate(
                    offset: Offset(-x.clamp(0.0, limit), 0),
                    child: row,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
