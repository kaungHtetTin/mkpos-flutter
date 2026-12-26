import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/ui/mk_ui.dart';
import 'workspace_back_scope.dart';

/// Keep the same location, page key, result and form-exit guard in either layout.
GoRoute editorRoute({
  required String path,
  required Widget Function(BuildContext, GoRouterState) builder,
}) => GoRoute(
  path: path,
  pageBuilder: (context, state) {
    final uri = state.uri.path;
    final cart = uri == '/sell/cart';
    final account = RegExp(r'^/(customers|suppliers)/[0-9]+$').hasMatch(uri);
    final modal =
        AppLayout.isWorkspace(context) &&
        (!cart || MediaQuery.sizeOf(context).width < AppLayout.rail);
    if (account) {
      return MaterialPage<dynamic>(
        key: state.pageKey,
        child: builder(context, state),
      );
    }
    // Size the frame for the actual task. Its body scrolls independently
    // so a keyboard or a change of orientation never hides the footer.
    final confirmation = RegExp(
      r'^/shop/orders/[^/]+/action/(accepted|completed|dispatched|reopen)$',
    ).hasMatch(uri);
    final delivery = uri.startsWith('/shop/delivery/');
    final compact =
        confirmation ||
        delivery ||
        uri.endsWith('/password') ||
        uri.startsWith('/shop/contacts/') ||
        uri.endsWith('/action/block') ||
        uri.startsWith('/settings/data/');
    final short =
        uri.endsWith('/stock') ||
        uri.startsWith('/shop/orders/') ||
        uri.startsWith('/shop/reviews/') ||
        uri.startsWith('/customers/') ||
        uri.startsWith('/suppliers/') ||
        uri.startsWith('/expenses/') ||
        uri.startsWith('/transactions/') ||
        uri.startsWith('/access/staff/') ||
        uri == '/sell/customer/new' ||
        uri == '/purchases/supplier/new';
    final large =
        !compact &&
        !short &&
        (uri.startsWith('/purchases/') ||
            uri.startsWith('/products/') ||
            uri.startsWith('/sales/') ||
            uri.startsWith('/access/roles/') ||
            uri.startsWith('/shop/promotions/') ||
            uri.startsWith('/shop/catalog/'));
    final scale = (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(
      1.0,
      1.6,
    );
    return CustomTransitionPage<dynamic>(
      key: state.pageKey,
      opaque: !modal,
      transitionDuration: modal
          ? Duration.zero
          : const Duration(milliseconds: 300),
      reverseTransitionDuration: modal
          ? Duration.zero
          : const Duration(milliseconds: 300),
      transitionsBuilder: (context, animation, secondary, child) {
        final route = ModalRoute.of(context);
        if (modal || route is! PageRoute<dynamic>) return child;
        return Theme.of(context).pageTransitionsTheme.buildTransitions<dynamic>(
          route,
          context,
          animation,
          secondary,
          child,
        );
      },
      child: _EditorSurface(
        modal: modal,
        width: confirmation || delivery
            ? AppLayout.fieldWidth
            : compact
            ? AppLayout.maxForm
            : large
            ? 1080
            : 760,
        height: confirmation || delivery
            ? (uri.endsWith('/accepted') ? 340 : 420) * scale
            : compact
            ? 480 * scale
            : short
            ? 560 * scale
            : 880,
        child: builder(context, state),
      ),
    );
  },
);

class _EditorSurface extends StatelessWidget {
  const _EditorSurface({
    required this.width,
    required this.height,
    required this.child,
    required this.modal,
  });
  final bool modal;
  final double width, height;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final close = WorkspaceBackScope.maybeOf(context)?.onBack;
    final media = MediaQuery.of(context);
    final framed = modal && media.size.height - media.viewInsets.bottom >= 480;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (modal)
          ModalBarrier(
            color: colors.scrim.withValues(alpha: .38),
            dismissible: false,
          ),
        Padding(
          key: const ValueKey('workspace-editor'),
          padding: EdgeInsets.all(framed ? MkSpace.md : 0),
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: modal ? width : double.infinity,
                maxHeight: framed ? height : double.infinity,
              ),
              child: Material(
                color: modal
                    ? colors.surface
                    : Theme.of(context).scaffoldBackgroundColor,
                borderRadius: BorderRadius.circular(
                  framed ? MkRadius.modal : 0,
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (framed)
                      Padding(
                        padding: const EdgeInsets.only(left: MkSpace.lg),
                        child: Row(
                          children: [
                            Expanded(
                              child: DefaultTextStyle.merge(
                                style: Theme.of(context).textTheme.titleMedium,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                child:
                                    WorkspaceBackScope.maybeOf(context)
                                        ?.title ??
                                    const SizedBox.shrink(),
                              ),
                            ),
                            MkDismissButton(label: 'Close', onPressed: close),
                          ],
                        ),
                      ),
                    if (framed) const Divider(height: 1),
                    Expanded(child: child),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
