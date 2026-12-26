import 'package:mkpos_mobile/features/workspace/assistant_shortcut.dart';
import 'package:mkpos_mobile/core/ui/navigation_icon.dart';
import 'package:mkpos_mobile/features/shop/shop_menu.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:mkpos_mobile/features/offline/offline_store.dart'
    show OfflineStore;
import 'package:mkpos_mobile/features/admin/admin.dart';
import 'package:mkpos_mobile/features/transactions/transactions.dart'
    show SalesHistory, ContactDirectory, FinanceScreen;
import 'package:mkpos_mobile/features/purchases/purchases.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:ui' show SemanticsAction;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mkpos_mobile/app.dart';
import 'package:mkpos_mobile/core/config/app_config.dart';
import 'package:mkpos_mobile/core/network/api_client.dart';
import 'package:mkpos_mobile/core/storage/token_store.dart';
import 'package:mkpos_mobile/core/theme/navigation_theme.dart';
import 'package:mkpos_mobile/features/auth/auth_controller.dart';
import 'package:mkpos_mobile/features/auth/auth_session.dart';
import 'package:mkpos_mobile/features/auth/auth_screen.dart';
import 'package:mkpos_mobile/features/workspace/module_placeholder.dart';
import 'package:mkpos_mobile/features/settings/settings.dart';
import 'package:mkpos_mobile/features/inventory/inventory_index.dart';
import 'package:mkpos_mobile/features/inventory/inventory_form.dart';
import 'package:mkpos_mobile/features/inventory/inventory_photo.dart';
import 'package:mkpos_mobile/features/sell/sell_products_screen.dart';
import 'package:mkpos_mobile/features/workspace/workspace_controller.dart';
import 'package:mkpos_mobile/features/workspace/workspace_modules.dart';
import 'package:mkpos_mobile/features/workspace/workspace_shell.dart';
import 'package:mkpos_mobile/features/workspace/workspace_bottom_bar.dart';

Map<String, dynamic> session({
  String role = 'owner',
  List<String> permissions = const [],
  bool valid = true,
  int user = 1,
}) => {
  'user': {
    'id': user,
    'name': 'Alex Morgan',
    'email': 'test@example.com',
    'role': role,
  },
  'business': {'id': 9, 'name': 'Evergreen Market'},
  'permissions': permissions,
  'role_name': role,
  'subscription': {'is_valid': valid, 'access_type': 'paid'},
};
http.Response response(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status);

class Harness {
  final requests = <http.Request>[];
  final businessRequests = <http.Request>[];
  // Independent badge polls are not page loads or writes.
  final chatBadgeRequests = <http.Request>[];
  late ApiClient api;
  Map<String, dynamic> metadata, account;
  bool networkDown = false;
  bool configOffline = false, expired = false;
  Harness({
    Future<http.Response> Function(http.Request)? setupHandler,
    Future<http.Response> Function(http.Request)? sellHandler,
    String role = 'owner',
    List<String> permissions = const [],
    List<String> configured = const [],
    String language = 'en',
    bool valid = true,
  }) : metadata = {
         'enabled_modules': configured,
         'permissions': permissions,
         'language': language,
       },
       account = session(role: role, permissions: permissions, valid: valid) {
    api = ApiClient(
      config: AppConfig(),
      tokens: MemoryTokenStore(),
      client: MockClient((request) async {
        if (networkDown) throw http.ClientException('offline');
        final path = request.url.path;
        if (path.endsWith('/business-setup') ||
            path.endsWith('/business-setup/product')) {
          if (setupHandler != null) return setupHandler(request);
          return response({
            'progress': null,
            'basics': {
              'name': 'Demo',
              'currency': 'Ks',
              'timezone': 'Asia/Yangon',
            },
            'payment_methods': ['Cash'],
            'product_count': 1,
          });
        }
        if (setupHandler != null &&
            path.contains('/shop-admin/') &&
            !path.endsWith('/chat/unread')) {
          return setupHandler(request);
        }
        if (request.url.path.endsWith('/health')) return response({'ok': true});
        if ([
          '/shop-admin/',
          '/ai-assistant',
          '/subscription',
          '/contact-settings',
          '/data/',
          '/auth/profile',
          '/auth/deletion-request',
          '/auth/account-deletion/',
          '/roles',
          '/staff',
          '/products',
          '/product-imports',
          '/purchases',
          '/reports/',
          '/expenses',
          '/suppliers',
          '/price-types',
          '/categories',
          '/settings',
          '/customers',
          '/operation-status/',
          '/customer-payments',
          '/supplier-payments',
          '/sales',
        ].any((p) => request.url.path.contains(p))) {
          if (request.method == 'GET' &&
              request.url.path.endsWith('/shop-admin/chat/unread')) {
            chatBadgeRequests.add(request);
          } else {
            businessRequests.add(request);
          }
          if (sellHandler != null) return sellHandler(request);
          if (request.url.path.endsWith('/ai-assistant/config')) {
            return response({
              'enabled': true,
              'configured': true,
              'storage_ready': true,
            });
          }
          if (request.url.path.endsWith('/price-types')) {
            return response({
              'items': ['Retail', 'Wholesale', 'Credit'],
              'rules': [],
            });
          }
          if (request.url.path.endsWith('/categories')) return response([]);
          if (request.url.path.endsWith('/settings')) return response({});
          return response({'items': [], 'total': 0});
        }
        requests.add(request);
        if (expired) return response({'message': 'Unauthenticated.'}, 401);
        if (request.url.path.endsWith('/app-config')) {
          if (configOffline) throw http.ClientException('offline');
          return response(metadata);
        }
        if (request.url.path.endsWith('/auth/me') ||
            request.url.path.endsWith('/auth/login')) {
          return response({
            ...account,
            if (request.method == 'POST') 'access_token': 'fixture',
          });
        }
        if (request.url.path.endsWith('/auth/logout')) {
          return response({'ok': true});
        }
        throw StateError('Unexpected endpoint ${request.url.path}');
      }),
    );
    addTearDown(api.close);
  }
  Future<void> launch(
    WidgetTester tester, {
    double width = 393,
    double height = 850,
    double scale = 1,
    bool dark = false,
    String? initialPath,
    InventoryPhotoPicker? photoPicker,
    OfflineStore? offlineStore,
  }) async {
    tester.view.physicalSize = Size(width, height);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    tester.platformDispatcher.platformBrightnessTestValue = dark
        ? Brightness.dark
        : Brightness.light;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await api.tokens.write('fixture');
    if (initialPath != null) {
      tester.platformDispatcher.defaultRouteNameTestValue = initialPath;
      addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);
    }
    final app = MkposApp(
      config: AppConfig(),
      api: api,
      inventoryPhotoPicker: photoPicker,
      offlineStore: offlineStore,
    );
    await tester.pumpWidget(
      RepaintBoundary(key: const ValueKey('ui-audit-root'), child: app),
    );
    await tester.pumpAndSettle();
  }
}

String route(WidgetTester tester) =>
    GoRouter.of(tester.element(find.byType(WorkspaceShell)))
        .routeInformationProvider
        .value
        .uri
        .path;
Future<void> openDrawer(WidgetTester tester) async {
  final button = find.byTooltip('Open app menu').evaluate().isNotEmpty
      ? find.byTooltip('Open app menu')
      : find.byTooltip('အက်ပ် မီနူးဖွင့်ရန်');
  await tester.tap(button);
  await tester.pumpAndSettle();
}

Future<void> drawerTo(WidgetTester tester, String id) async {
  if (find.byKey(const ValueKey('workspace-sidebar')).evaluate().isEmpty) {
    await openDrawer(tester);
  }
  final target = find.byKey(ValueKey('drawer-$id'));
  if (target.hitTestable().evaluate().isEmpty) {
    await tester.ensureVisible(target);
  }
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> bottomTo(WidgetTester tester, String id) async {
  if (find.byType(WorkspaceBottomBar).evaluate().isEmpty) {
    return drawerTo(tester, id);
  }
  await tester.tap(find.byKey(ValueKey('bottom-$id')));
  await tester.pumpAndSettle();
}

ScaffoldState scaffold(WidgetTester tester) => tester.state<ScaffoldState>(
  find
      .descendant(
        of: find.byType(WorkspaceShell),
        matching: find.byType(Scaffold),
      )
      .first,
);

void main() {
  testWidgets('Myanmar Sell and Sales tabs have distinct labels and routes', (
    t,
  ) async {
    await Harness(language: 'my').launch(t, width: 320, height: 568);
    final bar = find.byType(WorkspaceBottomBar);
    expect(
      find.descendant(of: bar, matching: find.text('ရောင်း')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: bar, matching: find.text('အရောင်း')),
      findsOneWidget,
    );
    await bottomTo(t, 'sales');
    expect(route(t), '/sales');
    await bottomTo(t, 'sell');
    expect(route(t), '/sell');
  });
  test(
    'module availability matches Capacitor owner/staff/config exceptions',
    () {
      final owner = AuthSession.fromPayload(session());
      expect(
        WorkspaceModules.enabled(owner, {}).map((m) => m.id),
        WorkspaceModules.all.map((m) => m.id),
      );
      final staff = AuthSession.fromPayload(session(role: 'staff'));
      expect(
        WorkspaceModules.enabled(staff, {
          'permissions': ['access'],
        }).map((m) => m.id),
        ['settings'],
      );
      expect(WorkspaceModules.enabled(staff, {}).map((m) => m.id), [
        'settings',
      ]);
      final limited = WorkspaceModules.enabled(owner, {
        'permissions': ['products', 'access'],
        'enabled_modules': ['sell'],
      });
      expect(limited.map((m) => m.id), ['access', 'settings']);
      expect(
        WorkspaceModules.defaultModule(
          WorkspaceModules.enabled(owner, {
            'permissions': ['products', 'reports'],
          }),
        ).id,
        'products',
      );
    },
  );
  test('expired subscription retains Billing recovery destination', () {
    final staff = AuthSession.fromPayload(session(role: 'staff', valid: false));
    expect(WorkspaceModules.enabled(staff, {}).map((m) => m.id), [
      'settings',
      'billing',
    ]);
  });
  testWidgets(
    'all drawer destinations and five bottom tabs open their routes',
    (tester) async {
      final harness = Harness();
      await harness.launch(tester);
      expect(route(tester), '/sell');
      expect(
        tester
            .widget<WorkspaceBottomBar>(find.byType(WorkspaceBottomBar))
            .activeId,
        'sell',
      );
      expect(WorkspaceModules.bottom, [
        'sell',
        'products',
        'sales',
        'shop',
        'reports',
      ]);
      for (final module in WorkspaceModules.all) {
        await drawerTo(tester, module.id);
        expect(route(tester), module.path);
        if (module.id == 'sell') {
          expect(find.byType(SellProductsScreen), findsOneWidget);
        } else if (module.id == 'products') {
          expect(find.byType(InventoryIndex), findsOneWidget);
        } else if (module.id == 'sales') {
          expect(find.byType(SalesHistory), findsOneWidget);
        } else if (module.id == 'purchases') {
          expect(find.byType(PurchaseHistory), findsOneWidget);
        } else if (const {
          'reports',
          'expenses',
          'transactions',
        }.contains(module.id)) {
          expect(find.byType(FinanceScreen), findsOneWidget);
        } else if (module.id == 'shop') {
          expect(find.byType(ShopMenuPage), findsOneWidget);
        } else if (module.id == 'settings') {
          expect(find.byType(SettingsPage), findsOneWidget);
        } else if (module.id == 'billing' || module.id == 'access') {
          expect(find.byType(AdminPage), findsOneWidget);
        } else if (module.id == 'customers' || module.id == 'suppliers') {
          expect(find.byType(ContactDirectory), findsOneWidget);
        } else {
          expect(
            tester
                .widget<ModulePlaceholder>(find.byType(ModulePlaceholder))
                .module
                .id,
            module.id,
          );
        }
        expect(scaffold(tester).isDrawerOpen, isFalse);
      }
      for (final id in WorkspaceModules.bottom) {
        await bottomTo(tester, id);
        expect(route(tester), WorkspaceModules.byId(id).path);
        final icons = tester.widgetList<MkNavigationIcon>(
          find.descendant(
            of: find.byType(WorkspaceBottomBar),
            matching: find.byType(MkNavigationIcon),
          ),
        );
        expect(icons.map((icon) => icon.glyph), [
          MkNavGlyph.sell,
          MkNavGlyph.products,
          MkNavGlyph.sales,
          MkNavGlyph.shop,
          MkNavGlyph.reports,
        ]);
        expect(
          icons.singleWhere((icon) => icon.selected).glyph,
          MkNavGlyph.destination(id),
        );
      }
      expect(harness.requests.length, 2); // Only initial session + app config.
    },
  );
  testWidgets(
    'drawer closes via Close, scrim, Escape and device Back without navigation',
    (tester) async {
      final harness = Harness();
      await harness.launch(tester);
      await openDrawer(tester);
      expect(scaffold(tester).isDrawerOpen, isTrue);
      expect(
        tester.getSize(find.byType(Drawer)).width,
        closeTo(393 * .79, .01),
      );
      expect(find.text('MKPOS Plus', findRichText: true), findsOneWidget);
      expect(
        tester.getSize(find.byTooltip('Close navigation')),
        const Size.square(48),
      );
      await tester.tap(find.byTooltip('Close navigation'));
      await tester.pumpAndSettle();
      expect(scaffold(tester).isDrawerOpen, isFalse);
      await openDrawer(tester);
      final rect = tester.getRect(find.byType(Drawer));
      await tester.tapAt(Offset(rect.right + 10, rect.center.dy));
      await tester.pumpAndSettle();
      expect(scaffold(tester).isDrawerOpen, isFalse);
      await openDrawer(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(scaffold(tester).isDrawerOpen, isFalse);
      await openDrawer(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(scaffold(tester).isDrawerOpen, isFalse);
      expect(route(tester), '/sell');
      expect(harness.requests.length, 2);
    },
  );
  testWidgets(
    'header and bottom remain mounted; branch element and history survive Back',
    (tester) async {
      final harness = Harness();
      await harness.launch(tester);
      final header = tester.element(
        find.byKey(const ValueKey('workspace-header')),
      );
      final bottom = tester.element(find.byType(WorkspaceBottomBar));
      await bottomTo(tester, 'products');
      final source = tester.element(find.byType(InventoryIndex));
      await bottomTo(tester, 'reports');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(route(tester), '/products');
      expect(tester.element(find.byType(InventoryIndex)), same(source));
      expect(
        tester.element(find.byKey(const ValueKey('workspace-header'))),
        same(header),
      );
      expect(tester.element(find.byType(WorkspaceBottomBar)), same(bottom));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(route(tester), '/sell');
      await bottomTo(tester, 'products');
      await bottomTo(tester, 'sell');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(route(tester), '/sell');
      expect(harness.requests.length, 2);
    },
  );
  testWidgets('Sales scroll survives switching branches and Back', (
    tester,
  ) async {
    final harness = Harness();
    await harness.launch(tester, width: 320, height: 500, scale: 2);
    await bottomTo(tester, 'sales');
    final scroll = tester.state<ScrollableState>(
      find
          .descendant(
            of: find.byKey(const PageStorageKey('sales-history')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(scroll.position.maxScrollExtent, greaterThan(0));
    scroll.position.jumpTo(scroll.position.maxScrollExtent);
    await tester.pump();
    final offset = scroll.position.pixels;
    await bottomTo(tester, 'reports');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(route(tester), '/sales');
    expect(scroll.position.pixels, offset);
    expect(harness.requests.length, 2);
  });
  testWidgets(
    'staff visibility, direct-route guard and fallback match permissions',
    (tester) async {
      final harness = Harness(
        role: 'staff',
        permissions: ['products', 'reports'],
        configured: ['products', 'reports'],
      );
      await harness.launch(tester);
      expect(route(tester), '/products');
      expect(find.byKey(const ValueKey('bottom-sell')), findsNothing);
      expect(find.byKey(const ValueKey('bottom-shop')), findsNothing);
      await openDrawer(tester);
      expect(find.byKey(const ValueKey('drawer-access')), findsNothing);
      expect(find.byKey(const ValueKey('drawer-settings')), findsOneWidget);
      await tester.tap(find.byTooltip('Close navigation'));
      await tester.pumpAndSettle();
      final router = GoRouter.of(tester.element(find.byType(WorkspaceShell)));
      router.go('/access');
      await tester.pumpAndSettle();
      expect(route(tester), '/products');
      router.go('/sell');
      await tester.pumpAndSettle();
      expect(route(tester), '/products');
    },
  );
  testWidgets('Orb snaps, remembers its position and hides with the keyboard', (
    t,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    await Harness().launch(t);
    final orb = find.byKey(const ValueKey('wyne-wyne-orb'));
    final start = t.getCenter(orb);
    expect(start.dx, greaterThan(300));
    expect(t.getSize(orb), const Size.square(48));
    await t.drag(orb, const Offset(-255, -130));
    await t.pumpAndSettle();
    final moved = t.getCenter(orb);
    expect(moved.dx, lessThan(50));
    expect(moved.dy, lessThan(start.dy));
    expect(route(t), '/sell');
    await bottomTo(t, 'products');
    expect(t.getCenter(orb), moved);
    addTearDown(t.view.resetViewInsets);
    t.view.viewInsets = const FakeViewPadding(bottom: 240);
    await t.pumpAndSettle();
    expect(orb, findsNothing);
    t.view.resetViewInsets();
    await t.pumpAndSettle();
    expect(t.getCenter(orb), moved);
    await t.tap(orb);
    await t.pumpAndSettle();
    expect(route(t), '/assistant');
    expect(orb, findsNothing);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(route(t), '/products');
    expect(t.getCenter(orb), moved);
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets('Orb leaves the product selection action tappable', (t) async {
    FlutterSecureStorage.setMockInitialValues({});
    await Harness().launch(t);
    await bottomTo(t, 'products');
    final orb = find.byKey(const ValueKey('wyne-wyne-orb'));
    final select = find.byTooltip('Select products');
    final shell = t.widget<WorkspaceShell>(find.byType(WorkspaceShell));
    final prefs = shell.workspace.assistantShortcut;
    final y = (t.getCenter(select).dy - t.getCenter(orb).dy);
    await t.drag(orb, Offset(0, y));
    await t.pumpAndSettle();
    final saved = prefs.heightFraction;
    expect(t.getRect(orb).overlaps(t.getRect(select)), isFalse);
    await t.tap(select);
    await t.pumpAndSettle();
    expect(find.byTooltip('Done selecting'), findsOneWidget);
    expect(prefs.heightFraction, saved);
    FlutterSecureStorage.setMockInitialValues({});
  });

  test('Assistant shortcut restores per business and user', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final prefs = AssistantShortcut();
    await prefs.bind('1:2');
    expect(await prefs.move(false, .32), isTrue);
    expect(await prefs.select(AssistantPlacement.hidden), isTrue);
    await prefs.bind('2:2');
    expect(prefs.right, isTrue);
    expect(prefs.placement, AssistantPlacement.floating);
    await prefs.bind('1:2');
    expect(prefs.right, isFalse);
    expect(prefs.heightFraction, .32);
    expect(prefs.placement, AssistantPlacement.hidden);
    prefs.dispose();
  });

  testWidgets(
    'secondary actions and header Back return to source, without refetch',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({});
      final harness = Harness();
      await harness.launch(tester);
      final source = tester.element(find.byType(SellProductsScreen));
      await drawerTo(tester, 'offline');
      expect(find.byTooltip('Shop chat'), findsOneWidget);
      expect(find.byTooltip('MKPOS AI assistant'), findsOneWidget);
      await tester.tap(find.byTooltip('Back to workspace'));
      await tester.pumpAndSettle();
      for (final entry in [
        ('MKPOS AI assistant', '/assistant'),
        ('Shop chat', '/shop/chat'),
      ]) {
        await tester.tap(find.byTooltip(entry.$1));
        await tester.pumpAndSettle();
        expect(route(tester), entry.$2);
        await tester.tap(find.byTooltip('Back to workspace'));
        await tester.pumpAndSettle();
        expect(route(tester), '/sell');
        expect(tester.element(find.byType(SellProductsScreen)), same(source));
      }
      expect(route(tester), '/sell');
      expect(harness.requests.length, 2);
    },
  );
  testWidgets(
    'Tutorials opens the public site externally and retains the current screen',
    (tester) async {
      const channel = MethodChannel('plugins.flutter.io/url_launcher');
      final messenger = tester.binding.defaultBinaryMessenger;
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return calls.length == 1;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final harness = Harness(role: 'staff', permissions: ['sell']);
      await harness.launch(tester);
      final source = tester.element(find.byType(SellProductsScreen));
      final search = find.byKey(const ValueKey('sell-search'));
      await tester.enterText(search, 'green tea');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      final before = harness.businessRequests.length;
      await drawerTo(tester, 'tutorials');
      expect(calls.single.method, 'launch');
      expect(
        calls.single.arguments['url'],
        'https://www.mkposmyanmar.com/public/tutorials',
      );
      expect(calls.single.arguments['useWebView'], isFalse);
      expect(calls.single.arguments['useSafariVC'], isFalse);
      expect(scaffold(tester).isDrawerOpen, isFalse);
      expect(route(tester), '/sell');
      expect(tester.element(find.byType(SellProductsScreen)), same(source));
      expect(find.text('green tea'), findsOneWidget);
      expect(harness.businessRequests, hasLength(before));
      await drawerTo(tester, 'tutorials');
      expect(calls, hasLength(2));
      expect(
        find.text('Could not open Tutorials in your browser.'),
        findsOneWidget,
      );
      expect(route(tester), '/sell');
      expect(find.text('green tea'), findsOneWidget);
    },
  );
  testWidgets(
    'language switches in drawer and updates labels without changing selected route',
    (tester) async {
      final harness = Harness();
      await harness.launch(tester);
      await bottomTo(tester, 'products');
      await openDrawer(tester);
      await tester.tap(find.text('မြန်မာ'));
      await tester.pumpAndSettle();
      expect(find.text('ဘာသာစကား'), findsOneWidget);
      expect(find.byTooltip('အက်ပ် မီနူးဖွင့်ရန်'), findsOneWidget);
      await tester.tap(find.text('EN'));
      await tester.pumpAndSettle();
      expect(find.text('Language'), findsOneWidget);
      expect(route(tester), '/products');
      expect(harness.requests.length, 2);
    },
  );
  testWidgets(
    'refresh updates permissions and redirects revoked route; expiry clears shell',
    (tester) async {
      final harness = Harness();
      await harness.launch(tester);
      await bottomTo(tester, 'reports');
      harness.metadata = {
        'permissions': ['products'],
        'enabled_modules': ['products'],
      };
      unawaited(
        tester
            .state<RefreshIndicatorState>(find.byType(RefreshIndicator))
            .show(),
      );
      await tester.pumpAndSettle();
      expect(route(tester), '/products');
      expect(find.byKey(const ValueKey('bottom-reports')), findsNothing);
      harness.expired = true;
      unawaited(
        tester
            .state<RefreshIndicatorState>(find.byType(RefreshIndicator))
            .show(),
      );
      await tester.pumpAndSettle();
      expect(find.byType(AuthScreen), findsOneWidget);
      expect(find.byType(WorkspaceShell), findsNothing);
      expect(await harness.api.tokens.read(), isNull);
    },
  );
  testWidgets(
    'configuration failure is visible and refresh recovers without changing account',
    (tester) async {
      final harness = Harness();
      harness.configOffline = true;
      await harness.launch(tester);
      expect(route(tester), '/sell');
      expect(find.textContaining('Unable to reach the server'), findsOneWidget);
      harness.configOffline = false;
      unawaited(
        tester
            .state<RefreshIndicatorState>(find.byType(RefreshIndicator))
            .show(),
      );
      await tester.pumpAndSettle();
      expect(route(tester), '/sell');
      expect(find.textContaining('Unable to reach the server'), findsNothing);
    },
  );
  testWidgets(
    'logout discards branch state and a new account receives its own menus',
    (tester) async {
      final harness = Harness();
      await harness.launch(tester);
      await bottomTo(tester, 'reports');
      await openDrawer(tester);
      await tester.tap(find.text('Sign out'));
      await tester.pumpAndSettle();
      expect(find.byType(AuthScreen), findsOneWidget);
      expect(find.byType(ModulePlaceholder), findsNothing);
      harness.account = session(
        role: 'staff',
        permissions: ['products'],
        user: 2,
      );
      harness.metadata = {
        'permissions': ['products'],
      };
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.first, 'staff@example.com');
      await tester.enterText(fields.last, 'password123');
      await tester.tap(find.widgetWithText(FilledButton, 'Login'));
      await tester.pumpAndSettle();
      expect(route(tester), '/products');
      expect(find.byKey(const ValueKey('bottom-reports')), findsNothing);
    },
  );
  testWidgets(
    'Docked navigation preserves the active page and Back across resizing',
    (t) async {
      final app = Harness();
      await app.launch(t, width: 639);
      final sidebar = find.byKey(const ValueKey('workspace-sidebar'));
      expect(sidebar, findsNothing);
      expect(find.byType(WorkspaceBottomBar), findsOneWidget);
      final original = t.state(find.byType(SellProductsScreen));
      await drawerTo(t, 'products');
      expect(route(t), '/products');
      expect(find.byType(WorkspaceBottomBar), findsNothing);
      final products = t.state(find.byType(InventoryIndex));
      await openDrawer(t);
      t.view.physicalSize = const Size(1100, 850);
      await t.pumpAndSettle();
      expect(sidebar, findsOneWidget);
      expect(t.getSize(sidebar).width, 216);
      await t.tap(find.byTooltip('Collapse sidebar'));
      await t.pumpAndSettle();
      expect(t.getSize(sidebar).width, 66);
      await t.tap(find.byTooltip('Expand sidebar'));
      await t.pumpAndSettle();
      expect(t.getSize(sidebar).width, 216);
      expect(t.state(find.byType(InventoryIndex)), same(products));
      expect(find.byTooltip('Close navigation'), findsNothing);
      expect(find.byTooltip('Open app menu'), findsNothing);
      expect(find.byType(WorkspaceBottomBar), findsNothing);
      expect(scaffold(t).isDrawerOpen, isFalse);
      await t.tap(find.byTooltip('Add product'));
      await t.pumpAndSettle();
      expect(find.byType(InventoryForm), findsOneWidget);
      expect(
        t.widget<WorkspaceShell>(find.byType(WorkspaceShell)).path,
        '/products/new',
      );
      expect(sidebar, findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.byType(InventoryIndex), findsOneWidget);
      expect(route(t), '/products');
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(route(t), '/sell');
      expect(t.state(find.byType(SellProductsScreen)), same(original));
      expect(sidebar, findsNothing);
      expect(find.byType(WorkspaceBottomBar), findsOneWidget);
      expect(t.getSize(find.byType(SellProductsScreen)).width, 1100);
      await openDrawer(t);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(scaffold(t).isDrawerOpen, isFalse);
      await bottomTo(t, 'products');
      expect(sidebar, findsOneWidget);
      await drawerTo(t, 'sell');
      expect(t.state(find.byType(SellProductsScreen)), same(original));
      t.view.physicalSize = const Size(393, 850);
      await t.pumpAndSettle();
      expect(sidebar, findsNothing);
      expect(find.byType(WorkspaceBottomBar), findsOneWidget);
      expect(t.state(find.byType(SellProductsScreen)), same(original));
      await drawerTo(t, 'sales');
      expect(route(t), '/sales');
    },
  );
  testWidgets(
    'Workspace tools follow the active route and stay aligned across widths',
    (t) async {
      final h = Harness();
      await h.launch(t, width: 1366);
      final header = find.byKey(const ValueKey('workspace-header'));
      final slot = find.byKey(const ValueKey('workspace-tools'));
      final bar = find.byType(WorkspaceBottomBar);
      final sidebar = find.byKey(const ValueKey('workspace-sidebar'));
      final sizes = <Size>[
        const Size(320, 720),
        const Size(393, 852),
        const Size(599, 900),
        const Size(600, 960),
        const Size(639, 850),
        const Size(640, 850),
        const Size(768, 1024),
        const Size(960, 540),
        const Size(1023, 768),
        const Size(1024, 768),
        const Size(1280, 800),
        const Size(1366, 768),
        const Size(1366, 1024),
        const Size(1440, 900),
        const Size(1920, 1080),
      ];
      for (final sell in [true, false]) {
        if (!sell) await bottomTo(t, 'products');
        final count = h.businessRequests.length;
        for (final size in sizes) {
          t.view.physicalSize = size;
          await t.pumpAndSettle();
          expect(t.takeException(), isNull, reason: '$size sell=$sell');
          final desktop = size.width >= 600;
          expect(bar, sell || !desktop ? findsOneWidget : findsNothing);
          expect(
            sidebar,
            !sell && size.width >= 640 ? findsOneWidget : findsNothing,
          );
          expect(
            slot,
            desktop ? findsOneWidget : findsNothing,
            reason: '$size',
          );
          final field = find.byKey(
            ValueKey(sell ? 'sell-search' : 'inventory-search'),
          );
          expect(field, findsOneWidget);
          if (desktop) {
            expect(t.getRect(header).contains(t.getCenter(field)), isTrue);
            if (!sell) {
              expect(
                t
                    .getRect(header)
                    .contains(t.getCenter(find.byTooltip('Add product'))),
                isTrue,
              );
            }
          }
        }
        expect(h.businessRequests.length, count);
      }
      await t.tap(find.byTooltip('Add product'));
      await t.pumpAndSettle();
      expect(slot, findsNothing);
      expect(find.byType(InventoryForm), findsOneWidget);
      await t.tap(find.byTooltip('Close').first);
      await t.pumpAndSettle();
      expect(route(t), '/products');
      expect(slot, findsOneWidget);
      await drawerTo(t, 'sell');
      expect(
        find.descendant(
          of: header,
          matching: find.byKey(const ValueKey('sell-search')),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Tablet drawer covers the rail from the viewport edge without moving content',
    (t) async {
      final h = Harness();
      await h.launch(t, width: 960, height: 540, initialPath: '/customers');
      final page = find.byType(ContactDirectory);
      final original = t.element(page);
      final rail = find.byKey(const ValueKey('workspace-sidebar'));
      final expand = find.byTooltip('Expand sidebar');
      for (final width in [960.0, 640.0, 768.0, 1023.0]) {
        t.view.physicalSize = Size(width, 540);
        await t.pumpAndSettle();
        final bounds = t.getRect(page);
        expect(bounds.left, t.getSize(rail).width);
        await t.tap(expand);
        await t.pumpAndSettle();
        expect(t.getTopLeft(find.byType(Drawer)).dx, 0);
        expect(expand.hitTestable(), findsNothing);
        expect(t.getRect(page), bounds);
        if (width == 960) {
          await t.tap(find.byTooltip('Close navigation'));
        } else if (width == 640) {
          await t.tapAt(Offset(width - 10, 100));
        } else {
          await t.binding.handlePopRoute();
        }
        await t.pumpAndSettle();
        expect(scaffold(t).isDrawerOpen, isFalse);
        expect(t.element(page), same(original));
        expect(t.getRect(page), bounds);
        expect(expand.hitTestable(), findsOneWidget);
      }
      await t.tap(expand);
      await t.pumpAndSettle();
      await t.tap(
        find.descendant(
          of: find.byType(Drawer),
          matching: find.byKey(const ValueKey('drawer-products')),
        ),
      );
      await t.pumpAndSettle();
      expect(route(t), '/products');
      expect(scaffold(t).isDrawerOpen, isFalse);
      expect(expand.hitTestable(), findsOneWidget);
    },
  );

  testWidgets('Wide staff sidebar only shows permitted destinations', (
    t,
  ) async {
    await Harness(
      role: 'staff',
      permissions: ['products', 'settings'],
    ).launch(t, width: 1280);
    expect(find.byKey(const ValueKey('drawer-products')), findsOneWidget);
    expect(find.byKey(const ValueKey('drawer-sales')), findsNothing);
    expect(find.byType(WorkspaceBottomBar), findsNothing);
    await drawerTo(t, 'settings');
    expect(route(t), '/settings');
    expect(find.byKey(const ValueKey('workspace-sidebar')), findsOneWidget);
  });
  for (final size in [
    const Size(320, 850),
    const Size(768, 1024),
    const Size(1366, 900),
    const Size(900, 420),
  ]) {
    for (final dark in [false, true]) {
      testWidgets('navigation fits $size / $dark / Myanmar at 2x text', (
        tester,
      ) async {
        final harness = Harness(language: 'my');
        await harness.launch(
          tester,
          width: size.width,
          height: size.height,
          scale: 2,
          dark: dark,
        );
        expect(tester.takeException(), isNull);
        expect(find.byType(WorkspaceBottomBar), findsOneWidget);
        expect(find.byKey(const ValueKey('workspace-sidebar')), findsNothing);
        await openDrawer(tester);
        expect(tester.takeException(), isNull);
        expect(
          tester.getSize(find.byType(Drawer)).width,
          lessThanOrEqualTo(MkNavigationStyle.drawerMaxWidth),
        );
      });
    }
  }
  testWidgets(
    'Settings child keeps AI and restricts Chat to staff with order access',
    (t) async {
      final app = Harness(role: 'staff', permissions: ['shop', 'settings']);
      await app.launch(t, initialPath: '/settings/language');
      await t
          .widget<WorkspaceShell>(find.byType(WorkspaceShell))
          .workspace
          .assistantShortcut
          .select(AssistantPlacement.appBar);
      await t.pumpAndSettle();
      expect(find.byTooltip('MKPOS AI assistant'), findsOneWidget);
      expect(find.byTooltip('Shop chat'), findsNothing);
      app.metadata['permissions'] = ['shop', 'settings', 'ecommerce_orders'];
      await t
          .widget<WorkspaceShell>(find.byType(WorkspaceShell))
          .workspace
          .refresh();
      await t.pumpAndSettle();
      expect(find.byTooltip('Shop chat'), findsOneWidget);
      expect(route(t), '/settings/language');
      for (final entry in [
        ('Shop chat', '/shop/chat'),
        ('MKPOS AI assistant', '/assistant'),
      ]) {
        FlutterSecureStorage.setMockInitialValues({});
        final icon = find.byTooltip(entry.$1);
        final glyph = find.descendant(
          of: icon,
          matching: find.byType(MkNavigationIcon),
        );
        Focus.of(t.element(glyph)).requestFocus();
        await t.pump();
        await t.sendKeyEvent(LogicalKeyboardKey.enter);
        await t.pumpAndSettle();
        expect(route(t), entry.$2);
        await t.binding.handlePopRoute();
        await t.pumpAndSettle();
        expect(route(t), '/settings/language');
      }
    },
  );
  for (final path in ['/reports', '/sell/offline-sales']) {
    testWidgets('restores permitted startup deep link $path', (tester) async {
      final harness = Harness();
      await harness.launch(tester, initialPath: path);
      expect(route(tester), path);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(route(tester), '/sell');
      expect(harness.requests.length, 2);
    });
  }
  testWidgets('screen-reader actions activate bottom and drawer destinations', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    try {
      final harness = Harness();
      await harness.launch(tester);
      final bottom = tester.getSemantics(find.bySemanticsLabel('Products'));
      bottom.owner!.performAction(bottom.id, SemanticsAction.tap);
      await tester.pumpAndSettle();
      expect(route(tester), '/products');
      await openDrawer(tester);
      await tester.ensureVisible(find.byKey(const ValueKey('drawer-reports')));
      await tester.pumpAndSettle();
      final reports = tester.getSemantics(
        find.descendant(
          of: find.byType(Drawer),
          matching: find.bySemanticsLabel('Reports'),
        ),
      );
      reports.owner!.performAction(reports.id, SemanticsAction.tap);
      await tester.pumpAndSettle();
      expect(route(tester), '/reports');
      expect(scaffold(tester).isDrawerOpen, isFalse);
      expect(harness.requests.length, 2);
    } finally {
      handle.dispose();
    }
  });
  testWidgets(
    'predictive Back remains framework-handled while tab history exists',
    (tester) async {
      final flags = <bool>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'SystemNavigator.setFrameworkHandlesBack') {
            flags.add(call.arguments as bool);
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      final harness = Harness();
      final previousLifecycle = tester.binding.lifecycleState;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      addTearDown(
        () => tester.binding.handleAppLifecycleStateChanged(
          previousLifecycle ?? AppLifecycleState.detached,
        ),
      );
      await harness.launch(tester);
      expect(flags.last, isFalse);
      await bottomTo(tester, 'products');
      expect(flags.last, isTrue);
      await bottomTo(tester, 'reports');
      expect(flags.last, isTrue);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(route(tester), '/products');
      expect(flags.last, isTrue);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(route(tester), '/sell');
      expect(flags.last, isFalse);
    },
  );
  test('late config cannot repopulate signed-out workspace', () async {
    final pending = Completer<http.Response>();
    final store = MemoryTokenStore();
    await store.write('fixture');
    final api = ApiClient(
      config: AppConfig(),
      tokens: store,
      client: MockClient(
        (request) async => request.url.path.endsWith('/app-config')
            ? pending.future
            : response(session()),
      ),
    );
    final auth = AuthController(api);
    final owner = WorkspaceController(auth);
    await auth.restore();
    await Future<void>.delayed(Duration.zero);
    await auth.signOut();
    pending.complete(
      response({
        'permissions': ['sell'],
        'business': {'logo_data_url': 'old-account'},
      }),
    );
    await Future<void>.delayed(Duration.zero);
    expect(owner.config, isEmpty);
    expect(owner.identity, isEmpty);
    owner.dispose();
    auth.dispose();
    api.close();
  });
}
