import 'package:flutter/widgets.dart';

/// Share the shell's Back state with each branch's actual ModalRoute.
/// Android predictive Back reads the innermost Navigator notification, so an
/// outer shell PopScope alone cannot advertise custom tab history correctly.
class WorkspaceBackScope extends InheritedWidget {
  final Widget title;
  final bool handlesBack;
  final VoidCallback onBack;
  const WorkspaceBackScope({
    super.key,
    required this.handlesBack,
    required this.title,
    required this.onBack,
    required super.child,
  });
  static WorkspaceBackScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<WorkspaceBackScope>();
  @override
  bool updateShouldNotify(WorkspaceBackScope oldWidget) =>
      title != oldWidget.title ||
      handlesBack != oldWidget.handlesBack ||
      onBack != oldWidget.onBack;
}

class WorkspaceBranchBackHandler extends StatelessWidget {
  final Widget child;
  const WorkspaceBranchBackHandler({super.key, required this.child});
  @override
  Widget build(BuildContext context) {
    final scope = WorkspaceBackScope.maybeOf(context);
    return PopScope(
      canPop: scope == null || !scope.handlesBack,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) scope?.onBack();
      },
      child: child,
    );
  }
}
