import 'package:flutter/foundation.dart' show kDebugMode;

import 'features/workspace/workspace_editor.dart';
import 'core/ui/navigation_icon.dart';
import 'core/l10n/mk_locale.dart';
import 'core/l10n/language_store.dart';
import 'features/shop/shop_configuration.dart';
import 'features/shop/shop_insights.dart';
import 'features/shop/catalog_model.dart';
import 'features/shop/chat_controller.dart';
import 'features/shop/orders.dart';
import 'features/shop/customer_controller.dart';
import 'features/shop/order_controller.dart';
import 'features/shop/shop_menu.dart';
import 'features/shop/shop_section.dart';
import 'features/assistant/controller.dart';
import 'features/assistant/assistant.dart';
import 'features/offline/offline_store.dart' show OfflineStore;
import 'features/offline/offline_page.dart';

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import 'core/config/app_config.dart';
import 'core/ui/layout.dart' show mkAppName;
import 'features/transactions/transactions.dart';
import 'features/admin/admin.dart';
import 'features/settings/settings.dart';
import 'core/network/api_client.dart';
import 'core/theme/app_theme.dart';
import 'features/foundation/foundation_screen.dart';
import 'features/design_system/components_screen.dart';
import 'features/auth/auth_controller.dart';
import 'features/auth/auth_screen.dart';
import 'features/auth/password_reset_screen.dart';
import 'features/auth/account_screen.dart';
import 'features/workspace/workspace_controller.dart';
import 'features/workspace/workspace_modules.dart';
import 'features/workspace/workspace_shell.dart';
import 'features/workspace/module_placeholder.dart';
import 'features/workspace/workspace_back_scope.dart';
import 'features/sell/sell_controller.dart';
import 'features/sell/sell_services.dart';
import 'features/sell/sell_products_screen.dart';
import 'features/sell/sell_cart_screen.dart';
import 'features/sell/sell_checkout_screen.dart';
import 'features/sell/sell_customer_screen.dart';
import 'features/workspace/startup_gate.dart';
import 'features/setup/setup_page.dart';
import 'features/setup/setup_check.dart';
import 'features/inventory/inventory_controller.dart';
import 'features/inventory/inventory_index.dart';
import 'features/inventory/product_transfer.dart';
import 'features/inventory/barcode_page.dart';
import 'features/inventory/inventory_form.dart';
import 'features/inventory/inventory_photo.dart';
import 'features/inventory/inventory_record_screen.dart';

class MkposApp extends StatefulWidget {
  final LanguageStore? languageStore;
  final OfflineStore? offlineStore;
  final AppConfig config;
  final ApiClient api;
  final InventoryPhotoPicker? inventoryPhotoPicker;
  const MkposApp({
    super.key,
    required this.config,
    required this.api,
    this.inventoryPhotoPicker,
    this.languageStore,
    this.offlineStore,
  });
  @override
  State<MkposApp> createState() => _MkposAppState();
}

class _MkposAppState extends State<MkposApp> {
  late final AuthController _auth;
  late final GoRouter _router;
  late final WorkspaceController _workspace;
  late final SellController _sell;
  late final AssistantController _assistant;
  final _refreshTelegram = ValueNotifier<int>(0);
  late final ShopOrdersController _orders;
  late final ShopCustomersController _buyers;
  late final ShopChatController _chat;
  late final ShopInsights _insights;
  late final Map<String, CatalogResource> _catalog;
  late final SellServices _sellServices;
  late final InventoryController _inventory;
  late final PurchaseController _purchases;
  late final SalesController _sales;
  late final FinanceController _finance;
  late final AdminController _admin;
  late final AppLifecycleListener _planListener;
  DateTime? _pausedAt;
  String? _pausedScope;
  Future<void> _resumePlan() async {
    final since = _pausedAt;
    _pausedAt = null;
    if (since == null ||
        DateTime.now().difference(since) < const Duration(seconds: 30) ||
        _auth.offline ||
        _auth.status != AuthStatus.signedIn ||
        _workspace.identity != _pausedScope) {
      return;
    }
    final identity = _workspace.identity;
    await _auth.refreshSession();
    if (mounted &&
        _workspace.identity == identity &&
        !_auth.offline &&
        _auth.error == null) {
      _admin.refreshOpenBilling();
    }
  }

  late final Map<String, ContactController> _contacts;
  Widget _settingsPage(List<String> parts, {bool barcodePrinter = false}) =>
      SettingsPage(
        _workspace,
        parts,
        _applySettings,
        barcodePrinter: barcodePrinter,
      );
  void _applySettings(Map<String, dynamic> values) {
    if (values['items'] is List) {
      _inventory.applyPrices(values);
      values = {'price_types': values['items']};
    }
    _sell.applySettings(values);
    _inventory.settings = {..._inventory.settings, ...values};
    for (final controller in [_purchases, _sales, ..._contacts.values]) {
      controller.settings.addAll(values);
    }
    _finance.applySettings(values);
  }

  void _refreshModules(Map<String, dynamic> result) {
    final modules = result['modules'] as List? ?? [];
    unawaited(_workspace.refresh());
    if (result['settings'] is AiRow) _applySettings(result['settings']);
    if (modules.contains('sell') || modules.contains('products')) {
      _sell.local?.invalidate();
      if (_sell.enabled) unawaited(_sell.products.refreshLoaded());
    }
    if (modules.contains('billing')) unawaited(_admin.billing.load());
    if (modules.contains('products') ||
        modules.contains('settings') ||
        modules.contains('sales') ||
        modules.contains('purchases')) {
      _inventory.records.clear();
      if (_inventory.ready) unawaited(_inventory.refresh());
    }
    for (final controller in [_sales, _purchases, ..._contacts.values]) {
      if (controller.started &&
          (modules.contains(controller.resource) ||
              modules.contains('settings') ||
              modules.contains('transactions') ||
              modules.contains('sales') ||
              modules.contains('purchases'))) {
        controller.records.clear();
        unawaited(controller.history.refreshLoaded());
      }
    }
    for (final feed in _finance.feeds.values.toList()) {
      if (feed.started) unawaited(feed.refresh());
    }
  }

  AuthStatus _previous = AuthStatus.restoring;
  static const _publicAuth = {'/login', '/signup', '/forgot-password'};
  @override
  void initState() {
    super.initState();
    _auth = AuthController(
      widget.api,
      preloadConfig: true,
      offlineStore: widget.offlineStore,
      languageStore: widget.languageStore,
    );
    _workspace = WorkspaceController(_auth);
    _sell = SellController(_workspace);
    _sellServices = SellServices();
    _assistant = AssistantController(_workspace, _sell.can, _refreshModules);
    _inventory = InventoryController(_workspace, _sell);
    _purchases = PurchaseController(_inventory);
    _contacts = {
      for (final key in ['customers', 'suppliers'])
        key: ContactController(_inventory, key),
    };
    _admin = AdminController(_workspace);
    _planListener = AppLifecycleListener(
      onPause: () {
        _pausedAt = DateTime.now();
        _pausedScope = _workspace.identity;
      },
      onResume: _resumePlan,
    );
    _finance = FinanceController(_inventory, _contacts)
      ..prepareReport = _assistant.prepareReport;
    _sales = SalesController(_inventory, _sellServices);
    _orders = ShopOrdersController(
      _workspace,
      () => _refreshModules({
        'modules': ['sales', 'sell', 'products', 'reports'],
      }),
    );
    _insights = ShopInsights(_orders);
    _catalog = {
      'catalog': CatalogResource(_orders, ShopSection.catalog, publications),
      'contacts': CatalogResource(
        _orders,
        ShopSection.contacts,
        publicContacts,
      ),
      'promotions': CatalogResource(
        _orders,
        ShopSection.promotions,
        promotions,
      ),
    };
    _chat = ShopChatController(_orders);
    _buyers = ShopCustomersController(
      _orders,
      _contacts['customers']!.onRelatedChange,
    );
    _sell.onSalePosted = () => _finance.refreshRelated(FinanceView.reports);
    _sell.onCustomerChange = _contacts['customers']!.onRelatedChange;
    for (final view in [FinanceView.customers, FinanceView.suppliers]) {
      final contact = _contacts[view.name]!;
      contact.onPaymentChange = () => _finance.refreshRelated(view);
      (view == FinanceView.customers ? _sales : _purchases).onContactChange =
          () {
            contact.onRelatedChange();
            _finance.refreshRelated(view);
          };
    }
    _router = GoRouter(
      initialLocation: '/login',
      refreshListenable: _workspace,
      redirect: (context, state) {
        final path = state.uri.path;
        if (path == '/components' || path == '/diagnostics') {
          return kDebugMode ? null : '/login';
        }
        if (_auth.status == AuthStatus.restoring ||
            _auth.status == AuthStatus.restoreFailed) {
          return path == '/session'
              ? null
              : Uri(
                  path: '/session',
                  queryParameters: {
                    'from':
                        _publicAuth.contains(path) ||
                            WorkspaceModules.fromPath(path) != null ||
                            path == '/account'
                        ? path
                        : '/login',
                  },
                ).toString();
        }
        if (_auth.status == AuthStatus.signedIn) {
          if (path == '/account') return null;
          if (!_workspace.ready) {
            return path == '/workspace'
                ? null
                : Uri(
                    path: '/workspace',
                    queryParameters: {'from': path},
                  ).toString();
          }
          if (path == '/workspace') {
            final from = state.uri.queryParameters['from'];
            return from != null && _workspace.allowed(from)
                ? from
                : _workspace.defaultPath;
          }
          if (_auth.offline && path == '/settings') return '/settings/printer';
          return _workspace.allowed(path) ? null : _workspace.defaultPath;
        }
        if (path == '/session') {
          final from = state.uri.queryParameters['from'];
          return _publicAuth.contains(from) ? from : '/login';
        }
        return _publicAuth.contains(path) ? null : '/login';
      },
      routes: [
        GoRoute(
          path: '/workspace',
          builder: (_, _) => const WorkspaceLoadingScreen(),
        ),
        for (final shop in [false, true])
          GoRoute(
            path: shop ? '/shop/setup' : '/setup',
            builder: (_, state) => SetupPage(
              key: ValueKey((_workspace.identity, shop)),
              workspace: _workspace,
              orders: _orders,
              shop: shop,
              initial: state.extra is SetupCheck
                  ? state.extra as SetupCheck
                  : null,
              onChanged: _refreshModules,
            ),
          ),
        StatefulShellRoute.indexedStack(
          builder: (_, state, navigation) {
            final parts = state.uri.pathSegments;
            final contacts = parts.isEmpty ? null : _contacts[parts.first];
            final contactId = parts.length == 2
                ? int.tryParse(parts.last)
                : null;
            final saleId = parts.length == 2 && parts.first == 'sales'
                ? int.tryParse(parts.last)
                : null;
            final orders =
                parts.length >= 2 &&
                parts.first == 'shop' &&
                parts[1] == 'orders';
            final buyers =
                parts.length >= 2 &&
                parts.first == 'shop' &&
                parts[1] == 'customers';
            final chat =
                parts.length >= 2 &&
                parts.first == 'shop' &&
                (parts[1] == 'chat' ||
                    buyers && parts.length == 5 && parts[3] == 'chat');
            final uuid = chat && parts.length > 2 ? parts.last : null;
            final key = chat && buyers ? parts[2] : null;
            final reviews =
                parts.length >= 2 &&
                parts.first == 'shop' &&
                parts[1] == 'reviews';
            final report = state.uri.path == '/shop/report';
            final resource = parts.length >= 2 && parts.first == 'shop'
                ? _catalog[parts[1]]
                : null;
            return WorkspaceShell(
              chatIcon: ChatUnreadIcon(_chat),
              pageTitle: state.uri.path == '/products/import'
                  ? const MkLabel('Import CSV')
                  : state.uri.path.startsWith('/products/barcodes/')
                  ? const MkLabel('Barcode printing')
                  : parts.length > 2 &&
                        parts.first == 'shop' &&
                        ShopSection.fromPath(state.uri.path)?.group ==
                            ShopGroup.configuration
                  ? configurationTitle(_orders, parts)
                  : resource != null
                  ? catalogTitle(resource, parts)
                  : reviews || report
                  ? insightTitle(_insights, report, parts.length > 2)
                  : chat
                  ? chatHeader(_chat, uuid, key)
                  : buyers
                  ? buyerHeader(_buyers, parts)
                  : orders
                  ? orderHeader(_orders, parts)
                  : parts.firstOrNull == 'assistant'
                  ? parts.length == 1
                        ? AssistantTitle(_assistant)
                        : MkLabel(switch (parts[1]) {
                            'actions' => 'Business changes',

                            _ => 'Support report',
                          })
                  : parts.length > 1 && parts.first == 'settings'
                  ? MkLabel(settingsTitle(parts))
                  : parts.length == 3 && parts.first == 'billing'
                  ? ListenableBuilder(
                      listenable: _admin.billing,
                      builder: (_, _) => MkLabel(
                        _admin.billing.waiting(int.tryParse(parts.last))
                            ? 'Pending request'
                            : 'Request payment',
                      ),
                    )
                  : contacts != null && parts.length > 1
                  ? ContactPageTitle(contacts, parts)
                  : saleId == null
                  ? null
                  : ListenableBuilder(
                      listenable: _sales,
                      builder: (context, _) => FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          _sales.records[saleId]?['receipt_no']?.toString() ??
                              'Receipt',
                        ),
                      ),
                    ),
              key: ValueKey(_workspace.identity),
              workspace: _workspace,
              navigation: navigation,
              pageAction: state.uri.path == '/shop/sales-ai/telegram'
                  ? IconButton(
                      tooltip: _workspace.auth.myanmar
                          ? 'Telegram ဆက်တင် ပြန်ရယူမည်'
                          : 'Refresh Telegram settings',
                      onPressed: () => _refreshTelegram.value++,
                      icon: const MkNavigationIcon(MkNavGlyph.refresh),
                    )
                  : resource != null &&
                        resource.promo &&
                        parts.last == 'flash_sale'
                  ? defaultDiscountAction(resource)
                  : report || reviews && parts.length == 2
                  ? InsightActions(_insights, analytics: report)
                  : chat
                  ? chatToolbar(_chat, uuid, key)
                  : buyers && parts.length <= 3
                  ? BuyerToolbar(_buyers, parts.length == 3 ? parts[2] : null)
                  : orders && parts.length <= 3
                  ? OrderToolbar(
                      _orders,
                      parts.length == 3 ? int.tryParse(parts.last) : null,
                    )
                  : parts.length == 1 && parts.first == 'assistant'
                  ? AssistantHistoryButton(_assistant)
                  : parts.length == 1 &&
                        ['access', 'billing'].contains(parts.first)
                  ? AdminExport(
                      _admin,
                      parts.first == 'billing',
                      key: ValueKey(parts.first),
                    )
                  : parts.isNotEmpty &&
                        const {
                          'expenses',
                          'transactions',
                          'reports',
                        }.contains(parts.first)
                  ? state.uri.path == '/reports/overview'
                        ? null
                        : FinanceActions(_finance, parts)
                  : contacts != null && (parts.length == 1 || contactId != null)
                  ? ContactExportActions(contacts, contactId)
                  : contacts != null &&
                        contacts.supplier &&
                        parts.length == 5 &&
                        parts[2] == 'payments' &&
                        contacts.payments('delete')
                  ? ListenableBuilder(
                      listenable: contacts,
                      builder: (_, _) => IconButton(
                        tooltip: context.tr('Delete payment'),
                        onPressed: contacts.busy
                            ? null
                            : contacts.paymentDeleteActions[(
                                int.parse(parts[1]),
                                int.parse(parts[3]),
                              )],
                        icon: const MkNavigationIcon(MkNavGlyph.delete),
                      ),
                    )
                  : state.uri.path == '/products'
                  ? ProductTransferActions(_inventory)
                  : state.uri.path == '/purchases'
                  ? TransactionExportButton(controller: _purchases)
                  : state.uri.path == "/sales"
                  ? TransactionExportButton(controller: _sales)
                  : saleId != null
                  ? SalePrintButton(controller: _sales, id: saleId)
                  : null,
              sell: _sell,
              services: _sellServices,
              path: state.uri.path,
            );
          },
          branches: [
            for (final module in WorkspaceModules.routes)
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: module.path,
                    builder: (_, _) => WorkspaceBranchBackHandler(
                      child: module.id == 'sell'
                          ? SellProductsScreen(
                              controller: _sell,
                              services: _sellServices,
                            )
                          : module.id == 'offline'
                          ? OfflinePage(_sell)
                          : module.id == 'barcodes'
                          ? BarcodePage(_inventory)
                          : module.id == 'products'
                          ? InventoryIndex(controller: _inventory)
                          : module.id == 'purchases'
                          ? PurchaseHistory(controller: _purchases)
                          : module.id == 'sales'
                          ? SalesHistory(controller: _sales)
                          : _contacts.containsKey(module.id)
                          ? ContactDirectory(_contacts[module.id]!)
                          : const {
                              'expenses',
                              'transactions',
                              'reports',
                            }.contains(module.id)
                          ? FinanceScreen(_finance, module.id)
                          : module.id == 'settings'
                          ? _settingsPage(['settings'])
                          : ['access', 'billing'].contains(module.id)
                          ? AdminPage(_admin, [module.id])
                          : module.id == 'chat'
                          ? ShopChatInbox(_chat)
                          : module.id == 'shop'
                          ? ShopMenuPage(
                              _workspace,
                              orders: _orders,
                              chat: _chat,
                              insights: _insights,
                            )
                          : module.id == 'assistant'
                          ? AssistantPage(_assistant)
                          : ModulePlaceholder(
                              workspace: _workspace,
                              module: module,
                            ),
                    ),
                    routes: module.id == 'chat'
                        ? [
                            GoRoute(
                              path: ':uuid',
                              builder: (_, state) => WorkspaceBranchBackHandler(
                                child: ShopConversation(
                                  _chat,
                                  state.pathParameters['uuid']!,
                                  key: state.pageKey,
                                ),
                              ),
                            ),
                          ]
                        : module.id == 'shop'
                        ? [
                            GoRoute(
                              path: 'orders',
                              builder: (_, _) => WorkspaceBranchBackHandler(
                                child: ShopOrdersPage(_orders),
                              ),
                              routes: [
                                GoRoute(
                                  path: ':orderId',
                                  builder: (_, state) =>
                                      WorkspaceBranchBackHandler(
                                        child: OrderDetailPage(
                                          _orders,
                                          int.parse(
                                            state.pathParameters['orderId']!,
                                          ),
                                          key: state.pageKey,
                                        ),
                                      ),
                                  routes: [
                                    GoRoute(
                                      path: 'customer',
                                      builder: (_, state) =>
                                          WorkspaceBranchBackHandler(
                                            child: OrderCustomerPage(
                                              _orders,
                                              int.parse(
                                                state
                                                    .pathParameters['orderId']!,
                                              ),
                                              _buyers,
                                            ),
                                          ),
                                    ),
                                    for (final path in [
                                      'action/:command',
                                      'requests/:requestId/review',
                                    ])
                                      editorRoute(
                                        path: path,
                                        builder: (_, state) =>
                                            WorkspaceBranchBackHandler(
                                              child: OrderFormPage(
                                                _orders,
                                                int.parse(
                                                  state
                                                      .pathParameters['orderId']!,
                                                ),
                                                command: state
                                                    .pathParameters['command'],
                                                requestId: int.tryParse(
                                                  state.pathParameters['requestId'] ??
                                                      '',
                                                ),
                                                key: state.pageKey,
                                              ),
                                            ),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                            GoRoute(
                              path: 'customers',
                              builder: (_, _) => WorkspaceBranchBackHandler(
                                child: ShopCustomersPage(_buyers),
                              ),
                              routes: [
                                GoRoute(
                                  path: ':buyer',
                                  builder: (_, state) =>
                                      WorkspaceBranchBackHandler(
                                        child: ShopBuyerPage(
                                          _buyers,
                                          state.pathParameters['buyer']!,
                                          key: state.pageKey,
                                        ),
                                      ),
                                  routes: [
                                    editorRoute(
                                      path: 'action/:kind',
                                      builder: (_, state) =>
                                          WorkspaceBranchBackHandler(
                                            child: BuyerActionPage(
                                              _buyers,
                                              state.pathParameters['buyer']!,
                                              state.pathParameters['kind']!,
                                              key: state.pageKey,
                                            ),
                                          ),
                                    ),
                                    GoRoute(
                                      path: 'chat/:uuid',
                                      builder: (_, state) =>
                                          WorkspaceBranchBackHandler(
                                            child: ShopConversation(
                                              _chat,
                                              state.pathParameters['uuid']!,
                                              customerKey: state
                                                  .pathParameters['buyer']!,
                                              key: state.pageKey,
                                            ),
                                          ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            GoRoute(
                              path: 'reviews',
                              builder: (_, _) => WorkspaceBranchBackHandler(
                                child: ShopReviewsPage(_insights),
                              ),
                              routes: [
                                editorRoute(
                                  path: ':reviewId/edit',
                                  builder: (_, state) =>
                                      WorkspaceBranchBackHandler(
                                        child: ShopReplyPage(
                                          _insights,
                                          int.parse(
                                            state.pathParameters['reviewId']!,
                                          ),
                                          key: state.pageKey,
                                        ),
                                      ),
                                ),
                              ],
                            ),
                            GoRoute(
                              path: 'report',
                              builder: (_, _) => WorkspaceBranchBackHandler(
                                child: ShopReportPage(_insights),
                              ),
                            ),
                            for (final resource in _catalog.values)
                              GoRoute(
                                path: resource.section.id,
                                builder: (_, _) => WorkspaceBranchBackHandler(
                                  child: ShopCatalogPage(resource),
                                ),
                                routes: [
                                  for (final path in [
                                    ':id/edit',
                                    if (resource.contacts) 'new',
                                    if (resource.promo) 'new/:type',
                                  ])
                                    editorRoute(
                                      path: path,
                                      builder: (_, state) =>
                                          WorkspaceBranchBackHandler(
                                            child: CatalogEditor(
                                              resource,
                                              id: int.tryParse(
                                                state.pathParameters['id'] ??
                                                    '',
                                              ),
                                              type:
                                                  state.pathParameters['type'],
                                              key: state.pageKey,
                                            ),
                                          ),
                                    ),
                                ],
                              ),
                            for (final section in ShopSection.values.where(
                              (s) => s.group == ShopGroup.configuration,
                            ))
                              GoRoute(
                                path: section.id,
                                builder: (_, state) =>
                                    WorkspaceBranchBackHandler(
                                      child: ShopConfigurationPage(
                                        _orders,
                                        section,
                                        section.path,
                                        onLocationSaved:
                                            section == ShopSection.location &&
                                                state.extra is VoidCallback
                                            ? state.extra as VoidCallback
                                            : null,
                                        key: state.pageKey,
                                      ),
                                    ),
                                routes: [
                                  for (final suffix in configurationRoutes(
                                    section,
                                  ))
                                    editorRoute(
                                      path: suffix,
                                      builder: (_, state) =>
                                          WorkspaceBranchBackHandler(
                                            child: ShopConfigurationPage(
                                              _orders,
                                              section,
                                              state.uri.path,
                                              key: state.pageKey,
                                              refreshTelegram:
                                                  suffix == 'telegram'
                                                  ? _refreshTelegram
                                                  : null,
                                              onTopup:
                                                  state.extra
                                                      is ValueChanged<
                                                        Map<String, dynamic>
                                                      >
                                                  ? state.extra
                                                        as ValueChanged<
                                                          Map<String, dynamic>
                                                        >
                                                  : null,
                                            ),
                                          ),
                                    ),
                                ],
                              ),
                          ]
                        : module.id == 'assistant'
                        ? [
                            for (final kind in [
                              'actions',

                              'error-report-requests',
                            ])
                              GoRoute(
                                path: '$kind/:id',
                                builder: (_, state) =>
                                    WorkspaceBranchBackHandler(
                                      child: AssistantReview(
                                        _assistant,
                                        kind,
                                        state.pathParameters['id']!,
                                        key: state.pageKey,
                                      ),
                                    ),
                              ),
                          ]
                        : module.id == 'settings'
                        ? [
                            for (final section in settingsSections.keys)
                              GoRoute(
                                path: section,
                                builder: (_, state) =>
                                    WorkspaceBranchBackHandler(
                                      child: _settingsPage(
                                        state.uri.pathSegments,
                                        barcodePrinter:
                                            section == 'printer' &&
                                            state.uri.queryParameters['type'] ==
                                                'barcode',
                                      ),
                                    ),
                                routes: [
                                  for (final child
                                      in section == 'prices'
                                          ? ['new', ':name/edit']
                                          : section == 'data'
                                          ? ['reset', 'restore']
                                          : <String>[])
                                    editorRoute(
                                      path: child,
                                      builder: (_, state) =>
                                          WorkspaceBranchBackHandler(
                                            child: _settingsPage(
                                              state.uri.pathSegments,
                                            ),
                                          ),
                                    ),
                                ],
                              ),
                          ]
                        : ['billing', 'access'].contains(module.id)
                        ? [
                            for (final path
                                in module.id == 'billing'
                                    ? ['request/:id']
                                    : [
                                        'roles/new',
                                        'roles/:id/edit',
                                        'staff/new',
                                        'staff/:id/edit',
                                        'staff/:id/password',
                                      ])
                              editorRoute(
                                path: path,
                                builder: (_, state) =>
                                    WorkspaceBranchBackHandler(
                                      child: AdminPage(
                                        _admin,
                                        state.uri.pathSegments,
                                      ),
                                    ),
                              ),
                          ]
                        : module.id == 'reports'
                        ? [
                            GoRoute(
                              path: 'overview',
                              builder: (_, _) => WorkspaceBranchBackHandler(
                                child: BusinessOverview(_finance),
                              ),
                            ),
                            GoRoute(
                              path: 'product-sales',
                              builder: (_, _) => WorkspaceBranchBackHandler(
                                child: FinanceScreen(_finance, 'products'),
                              ),
                            ),
                          ]
                        : module.id == 'transactions' || module.id == 'expenses'
                        ? [
                            for (final path
                                in module.id == 'expenses'
                                    ? ['new', ':id/edit']
                                    : [
                                        'payments/:id/edit',
                                        'supplier-payments/:id/edit',
                                      ])
                              editorRoute(
                                path: path,
                                builder: (_, state) =>
                                    WorkspaceBranchBackHandler(
                                      child: FinanceEditor(
                                        _finance,
                                        module.id == 'expenses'
                                            ? FinanceView.expenses
                                            : path.startsWith('supplier')
                                            ? FinanceView.suppliers
                                            : FinanceView.customers,
                                        int.tryParse(
                                          state.pathParameters['id'] ?? '',
                                        ),
                                      ),
                                    ),
                              ),
                          ]
                        : _contacts.containsKey(module.id)
                        ? [
                            for (final path in [
                              'new',
                              ':id/edit',
                              ':id/payments/new',
                              ':id/payments/:payment/edit',
                              ':id',
                            ])
                              editorRoute(
                                path: path,
                                builder: (_, state) {
                                  final c = _contacts[module.id]!;
                                  final id = int.tryParse(
                                    state.pathParameters['id'] ?? '',
                                  );
                                  return WorkspaceBranchBackHandler(
                                    child: path == ':id'
                                        ? ContactAccount(c, id!)
                                        : ContactForm(
                                            c,
                                            id: id,
                                            payment: path.contains('payments'),
                                            paymentId: int.tryParse(
                                              state.pathParameters['payment'] ??
                                                  '',
                                            ),
                                          ),
                                  );
                                },
                              ),
                          ]
                        : module.id == 'products'
                        ? [
                            editorRoute(
                              path: 'import',
                              builder: (_, _) => WorkspaceBranchBackHandler(
                                child: ProductImportPage(_inventory),
                              ),
                            ),
                            GoRoute(
                              path: 'barcodes/:id',
                              builder: (_, state) => WorkspaceBranchBackHandler(
                                child: BarcodePage(
                                  _inventory,
                                  initialId: int.parse(
                                    state.pathParameters['id']!,
                                  ),
                                ),
                              ),
                            ),
                            editorRoute(
                              path: 'new',
                              builder: (_, _) => WorkspaceBranchBackHandler(
                                child: InventoryForm(
                                  controller: _inventory,
                                  photoPicker: widget.inventoryPhotoPicker,
                                ),
                              ),
                            ),
                            editorRoute(
                              path: ':id/edit',
                              builder: (_, state) => WorkspaceBranchBackHandler(
                                child: InventoryForm(
                                  controller: _inventory,
                                  productId: int.parse(
                                    state.pathParameters['id']!,
                                  ),
                                  photoPicker: widget.inventoryPhotoPicker,
                                ),
                              ),
                            ),
                            editorRoute(
                              path: ':id/stock',
                              builder: (_, state) => WorkspaceBranchBackHandler(
                                child: InventoryRecordScreen(
                                  controller: _inventory,
                                  productId: int.parse(
                                    state.pathParameters['id']!,
                                  ),
                                  stockMode: true,
                                ),
                              ),
                            ),
                            editorRoute(
                              path: ':id',
                              builder: (_, state) => WorkspaceBranchBackHandler(
                                child: InventoryRecordScreen(
                                  controller: _inventory,
                                  productId: int.parse(
                                    state.pathParameters['id']!,
                                  ),
                                ),
                              ),
                            ),
                          ]
                        : module.id == 'purchases'
                        ? [
                            editorRoute(
                              path: 'supplier/new',
                              builder: (_, _) => WorkspaceBranchBackHandler(
                                child: PurchaseSupplierForm(
                                  controller: _purchases,
                                ),
                              ),
                            ),
                            for (final path in ['new', ':id/edit', ':id'])
                              editorRoute(
                                path: path,
                                builder: (_, state) {
                                  final id = int.tryParse(
                                    state.pathParameters['id'] ?? '',
                                  );
                                  return WorkspaceBranchBackHandler(
                                    child: path == ':id'
                                        ? PurchaseDetail(
                                            controller: _purchases,
                                            id: id!,
                                          )
                                        : PurchaseForm(
                                            controller: _purchases,
                                            draftId:
                                                path == 'new' &&
                                                    state.extra
                                                        is AssistantPurchaseDraft
                                                ? (state.extra
                                                          as AssistantPurchaseDraft)
                                                      .id
                                                : null,
                                            id: id,
                                          ),
                                  );
                                },
                              ),
                          ]
                        : module.id == 'sales'
                        ? [
                            for (final path in [':id/edit', ':id'])
                              editorRoute(
                                path: path,
                                builder: (_, state) =>
                                    WorkspaceBranchBackHandler(
                                      child: SaleRecord(
                                        controller: _sales,
                                        id: int.parse(
                                          state.pathParameters['id']!,
                                        ),
                                        editing: path.endsWith('/edit'),
                                      ),
                                    ),
                              ),
                          ]
                        : module.id != 'sell'
                        ? []
                        : [
                            editorRoute(
                              path: 'cart',
                              builder: (_, _) => WorkspaceBranchBackHandler(
                                child: SellCartScreen(controller: _sell),
                              ),
                            ),
                            GoRoute(
                              path: 'checkout',
                              builder: (_, _) => WorkspaceBranchBackHandler(
                                child: SellCheckoutScreen(
                                  controller: _sell,
                                  services: _sellServices,
                                ),
                              ),
                            ),
                            editorRoute(
                              path: 'customer/new',
                              builder: (_, _) => WorkspaceBranchBackHandler(
                                child: SellCustomerScreen(controller: _sell),
                              ),
                            ),
                          ],
                  ),
                ],
              ),
          ],
        ),
        GoRoute(
          path: '/login',
          builder: (_, _) => AuthScreen(auth: _auth),
        ),
        GoRoute(
          path: '/signup',
          builder: (_, _) => AuthScreen(auth: _auth, signup: true),
        ),
        GoRoute(
          path: '/forgot-password',
          builder: (_, _) => PasswordResetScreen(auth: _auth),
        ),
        GoRoute(
          path: '/session',
          builder: (_, _) => SessionScreen(auth: _auth),
        ),
        GoRoute(
          path: '/account',
          builder: (_, _) => AccountScreen(auth: _auth),
        ),
        if (kDebugMode) ...[
          GoRoute(
            path: '/components',
            builder: (context, _) => ComponentsScreen(
              initialBrightness: Theme.of(context).brightness,
            ),
          ),
          GoRoute(
            path: '/diagnostics',
            builder: (context, _) => FoundationScreen(
              config: widget.config,
              checkConnection: widget.api.checkHealth,
              onOpenComponents: () => context.push('/components'),
            ),
          ),
        ] else ...[
          for (final path in ['/components', '/diagnostics'])
            GoRoute(path: path, redirect: (_, _) => '/login'),
        ],
      ],
    );
    _auth.addListener(_identityChanged);
    unawaited(_auth.restore());
  }

  void _identityChanged() {
    final next = _auth.status;
    if (next != _previous) {
      // Replace the route stack on identity changes; discard secret drafts.
      if (next == AuthStatus.signedIn) {
        final uri = _router.routeInformationProvider.value.uri;
        final requested = uri.path == '/session'
            ? uri.queryParameters['from']
            : uri.path;
        final preserve =
            _previous == AuthStatus.restoring &&
            (WorkspaceModules.fromPath(requested ?? '') != null ||
                requested == '/account');
        _router.go(
          preserve
              ? Uri(
                  path: '/workspace',
                  queryParameters: {'from': requested!},
                ).toString()
              : '/workspace',
        );
      }
      if (next == AuthStatus.signedOut && _previous == AuthStatus.signedIn) {
        _router.go('/login');
      } else if (next != AuthStatus.signedIn) {
        _router.refresh();
      }
      _previous = next;
    }
  }

  @override
  void dispose() {
    _auth.removeListener(_identityChanged);
    _planListener.dispose();
    _router.dispose();
    for (final contacts in _contacts.values) {
      contacts.dispose();
    }
    _admin.dispose();
    _finance.dispose();
    _sales.dispose();
    _purchases.dispose();
    _inventory.dispose();
    for (final resource in _catalog.values) {
      resource.dispose();
    }
    _insights.dispose();
    _chat.dispose();
    _buyers.dispose();
    _refreshTelegram.dispose();
    _orders.dispose();
    _assistant.dispose();
    _sell.dispose();
    _sellServices.dispose();
    _workspace.dispose();
    _auth.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: _auth.language,
    builder: (_, my, _) => ListenableBuilder(
      listenable: _workspace.preferences,
      builder: (context, _) => MaterialApp.router(
        locale: Locale(my ? 'my' : 'en'),
        supportedLocales: const [Locale('en'), Locale('my')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        title: mkAppName,
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: _workspace.preferences.theme.value,
        themeAnimationDuration:
            !_workspace.preferences.animations ||
                MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 220),
        routerConfig: _router,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations:
                MediaQuery.disableAnimationsOf(context) ||
                !_workspace.preferences.animations,
          ),
          child: StartupGate(
            workspace: _workspace,
            sell: _sell,
            routeChanges: _router.routeInformationProvider,
            landingPath: () {
              final uri = _router.routeInformationProvider.value.uri;
              final requested = uri.path == '/workspace'
                  ? uri.queryParameters['from']
                  : uri.path;
              return requested != null && _workspace.allowed(requested)
                  ? requested
                  : _workspace.defaultPath;
            },
            child: child!,
          ),
        ),
      ),
    ),
  );
}
