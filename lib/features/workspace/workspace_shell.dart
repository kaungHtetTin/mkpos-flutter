import '../shop/shop_section.dart';
import '../setup/setup_check.dart';
import 'subscription_banner.dart';

import 'package:flutter/services.dart';

import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/ui/mk_ui.dart';
import '../../core/ui/startup_screen.dart';
import '../../core/theme/navigation_theme.dart';
import 'workspace_controller.dart';
import 'assistant_orb.dart';
import 'assistant_shortcut.dart';
import 'workspace_modules.dart';
import 'workspace_drawer.dart';
import 'workspace_bottom_bar.dart';
import 'navigation_copy.dart';
import 'workspace_back_scope.dart';
import '../sell/sell_controller.dart';
import '../sell/sell_widgets.dart' show CartTarget;
import '../sell/sell_services.dart';
import '../sell/sell_copy.dart';
import '../sell/sale_models.dart';

class WorkspaceShell extends StatefulWidget {
  static void openShopChat(BuildContext context) => context
      .findAncestorStateOfType<_WorkspaceShellState>()!
      ._navigate(WorkspaceModules.chat);
  final WorkspaceController workspace;
  final StatefulNavigationShell navigation;
  final Widget chatIcon;
  final Widget? pageAction, pageTitle;
  final SellController sell;
  final SellServices services;
  final String path;
  const WorkspaceShell({
    super.key,
    required this.chatIcon,
    required this.workspace,
    required this.navigation,
    this.pageAction,
    this.pageTitle,
    required this.sell,
    required this.services,
    required this.path,
  });
  @override
  State<WorkspaceShell> createState() => _WorkspaceShellState();
}

class _WorkspaceShellState extends State<WorkspaceShell> {
  final _toolbar = MkToolbarSlot(), _toolbarAction = MkToolbarSlot();
  final _cartAnchor = GlobalKey();
  final _scaffold = GlobalKey<ScaffoldState>();
  final _content = GlobalKey();
  final _browsing = ValueNotifier(false);
  final _layoutRevision = ValueNotifier(0);
  final _top = ValueNotifier<String?>(null);
  final _positions = <String, ScrollableState>{};
  int _lastTap = 0;
  String? _lastTab;
  void _scrollToTop() => scrollToStart(context, _positions[widget.path]);

  // Tabbed lists and lists with pinned actions place their shortcut
  // inside the active tab or just above the action bar.
  bool get _canScrollToTop {
    final path = widget.path;
    if (path == '/assistant') return false;
    if (const {
      '/barcodes',
      '/transactions',
      '/access',
      '/shop/catalog',
      '/shop/promotions',
      '/shop/contacts',
      '/products/import',
    }.contains(path)) {
      return false;
    }
    return canFloatAssistant(path) ||
        const {
          '/shop/chat',
          '/shop/sales-ai/wallet',
          '/shop/sales-ai/telegram',
          '/sell/cart',
          '/settings/payments',
        }.contains(path) ||
        RegExp(r'^/products/\d+/stock$').hasMatch(path) ||
        path.startsWith('/shop/customers/');
  }

  void _updateTop() {
    final state = _positions[widget.path];
    final p = state != null && state.mounted ? state.position : null;
    final next = showScrollTop(p) ? widget.path : null;
    if (_top.value != next) _top.value = next;
  }

  bool _pendingScroll = false;
  bool _scheduled = false;

  // Scroll notifications can arrive during layout, including an automatic
  // scroll-to-visible. Only rebuild the orb once layout has finished.
  void _setScroll(bool moving) {
    _pendingScroll = moving;
    if (_scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (mounted) {
        _browsing.value = _pendingScroll;
        if (!_pendingScroll) _updateTop();
      }
    });
  }

  bool _trackScroll(Notification notice) {
    if (notice is ScrollMetricsNotification &&
        notice.depth == 0 &&
        notice.metrics.axis == Axis.vertical) {
      // Recheck the shortcut when an asynchronous list replaces its loader.
      if (!_pendingScroll) _layoutRevision.value++;
      // A refresh can shorten the list without another user scroll.
      if (!_pendingScroll && _positions[widget.path] != null) _setScroll(false);
    }
    if (notice is! ScrollNotification) return false;
    if (notice.metrics.axis == Axis.vertical) {
      if (notice.depth == 0 && notice.context != null && _canScrollToTop) {
        final state = Scrollable.maybeOf(notice.context!, axis: Axis.vertical);
        if (state != null) _positions[widget.path] = state;
      }
      if (notice is ScrollStartNotification) _setScroll(true);
      if (notice is ScrollEndNotification) _setScroll(false);
    }
    return false;
  }

  @override
  void dispose() {
    _toolbar.dispose();
    _toolbarAction.dispose();
    _top.dispose();
    _layoutRevision.dispose();
    _browsing.dispose();
    super.dispose();
  }

  late List<int> _history;
  int? _pendingIndex;
  String? _shortcutTarget;
  late int _currentIndex;
  bool _drawerOpen = false;
  int get _rootIndex {
    final root = WorkspaceModules.fromPath(widget.workspace.defaultPath);
    return WorkspaceModules.routes.indexOf(root!);
  }

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.navigation.currentIndex;
    _history = _rootIndex == _currentIndex
        ? [_currentIndex]
        : [_rootIndex, _currentIndex];
  }

  @override
  void didUpdateWidget(covariant WorkspaceShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.path != oldWidget.path) {
      _positions.removeWhere((_, s) => !s.mounted);
      _setScroll(false);
    }
    final index = widget.navigation.currentIndex;
    if (index != _currentIndex) {
      if (_pendingIndex == index) {
        _pendingIndex = null;
      } else if ((oldWidget.path.startsWith('/assistant') ||
              (oldWidget.path.startsWith('/shop/orders/') &&
                  widget.path.startsWith('/sales/'))) &&
          widget.workspace.allowed(oldWidget.path) &&
          widget.workspace.allowed(widget.path)) {
        // Keep the originating chat or order behind a cross-module shortcut.
        _shortcutTarget = widget.path;
        _history.add(index);
      } else if (index == _rootIndex) {
        _history = [index];
      } else {
        final existing = _history.lastIndexOf(index);
        if (existing >= 0) {
          _history = _history.sublist(0, existing + 1);
        } else {
          _history.add(index);
        }
      }
      _currentIndex = index;
    }
  }

  bool _openingTutorials = false;
  Future<void> _openTutorials() async {
    if (_openingTutorials) return;
    _openingTutorials = true;
    final auth = widget.workspace.auth;
    final url = auth.api.config.apiUrl.resolve('tutorials');
    try {
      if (await launchUrl(url, mode: LaunchMode.externalApplication)) return;
    } catch (_) {
      // Some platforms throw when no browser is installed.
    } finally {
      _openingTutorials = false;
    }
    if (mounted) {
      showMkSnackBar(
        context,
        auth.myanmar
            ? 'ဘရောက်ဇာတွင် သင်ခန်းစာများ ဖွင့်၍ မရပါ။'
            : 'Could not open Tutorials in your browser.',
        tone: MkTone.danger,
      );
    }
  }

  void _navigate(WorkspaceModule module, {bool shortcut = false}) async {
    if (module == WorkspaceModules.tutorials) {
      _scaffold.currentState?.closeDrawer();
      _openTutorials();
      return;
    }
    if (!widget.workspace.allowed(module.path)) return;
    _scaffold.currentState?.closeDrawer();
    _shortcutTarget = shortcut ? module.path : null;
    final index = WorkspaceModules.routes.indexOf(module);
    if (index == widget.navigation.currentIndex) {
      if (widget.path != module.path) {
        final path = widget.path;
        final check = widget.workspace.formExits[path];
        if (check != null &&
            (!await check() || !mounted || widget.path != path)) {
          return;
        }
        widget.navigation.goBranch(index, initialLocation: true);
      }
      return;
    }
    setState(() {
      _history = index == _rootIndex ? [index] : [..._history, index];
      _pendingIndex = index;
    });
    widget.navigation.goBranch(index, initialLocation: module.id == 'sell');
  }

  void _back() {
    if (_drawerOpen) {
      _scaffold.currentState?.closeDrawer();
      return;
    }
    _shortcutTarget = null;
    while (_history.length > 1) {
      _history.removeLast();
      final previous = _history.last;
      if (widget.workspace.allowed(WorkspaceModules.routes[previous].path)) {
        setState(() => _pendingIndex = previous);
        widget.navigation.goBranch(previous);
        return;
      }
    }
    if (widget.navigation.currentIndex != _rootIndex) {
      _navigate(WorkspaceModules.routes[_rootIndex]);
    }
  }

  void _sellBack() {
    if (widget.path == '/sell/checkout' && widget.sell.completed) {
      context.go('/sell');
      return;
    }
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(
        widget.path == '/sell/customer/new'
            ? '/sell/checkout'
            : widget.path == '/sell/checkout'
            ? '/sell/cart'
            : '/sell',
      );
    }
  }

  Future<void> _recordBack() async {
    final path = widget.path;
    final check = widget.workspace.formExits[path];
    if (check != null && (!await check() || !mounted || widget.path != path)) {
      return;
    }
    if (widget.path == _shortcutTarget &&
        _history.length > 1 &&
        const {
          'assistant',
          'shop',
        }.contains(WorkspaceModules.routes[_history[_history.length - 2]].id)) {
      _back();
      return;
    }
    if (widget.workspace.auth.offline && widget.path == '/settings/printer') {
      _back();
      return;
    }
    if (context.canPop()) {
      context.pop();
    } else if (widget.path.startsWith('/shop/chat/')) {
      context.go('/shop/chat');
    } else {
      context.go('/${widget.path.split('/')[1]}');
    }
  }

  void _handleBack() {
    if (!_drawerOpen &&
        ((widget.path.startsWith('/shop/') &&
                widget.path != WorkspaceModules.chat.path) ||
            widget.path.startsWith('/assistant/') ||
            widget.path.startsWith('/settings/') ||
            widget.path.startsWith('/access/') ||
            widget.path.startsWith('/billing/') ||
            widget.path.startsWith('/expenses/') ||
            widget.path.startsWith('/transactions/') ||
            widget.path.startsWith('/reports/') ||
            widget.path.startsWith('/customers/') ||
            widget.path.startsWith('/suppliers/') ||
            widget.path.startsWith('/products/') ||
            widget.path.startsWith('/sales/') ||
            widget.path.startsWith('/purchases/'))) {
      _recordBack();
      return;
    }

    if (!_drawerOpen &&
        const {
          '/sell/cart',
          '/sell/checkout',
          '/sell/customer/new',
        }.contains(widget.path)) {
      _sellBack();
    } else {
      _back();
    }
  }

  Size? _lastViewport;
  void _revealInputAfterResize(MediaQueryData media) {
    final viewport = Size(
      media.size.width,
      media.size.height - media.viewInsets.bottom,
    );
    if (_lastViewport == viewport) return;
    _lastViewport = viewport;
    if (media.viewInsets.bottom == 0) return;
    // A reflow can move a still-focused field below the pinned actions.
    // Wait until the new editor and scroll extents have been laid out.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || viewport != _lastViewport) return;
      final focus = FocusManager.instance.primaryFocus?.context;
      if (focus == null ||
          !focus.mounted ||
          ModalRoute.isCurrentOf(focus) != true) {
        return;
      }
      focus.visitAncestorElements((element) {
        if (element.widget is! TextField) return true;
        if (element.findAncestorWidgetOfExactType<MkSearchField>() == null) {
          Scrollable.ensureVisible(element, alignment: .4);
        }
        return false;
      });
    });
  }

  Widget _layout(
    Widget Function(BuildContext, bool, WorkspaceDrawer, double, SizedBox)
    buildPage,
  ) => LayoutBuilder(
    builder: (context, constraints) {
      final media = MediaQuery.of(context);
      _revealInputAfterResize(media);
      final available = constraints.maxWidth - media.padding.horizontal;
      final width = widget.path == '/sell'
          ? 0.0
          : MkNavigationStyle.sidebarWidth(
              available,
              collapsed: widget.workspace.preferences.sidebarCollapsed,
            );
      final rail = width == MkNavigationStyle.railWidth;
      final medium = available < AppLayout.desktop;
      final modal = width == 0 || medium;
      // Close the modal drawer through Scaffold so Back loses its local entry.
      if (!modal && _drawerOpen) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _drawerOpen) _scaffold.currentState?.closeDrawer();
        });
      }
      final pinned = width > 0 && (medium || !_drawerOpen);
      final left = pinned ? width + media.padding.left : 0.0;
      final current = WorkspaceModules.routes[widget.navigation.currentIndex];
      final drawer = WorkspaceDrawer(
        key: pinned && !rail ? const ValueKey('workspace-sidebar') : null,
        sidebarWidth: pinned && !rail ? width : null,
        workspace: widget.workspace,
        activeId: current.id == 'chat' ? 'shop' : current.id,
        onNavigate: _navigate,
        onClose: pinned && !rail
            ? null
            : () => _scaffold.currentState?.closeDrawer(),
      );
      // The modal drawer belongs to the full viewport. Keep the rail in
      // the scaffold body so the drawer covers it without resizing the page.
      final sidebar = SizedBox(
        width: left,
        child: pinned
            ? SafeArea(
                top: false,
                bottom: false,
                right: false,
                child: rail
                    ? WorkspaceRail(
                        key: const ValueKey('workspace-sidebar'),
                        workspace: widget.workspace,
                        activeId: drawer.activeId,
                        onNavigate: _navigate,
                        expand: medium
                            ? () => _scaffold.currentState?.openDrawer()
                            : () => widget.workspace.preferences.update(
                                collapseSidebar: false,
                              ),
                      )
                    : drawer,
              )
            : null,
      );
      return WorkspaceViewport(
        width: available,
        child: buildPage(context, pinned, drawer, available, sidebar),
      );
    },
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      widget.workspace,
      widget.workspace.auth,
      widget.workspace.assistantShortcut,
      widget.workspace.preferences,
      widget.sell.navigation,
    ]),
    builder: (context, _) => Theme(
      data: MkNavigationStyle.theme(Theme.of(context)),
      child: _layout((context, pinned, drawer, available, sidebar) {
        final workspace = widget.workspace, auth = workspace.auth;
        final session = auth.session;
        if (session == null) return const SizedBox.shrink();
        final colors = Theme.of(context).colorScheme,
            t = NavigationCopy(auth.myanmar);
        final current = WorkspaceModules.routes[widget.navigation.currentIndex];
        final activeId = current.id == 'offline'
            ? 'sell'
            : current.id == 'chat'
            ? 'shop'
            : current.id;
        final auxiliary = WorkspaceModules.auxiliary.contains(current);
        final isSell = current.id == 'sell';
        final sellChild = isSell && widget.path != '/sell';
        final recordChild =
            (const {
                  'shop',
                  'chat',
                  'assistant',
                  'billing',
                  'access',
                  'settings',
                  'expenses',
                  'transactions',
                  'reports',
                }.contains(current.id) ||
                current.id == 'customers' ||
                current.id == 'suppliers' ||
                current.id == 'products' ||
                current.id == 'purchases' ||
                current.id == 'sales') &&
            widget.path != current.path;
        final showShortcuts =
            !auth.offline &&
            current != WorkspaceModules.assistant &&
            current != WorkspaceModules.chat &&
            !widget.path.contains('/chat/');
        final sellText = SellCopy(auth.myanmar);
        final title = recordChild && current.id == 'shop'
            ? ShopSection.fromPath(widget.path)!.title(auth.myanmar)
            : recordChild && current.id == 'access'
            ? widget.path.endsWith('/password')
                  ? 'Reset password'
                  : "${widget.path.endsWith('/new') ? 'New' : 'Edit'} ${widget.path.contains('/roles/') ? 'role' : 'staff'}"
            : recordChild && current.id == 'expenses'
            ? widget.path.endsWith('/new')
                  ? 'New expense'
                  : 'Edit expense'
            : recordChild && current.id == 'transactions'
            ? 'Edit payment'
            : recordChild && current.id == 'reports'
            ? widget.path == '/reports/overview'
                  ? 'Business overview'
                  : 'Product sales'
            : recordChild && current.id == 'sales'
            ? (widget.path.endsWith('/edit') ? 'Edit sale' : 'Receipt')
            : recordChild && current.id == 'purchases'
            ? (widget.path == '/purchases/supplier/new'
                  ? 'New supplier'
                  : widget.path.endsWith('/new')
                  ? 'New purchase'
                  : widget.path.endsWith('/edit')
                  ? 'Edit purchase'
                  : 'Purchase details')
            : recordChild
            ? (widget.path.endsWith('/new')
                  ? 'New product'
                  : widget.path.endsWith('/edit')
                  ? 'Edit product'
                  : widget.path.endsWith('/stock')
                  ? 'Stock adjustment'
                  : 'Product details')
            : current.id == 'offline'
            ? sellText('offlineSalesTitle', 'Offline sales')
            : !isSell
            ? t.module(current.id, current.label)
            : switch (widget.path) {
                '/sell/cart' => sellText('cartTitle', 'Cart'),
                '/sell/checkout' =>
                  widget.sell.completed
                      ? sellText('saleComplete', 'Sale complete')
                      : sellText('checkoutTitle', 'Checkout'),
                '/sell/customer/new' => sellText('newCustomer', 'New customer'),
                _ => t.module(current.id, current.label),
              };
        final hasBack =
            auxiliary ||
            sellChild ||
            recordChild ||
            (widget.path == '/billing' &&
                _shortcutTarget == widget.path &&
                _history.length > 1);
        final shortcuts = [
          if (showShortcuts &&
              workspace.assistantShortcut.placement ==
                  AssistantPlacement.appBar)
            WorkspaceModules.assistant,
          if (showShortcuts && workspace.chatAllowed) WorkspaceModules.chat,
        ];
        final cart = isSell && widget.path == '/sell';
        final invoices =
            cart && (auth.offline || (widget.sell.local?.waiting ?? 0) > 0);
        // On very narrow screens keep the title readable below the controls.
        final slots =
            (pinned && drawer.sidebarWidth == null ? 0 : 1) +
            shortcuts.length +
            (hasBack ? 1 : 0) +
            (widget.pageAction != null ? 1 : 0) +
            (widget.path == '/products' &&
                    workspace.allowed('/products/import') &&
                    !MkAppBarStyle.compactTransfers(context)
                ? 1
                : 0) +
            (cart ? 1 : 0) +
            (invoices ? 1 : 0);
        final media = MediaQuery.of(context);
        final floating =
            showShortcuts &&
            workspace.assistantShortcut.placement ==
                AssistantPlacement.floating &&
            !_drawerOpen &&
            media.viewInsets.bottom == 0 &&
            canFloatAssistant(widget.path);
        final titleSpace =
            available -
            (pinned ? sidebar.width! - media.padding.left : 0) -
            2 * MkAppBarStyle.edge -
            slots * MkAppBarStyle.target -
            (hasBack ? MkAppBarStyle.titleGap : 0);
        final separateTitle = titleSpace < media.textScaler.scale(54);
        final recordTitle = RegExp(
          r'^/(customers|suppliers|products|sales|purchases)/[0-9]+$',
        ).hasMatch(widget.path);
        final showBusiness =
            !recordTitle &&
            !isSell &&
            current.id != 'assistant' &&
            current.id != 'shop' &&
            current.id != 'chat';
        final heading = Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Page actions may contain several buttons. Measure the space
            // left by the actual row before choosing the heading size.
            LayoutBuilder(
              builder: (context, constraints) {
                final style = recordTitle
                    ? MkTypography.appBarTitle.copyWith(
                        fontSize: 16,
                        height: 1.4,
                      )
                    : MkTypography.toolbarTitle(
                        constraints.maxWidth,
                        media.textScaler,
                      );
                final twoLinesFit =
                    !showBusiness &&
                    2 *
                            media.textScaler.scale(style.fontSize!) *
                            style.height! <=
                        MkAppBarStyle.height(context);
                return DefaultTextStyle.merge(
                  maxLines: separateTitle || twoLinesFit ? 2 : 1,
                  overflow: TextOverflow.ellipsis,
                  style: style,
                  child: widget.pageTitle ?? MkLabel(title),
                );
              },
            ),
            if (showBusiness)
              Text(
                session.businessName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: MkTypography.caption.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
          ],
        );
        final mergeTools =
            available >= AppLayout.workspace &&
            (RegExp(r'^/(customers|suppliers)/[0-9]+$').hasMatch(widget.path) ||
                RegExp(r'^/shop/customers/[^/]+$').hasMatch(widget.path) ||
                const {
                  '/sell',
                  '/products',
                  '/purchases',
                  '/sales',
                  '/customers',
                  '/suppliers',
                  '/expenses',
                  '/transactions',
                  '/reports/product-sales',
                  '/barcodes',
                  '/shop/orders',
                  '/shop/customers',
                  '/shop/reviews',
                  '/shop/chat',
                  '/shop/catalog',
                  '/shop/contacts',
                  '/shop/promotions',
                  '/shop/delivery',
                  '/shop/methods',
                  '/settings/prices',
                  '/access',
                  '/reports',
                  '/shop/report',
                }.contains(widget.path));
        final header = Theme(
          data: Theme.of(context).copyWith(
            iconButtonTheme: IconButtonThemeData(
              style: MkAppBarStyle.icon(colors),
            ),
          ),
          child: Material(
            key: const ValueKey('workspace-header'),
            color: colors.surface,
            child: SafeArea(
              bottom: false,
              child: Container(
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(color: colors.outlineVariant),
                  ),
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: double.infinity,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: separateTitle
                                ? MkAppBarStyle.target
                                : MkAppBarStyle.height(context),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: MkAppBarStyle.edge,
                            ),
                            child: Row(
                              children: [
                                if (drawer.sidebarWidth != null)
                                  IconButton(
                                    tooltip: 'Collapse sidebar',
                                    onPressed: () => workspace.preferences
                                        .update(collapseSidebar: true),
                                    icon: const MkNavigationIcon(
                                      MkNavGlyph.menu,
                                    ),
                                  ),
                                if (hasBack) ...[
                                  IconButton(
                                    tooltip: context.tr(
                                      sellChild || recordChild
                                          ? 'Back'
                                          : 'Back to workspace',
                                    ),
                                    onPressed: sellChild
                                        ? _sellBack
                                        : recordChild
                                        ? _recordBack
                                        : _back,
                                    icon: const MkNavigationIcon(
                                      MkNavGlyph.back,
                                    ),
                                  ),
                                  const SizedBox(width: MkAppBarStyle.titleGap),
                                ],
                                Expanded(
                                  child: ValueListenableBuilder<MkToolbarEntry?>(
                                    valueListenable: _toolbar,
                                    builder: (context, entry, _) {
                                      final label = separateTitle
                                          ? const SizedBox.shrink()
                                          : heading;
                                      if (!mergeTools ||
                                          entry?.path != widget.path) {
                                        return label;
                                      }
                                      return LayoutBuilder(
                                        builder: (context, box) {
                                          final space = box.maxWidth;
                                          final tools = Padding(
                                            key: const ValueKey(
                                              'workspace-tools',
                                            ),
                                            padding: const EdgeInsets.symmetric(
                                              vertical: 4,
                                              horizontal: 4,
                                            ),
                                            child: entry!.tools,
                                          );
                                          if (space < 340 ||
                                              media.textScaler.scale(14) > 20) {
                                            return Column(
                                              mainAxisSize: MainAxisSize.min,
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.stretch,
                                              children: [label, tools],
                                            );
                                          }
                                          return Row(
                                            children: [
                                              SizedBox(
                                                width: (space * .23).clamp(
                                                  94.0,
                                                  210.0,
                                                ),
                                                child: label,
                                              ),
                                              Expanded(
                                                child: Align(
                                                  alignment:
                                                      AlignmentDirectional
                                                          .centerEnd,
                                                  child: ConstrainedBox(
                                                    constraints:
                                                        const BoxConstraints(
                                                          maxWidth: AppLayout
                                                              .maxSheet,
                                                        ),
                                                    child: tools,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          );
                                        },
                                      );
                                    },
                                  ),
                                ),

                                if (mergeTools)
                                  ValueListenableBuilder<MkToolbarEntry?>(
                                    valueListenable: _toolbarAction,
                                    builder: (context, entry, _) =>
                                        entry?.path == widget.path
                                        ? Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 4,
                                            ),
                                            child: SizedBox.square(
                                              dimension: 48,
                                              child: entry!.tools,
                                            ),
                                          )
                                        : const SizedBox.shrink(),
                                  ),
                                ?widget.pageAction,
                                if (cart)
                                  IconButton(
                                    tooltip: context.tr('View cart'),
                                    onPressed: () => context.push('/sell/cart'),
                                    icon: Badge(
                                      key: _cartAnchor,
                                      backgroundColor: colors.primary,
                                      textColor: colors.onPrimary,
                                      isLabelVisible: widget.sell.soldUnits > 0,
                                      label: MkMotion(
                                        effect: MkEffect.pulse,
                                        value: widget.sell.soldUnits,
                                        child: Text(
                                          quantityLabel(widget.sell.soldUnits),
                                        ),
                                      ),
                                      child: MkNavigationIcon(
                                        MkNavGlyph.cart,
                                        selected: widget.sell.cart.isNotEmpty,
                                        color: widget.sell.cart.isNotEmpty
                                            ? colors.primary
                                            : null,
                                      ),
                                    ),
                                  ),
                                if (invoices)
                                  IconButton(
                                    tooltip: sellText(
                                      'offlineInvoices',
                                      'Offline invoices',
                                    ),
                                    onPressed: () => _navigate(
                                      WorkspaceModules.byId('offline'),
                                    ),
                                    icon: Badge(
                                      isLabelVisible:
                                          (widget.sell.local?.waiting ?? 0) > 0,
                                      label: Text(
                                        '${widget.sell.local?.waiting ?? 0}',
                                      ),
                                      child: const MkNavigationIcon(
                                        MkNavGlyph.invoices,
                                      ),
                                    ),
                                  ),
                                for (final shortcut in shortcuts)
                                  IconButton(
                                    style:
                                        shortcut == WorkspaceModules.assistant
                                        ? IconButton.styleFrom(
                                            padding: const EdgeInsets.all(8),
                                          )
                                        : null,
                                    tooltip:
                                        shortcut == WorkspaceModules.chat &&
                                            auth.myanmar
                                        ? 'ဆိုင် စကားပြောခန်း'
                                        : t.module(shortcut.id, shortcut.label),
                                    onPressed: () => _navigate(shortcut),
                                    icon: shortcut == WorkspaceModules.chat
                                        ? widget.chatIcon
                                        : const MkNavigationIcon(
                                            MkNavGlyph.assistant,
                                          ),
                                  ),
                                if (!pinned)
                                  IconButton(
                                    tooltip: auth.myanmar
                                        ? 'အက်ပ် မီနူးဖွင့်ရန်'
                                        : 'Open app menu',
                                    onPressed: () =>
                                        _scaffold.currentState?.openDrawer(),
                                    icon: const MkNavigationIcon(
                                      MkNavGlyph.menu,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        if (separateTitle)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(
                              MkAppBarStyle.edge,
                              0,
                              MkAppBarStyle.edge,
                              4,
                            ),
                            child: heading,
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        return PopScope(
          canPop:
              _history.length <= 1 &&
              !_drawerOpen &&
              !sellChild &&
              !recordChild,
          onPopInvokedWithResult: (didPop, result) {
            if (!didPop) _handleBack();
          },
          child: AnnotatedRegion<SystemUiOverlayStyle>(
            value:
                (_drawerOpen || Theme.of(context).brightness == Brightness.dark
                        ? SystemUiOverlayStyle.light
                        : SystemUiOverlayStyle.dark)
                    .copyWith(
                      statusBarColor: Colors.transparent,
                      systemNavigationBarColor: colors.surface,
                      systemNavigationBarIconBrightness:
                          Theme.of(context).brightness == Brightness.dark
                          ? Brightness.light
                          : Brightness.dark,
                    ),
            child: Scaffold(
              key: _scaffold,
              drawerScrimColor: AppTheme.primary.withValues(alpha: .55),
              onDrawerChanged: (open) => setState(() => _drawerOpen = open),
              backgroundColor: widget.path == '/sell/checkout'
                  ? colors.surface
                  : null,
              drawer: pinned && available >= AppLayout.desktop ? null : drawer,
              body: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  sidebar,
                  Expanded(
                    child: Builder(
                      builder: (bodyContext) {
                        final inherited = MediaQuery.of(bodyContext);
                        return MediaQuery(
                          data: pinned
                              ? inherited
                                    .removePadding(removeLeft: true)
                                    .copyWith(
                                      size: Size(
                                        inherited.size.width - sidebar.width!,
                                        inherited.size.height,
                                      ),
                                    )
                              : inherited,
                          child: Column(
                            children: [
                              header,
                              if (current.id != 'offline' &&
                                  widget.sell.local != null)
                                AnimatedSize(
                                  duration: mkDuration(context, 200),
                                  alignment: Alignment.topCenter,
                                  child: _ConnectionStrip(
                                    widget.sell,
                                    () => _navigate(
                                      WorkspaceModules.byId('offline'),
                                    ),
                                  ),
                                ),
                              if (!auth.offline &&
                                  !isSell &&
                                  !const {
                                    'billing',
                                    'offline',
                                    'chat',
                                  }.contains(current.id) &&
                                  !widget.path.contains('/chat/') &&
                                  session.data['subscription'] is Map)
                                SubscriptionBanner(
                                  subscription: session.data['subscription'],
                                  myanmar: auth.myanmar,
                                  onBilling:
                                      session.user['role'] == 'owner' &&
                                          workspace.allowed('/billing')
                                      ? () => _navigate(
                                          WorkspaceModules.byId('billing'),
                                          shortcut: true,
                                        )
                                      : null,
                                ),
                              SetupPrompt(
                                workspace,
                                widget.path,
                                _drawerOpen,
                                workspace.config,
                                key: ValueKey(workspace.identity),
                              ),
                              Expanded(
                                child: Center(
                                  child: ConstrainedBox(
                                    constraints: const BoxConstraints(),
                                    child: WorkspaceBackScope(
                                      title: widget.pageTitle ?? MkLabel(title),
                                      handlesBack:
                                          _drawerOpen ||
                                          _history.length > 1 ||
                                          sellChild ||
                                          recordChild,
                                      onBack: _handleBack,
                                      child: Stack(
                                        fit: StackFit.expand,
                                        children: [
                                          NotificationListener<Notification>(
                                            key: _content,
                                            onNotification: _trackScroll,
                                            child: MkKeyboardScope(
                                              visible:
                                                  MediaQuery.viewInsetsOf(
                                                    context,
                                                  ).bottom >
                                                  0,
                                              child: CartTarget(
                                                anchor: _cartAnchor,
                                                child: MkToolbarScope(
                                                  path: mergeTools
                                                      ? widget.path
                                                      : null,
                                                  search: _toolbar,
                                                  action: _toolbarAction,
                                                  child: widget.navigation,
                                                ),
                                              ),
                                            ),
                                          ),
                                          if (_canScrollToTop &&
                                              MediaQuery.viewInsetsOf(context)
                                                      .bottom ==
                                                  0 &&
                                              ModalRoute.isCurrentOf(context) !=
                                                  false)
                                            Positioned(
                                              left: 0,
                                              right: 0,
                                              bottom:
                                                  (cart ||
                                                          widget.path ==
                                                              '/sell/cart') &&
                                                      widget
                                                          .sell
                                                          .cart
                                                          .isNotEmpty
                                                  ? 78
                                                  : 12,
                                              child: Center(
                                                child:
                                                    ValueListenableBuilder<
                                                      String?
                                                    >(
                                                      valueListenable: _top,
                                                      builder: (ctx, path, _) =>
                                                          path != widget.path
                                                          ? const SizedBox.shrink()
                                                          : MkScrollTopButton(
                                                              onPressed:
                                                                  _scrollToTop,
                                                            ),
                                                    ),
                                              ),
                                            ),
                                          if (floating)
                                            SafeArea(
                                              top: false,
                                              bottom: false,
                                              child: AssistantOrb(
                                                content: _content,
                                                browsing: _browsing,
                                                layoutRevision: _layoutRevision,
                                                key: ValueKey(
                                                  workspace.identity,
                                                ),
                                                shortcut:
                                                    workspace.assistantShortcut,
                                                label: t.module(
                                                  'assistant',
                                                  WorkspaceModules
                                                      .assistant
                                                      .label,
                                                ),
                                                onOpen: () => _navigate(
                                                  WorkspaceModules.assistant,
                                                ),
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
                      },
                    ),
                  ),
                ],
              ),
              bottomNavigationBar:
                  (!cart && available >= AppLayout.workspace) ||
                      media.viewInsets.bottom > 0 &&
                          (widget.path == '/assistant' ||
                              widget.path.contains('/chat/'))
                  ? null
                  : WorkspaceBottomBar(
                      key: const ValueKey('workspace-bottom'),
                      tabs: auth.offline
                          ? WorkspaceModules.bottom
                          : workspace.preferences.visibleTabs(
                              workspace.modules,
                            ),
                      modules: workspace.modules,
                      activeId: activeId,
                      myanmar: auth.myanmar,
                      onNavigate: (module) {
                        final now = DateTime.now().millisecondsSinceEpoch;
                        if (module.id == activeId &&
                            widget.path == module.path &&
                            _lastTab == module.id &&
                            now - _lastTap < 350) {
                          _scrollToTop();
                          _lastTab = null;
                          return;
                        }
                        _lastTab = module.id == activeId ? module.id : null;
                        _lastTap = now;
                        if (module.id != activeId) MkHaptics.selection();
                        _navigate(module);
                      },
                    ),
            ),
          ),
        );
      }),
    ),
  );
}

class _ConnectionStrip extends StatelessWidget {
  const _ConnectionStrip(this.sell, this.open);
  final SellController sell;
  final VoidCallback open;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: sell,
    builder: (context, _) {
      final p = sell.local;
      if (p == null || !sell.offline && p.waiting == 0 && !p.syncing) {
        return const SizedBox.shrink();
      }
      final color = MkTokens.of(context)
          .tone(context, p.syncing ? MkTone.info : MkTone.warning);
      final status = [
        if (sell.offline) context.tr('Offline mode'),
        if (p.syncing) context.tr('Syncing sales'),
        if (p.waiting > 0) '${p.waiting} ${context.tr('waiting to sync')}',
        if (p.count('failed') > 0)
          '${p.count('failed')} ${context.tr('failed')}',
      ].join('  /  ');
      return MkMotion(
        enter: true,
        value: status,
        child: Material(
          color: color.background,
          child: InkWell(
            onTap: open,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 7,
                  ),
                  child: Row(
                    children: [
                      MkIcon(
                        sell.offline ? MkIcons.cloudSlash : MkIcons.history,
                        size: 17,
                        color: color.foreground,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          status,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: color.foreground),
                        ),
                      ),
                      MkIcon(
                        MkIcons.chevronRight,
                        size: 16,
                        color: color.foreground,
                      ),
                    ],
                  ),
                ),
                if (p.syncing) const MkLoadingState(),
              ],
            ),
          ),
        ),
      );
    },
  );
}

class WorkspaceLoadingScreen extends StatelessWidget {
  const WorkspaceLoadingScreen({super.key});
  @override
  Widget build(BuildContext context) => const MkStartupScreen();
}
