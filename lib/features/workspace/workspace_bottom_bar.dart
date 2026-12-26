import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/ui/mk_ui.dart';
import '../../core/theme/navigation_theme.dart';
import 'workspace_modules.dart';
import 'navigation_copy.dart';

class WorkspaceBottomBar extends StatelessWidget {
  final List<WorkspaceModule> modules;
  final String activeId;
  final List<String> tabs;
  final bool myanmar;
  final ValueChanged<WorkspaceModule> onNavigate;
  const WorkspaceBottomBar({
    super.key,
    required this.modules,
    this.tabs = WorkspaceModules.bottom,
    required this.activeId,
    required this.myanmar,
    required this.onNavigate,
  });
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context),
        colors = theme.colorScheme,
        t = NavigationCopy(myanmar);
    final visible = tabs
        .where((id) => modules.any((m) => m.id == id))
        .map(WorkspaceModules.byId)
        .toList();
    if (visible.isEmpty) return const SizedBox.shrink();
    return Material(
      color: colors.surface,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: colors.outlineVariant)),
        ),
        child: SafeArea(
          top: false,
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: MkNavigationStyle.contentWidth,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: LayoutBuilder(
                  builder: (context, box) {
                    final width = box.maxWidth / visible.length;
                    final duration = MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 180);
                    final inactive = Color.lerp(
                      colors.onSurfaceVariant,
                      colors.onSurface,
                      .16,
                    )!;
                    // Measure with the same inherited letter spacing and font as the rendered labels.
                    final labelStyle = DefaultTextStyle.of(context).style
                        .merge(MkNavigationStyle.bottomLabel);
                    TextStyle itemStyle(String id) => labelStyle.copyWith(
                      fontWeight: activeId == id
                          ? FontWeight.w600
                          : FontWeight.w500,
                      color: activeId == id ? colors.primary : inactive,
                    );
                    var textHeight = 0.0;
                    for (final module in visible) {
                      final painter = TextPainter(
                        text: TextSpan(
                          text: t.tab(module.id, module.label),
                          style: itemStyle(module.id),
                        ),
                        textScaler: MediaQuery.textScalerOf(context),
                        textDirection: Directionality.of(context),
                      )..layout(maxWidth: math.max(1, width - 8));
                      textHeight = math.max(textHeight, painter.height);
                      painter.dispose();
                    }
                    final height = math.max(
                      MkNavigationStyle.bottomHeight,
                      4 + 30 + 1 + textHeight + 5,
                    );
                    return SizedBox(
                      height: height,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final module in visible)
                            Expanded(
                              child: Semantics(
                                button: true,
                                selected: activeId == module.id,
                                label: t.module(module.id, module.label),
                                excludeSemantics: true,
                                onTap: () => onNavigate(module),
                                child: InkWell(
                                  key: ValueKey('bottom-${module.id}'),
                                  onTap: () => onNavigate(module),
                                  borderRadius: BorderRadius.circular(
                                    MkRadius.control,
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      4,
                                      4,
                                      4,
                                      5,
                                    ),
                                    child: Column(
                                      children: [
                                        AnimatedContainer(
                                          duration: duration,
                                          curve: Curves.easeOutCubic,
                                          width: activeId == module.id
                                              ? 48
                                              : 36,
                                          height: 30,
                                          alignment: Alignment.center,
                                          decoration: BoxDecoration(
                                            color: activeId == module.id
                                                ? colors.primaryContainer
                                                : colors.primaryContainer
                                                      .withValues(alpha: 0),
                                            borderRadius: BorderRadius.circular(
                                              MkRadius.pill,
                                            ),
                                          ),
                                          child: AnimatedSwitcher(
                                            transitionBuilder: _transition,
                                            duration: duration,
                                            child:
                                                !WorkspaceModules.bottom
                                                    .contains(module.id)
                                                ? MkIcon(
                                                    MkIcons.named[module
                                                            .icon] ??
                                                        MkIcons.squaresFour,
                                                    key: ValueKey(
                                                      activeId == module.id,
                                                    ),
                                                    size: 23,
                                                    color: activeId == module.id
                                                        ? colors.primary
                                                        : inactive,
                                                  )
                                                : MkNavigationIcon(
                                                    MkNavGlyph.destination(
                                                      module.id,
                                                    ),
                                                    key: ValueKey(
                                                      activeId == module.id,
                                                    ),
                                                    selected:
                                                        activeId == module.id,
                                                    color: activeId == module.id
                                                        ? colors.primary
                                                        : inactive,
                                                  ),
                                          ),
                                        ),
                                        const SizedBox(height: 1),
                                        Text(
                                          t.tab(module.id, module.label),
                                          textAlign: TextAlign.center,
                                          style: itemStyle(module.id),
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
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Widget _transition(Widget child, Animation<double> animation) => FadeTransition(
  opacity: animation,
  child: ScaleTransition(
    scale: Tween<double>(begin: .88, end: 1).animate(animation),
    child: child,
  ),
);
