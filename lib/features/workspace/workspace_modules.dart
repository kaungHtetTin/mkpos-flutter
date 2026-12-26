import '../shop/shop_section.dart';
import '../auth/auth_session.dart';

class WorkspaceModule {
  final String id, label, path, icon, description;
  const WorkspaceModule(
    this.id,
    this.label,
    this.path,
    this.icon,
    this.description,
  );
}

abstract final class WorkspaceModules {
  // Same order as MOBILE_MODULES; the drawer uses the section ordering below.
  static const all = [
    WorkspaceModule(
      'shop',
      'My Shop',
      '/shop',
      'store',
      'Online orders and storefront',
    ),
    WorkspaceModule(
      'sell',
      'Sell',
      '/sell',
      'shopping-cart',
      'Fast 3-step checkout',
    ),
    WorkspaceModule(
      'products',
      'Products',
      '/products',
      'package',
      'Inventory and pricing',
    ),
    WorkspaceModule(
      'purchases',
      'Purchases',
      '/purchases',
      'truck',
      'Purchase orders and receiving',
    ),
    WorkspaceModule(
      'sales',
      'Sales',
      '/sales',
      'receipt-text',
      'Sales history and receipts',
    ),
    WorkspaceModule(
      'suppliers',
      'Suppliers',
      '/suppliers',
      'users',
      'Supplier directory',
    ),
    WorkspaceModule(
      'customers',
      'Customers',
      '/customers',
      'user-round',
      'Customer accounts',
    ),
    WorkspaceModule(
      'expenses',
      'Expenses',
      '/expenses',
      'wallet',
      'Business expenses',
    ),
    WorkspaceModule(
      'transactions',
      'Transactions',
      '/transactions',
      'history',
      'Payment history',
    ),
    WorkspaceModule(
      'reports',
      'Reports',
      '/reports',
      'chart-no-axes-column-increasing',
      'Business performance',
    ),
    WorkspaceModule(
      'billing',
      'Billing',
      '/billing',
      'credit-card',
      'Plan and payments',
    ),
    WorkspaceModule(
      'access',
      'Access',
      '/access',
      'shield-check',
      'Staff and permissions',
    ),
    WorkspaceModule(
      'settings',
      'Settings',
      '/settings',
      'settings',
      'Workspace preferences',
    ),
  ];
  static const offline = WorkspaceModule(
    'offline',
    'Offline invoices',
    '/sell/offline-sales',
    'clock-3',
    'Saved invoices and sync status',
  );
  static const tutorials = WorkspaceModule(
    'tutorials',
    'Tutorials',
    '/tutorials',
    'video',
    'Video guides',
  );
  static const assistant = WorkspaceModule(
    'assistant',
    'MKPOS AI assistant',
    '/assistant',
    'bot',
    'MKPOS support',
  );
  static const chat = WorkspaceModule(
    'chat',
    'Shop chat',
    '/shop/chat',
    'message-circle',
    'Shop messages',
  );
  static const barcodes = WorkspaceModule(
    'barcodes',
    'Barcode printing',
    '/barcodes',
    'scan-barcode',
    'Print product labels',
  );
  static const drawerLinks = [barcodes, offline, tutorials, assistant];
  static const auxiliary = [offline, assistant, chat, barcodes];
  static const routes = [...all, ...auxiliary];
  static const sections = {
    'Operations': ['sell', 'products', 'purchases', 'sales', 'shop'],
    'Contacts': ['suppliers', 'customers'],
    'Finance': ['expenses', 'transactions', 'reports'],
    'Administration': ['billing', 'access', 'settings'],
  };
  static const bottom = ['sell', 'products', 'sales', 'shop', 'reports'];
  static WorkspaceModule byId(String id) =>
      routes.firstWhere((module) => module.id == id);
  static WorkspaceModule? fromPath(String path) {
    if (RegExp(r'^/shop/chat/[a-fA-F0-9-]{36}$').hasMatch(path)) return chat;
    if (path.startsWith('/shop/') &&
        path != chat.path &&
        ShopSection.fromPath(path) != null) {
      return byId('shop');
    }
    if (RegExp(
      r'^/assistant/(?:actions/[A-Fa-f0-9-]{36}|error-report-requests/\d+)$',
    ).hasMatch(path)) {
      return assistant;
    }
    if (RegExp(
      r'^/settings/(account|shop|timezone|receipt|barcode|printer|payments|prices(/new|/[^/]+/edit)?|security|data(/restore|/reset)?|language|appearance|about)$',
    ).hasMatch(path)) {
      return byId('settings');
    }
    if (RegExp(r'^/billing/request/\d+$').hasMatch(path)) {
      return byId('billing');
    }
    if (RegExp(r'^/access/(?:(roles|staff)/(new|\d+/edit)|staff/\d+/password)$')
        .hasMatch(path)) {
      return byId('access');
    }
    if (RegExp(r'^/expenses/(new|\d+/edit)$').hasMatch(path)) {
      return byId('expenses');
    }
    if (RegExp(r'^/transactions/(payments|supplier-payments)/\d+/edit$')
        .hasMatch(path)) {
      return byId('transactions');
    }
    if (path == '/reports/overview' || path == '/reports/product-sales') {
      return byId('reports');
    }
    final contact = RegExp(
      r'^/(customers|suppliers)/(?:new|\d+(?:/edit|/payments/(?:new|\d+/edit))?)$',
    ).firstMatch(path);
    if (contact != null) return byId(contact[1]!);
    if (RegExp(r'^/sales/\d+(?:/edit)?$').hasMatch(path)) return byId('sales');
    if (RegExp(r'^/purchases/(?:new|supplier/new|\d+(?:/edit)?)$')
        .hasMatch(path)) {
      return byId('purchases');
    }
    if (path == '/products/import' ||
        RegExp(r'^/products/barcodes/\d+$').hasMatch(path)) {
      return byId('products');
    }
    if (RegExp(r'^/products/(?:new|\d+(?:/(?:edit|stock))?)$').hasMatch(path)) {
      return byId('products');
    }
    if (const {
      '/sell/cart',
      '/sell/checkout',
      '/sell/customer/new',
    }.contains(path)) {
      return byId('sell');
    }
    for (final module in routes.reversed) {
      if (module.path == path) return module;
    }
    return null;
  }

  static List<WorkspaceModule> enabled(
    AuthSession session,
    Map<String, dynamic> config,
  ) {
    final configured = config['enabled_modules'];
    final configuredIds = configured is List && configured.isNotEmpty
        ? configured
        : all.map((m) => m.id).toList();
    final raw = config['permissions'] is List
        ? config['permissions']
        : session.data['permissions'];
    final permissions = raw is List && raw.isNotEmpty
        ? raw
        : session.user['role'].toString().toLowerCase() == 'owner'
        ? all.map((m) => m.id).toList()
        : const [];
    final result = all
        .where(
          (m) =>
              m.id == 'settings' ||
              ((m.id != 'access' || session.user['role'] == 'owner') &&
                  permissions.contains(m.id) &&
                  (m.id == 'access' || configuredIds.contains(m.id))),
        )
        .toList();
    final subscription = session.data['subscription'];
    if (subscription is Map &&
        subscription['is_valid'] != true &&
        !result.any((m) => m.id == 'billing')) {
      result.add(byId('billing'));
    }
    return result;
  }

  static WorkspaceModule defaultModule(List<WorkspaceModule> modules) =>
      modules.firstWhere(
        (m) => m.id == 'sell',
        orElse: () => modules.firstWhere(
          (m) => m.id == 'products',
          orElse: () => modules.first,
        ),
      );
}
