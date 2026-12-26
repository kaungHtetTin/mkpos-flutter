import 'package:material_ui/material_ui.dart';

import 'mk_ui.dart';

void offerUndo(BuildContext context, String message, VoidCallback undo) {
  final route = ModalRoute.of(context);
  showMkFeedback(
    ScaffoldMessenger.of(context),
    message,
    tone: MkTone.info,
    undo: () {
      // The removed row is intentionally unmounted. The source route owns Undo.
      if (route?.isCurrent == true) undo();
    },
  );
}

class CatalogSearch extends StatefulWidget {
  const CatalogSearch({
    super.key,
    required this.row,
    required this.recent,
    required this.controller,
    required this.choose,
    required this.filters,
    required this.clear,
  });
  final Widget row;
  final List<String> recent;
  final TextEditingController controller;
  final ValueChanged<String> choose;
  final List<(String, VoidCallback)> filters;
  final VoidCallback clear;
  @override
  State<CatalogSearch> createState() => _CatalogSearchState();
}

class _CatalogSearchState extends State<CatalogSearch> {
  bool focused = false;
  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Focus(
        canRequestFocus: false,
        onFocusChange: (v) {
          if (mounted) setState(() => focused = v);
        },
        child: widget.row,
      ),
      ValueListenableBuilder(
        valueListenable: widget.controller,
        builder: (context, value, _) {
          final history =
              focused && value.text.isEmpty && widget.recent.isNotEmpty;
          if (!history && widget.filters.isEmpty) {
            return const SizedBox.shrink();
          }
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                if (history) ...[
                  const MkIcon(MkIcons.history, size: 18),
                  for (final q in [...widget.recent])
                    TextButton(
                      onPressed: () {
                        widget.controller.text = q;
                        FocusScope.of(context).unfocus();
                        widget.choose(q);
                      },
                      child: Text(q),
                    ),
                ] else ...[
                  for (final item in widget.filters)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: InputChip(
                        label: Text(item.$1),
                        onDeleted: item.$2,
                        onPressed: item.$2,
                        deleteIcon: const MkIcon(MkIcons.close, size: 16),
                      ),
                    ),
                  if (widget.filters.length > 1)
                    TextButton(
                      onPressed: widget.clear,
                      child: const MkLabel('Clear'),
                    ),
                ],
              ],
            ),
          );
        },
      ),
    ],
  );
}

/// Only open the existing action sheet. No gesture commits a mutation.
class RecordActions extends StatefulWidget {
  const RecordActions({
    super.key,
    required this.child,
    required this.open,
    this.tap,
  });
  final Widget child;
  final VoidCallback? open, tap;
  @override
  State<RecordActions> createState() => _RecordActionsState();
}

class _RecordActionsState extends State<RecordActions> {
  double _distance = 0;
  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.translucent,
    onTap: widget.tap,
    onLongPress: widget.open,
    onHorizontalDragStart: widget.open == null ? null : (_) => _distance = 0,
    onHorizontalDragUpdate: widget.open == null
        ? null
        : (d) => _distance += d.delta.dx,
    onHorizontalDragEnd: widget.open == null
        ? null
        : (d) {
            if (_distance < -64 || (d.primaryVelocity ?? 0) < -300) {
              widget.open!();
            }
          },
    child: widget.child,
  );
}
