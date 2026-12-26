import '../shop/shop_section.dart';
import '../offline/offline_store.dart' show offlineAuthorized, accountScope;

import 'dart:async';

import '../../core/work_store.dart';

import 'package:flutter/foundation.dart';

import '../../core/network/api_client.dart';
import '../auth/auth_controller.dart';
import 'workspace_modules.dart';
import 'assistant_shortcut.dart';
import 'workspace_preferences.dart';

/// Account-scoped navigation metadata; switching pages never refetches it.
class WorkspaceController extends ChangeNotifier {
  final AuthController auth;
  final assistantShortcut = AssistantShortcut();
  final preferences = WorkspacePreferences();
  Future<void>? _initialPreferences;
  Map<String, dynamic> config = {};
  bool ready = false;
  String? error;
  String? _identity, _serverLanguage;
  String? _sessionPolicy;
  int _generation = 0;
  bool _disposed = false;
  Future<void>? _refresh;
  WorkspaceController(this.auth) {
    auth.addListener(_syncIdentity);
    _syncIdentity();
  }
  String workScope = '';
  final formExits = <String, Future<bool> Function()>{};
  final recentProducts = <String>[];
  void rememberProduct(String query) {
    final q = query.trim();
    if (q.isEmpty || q.length > 100) return;
    recentProducts
      ..remove(q)
      ..insert(0, q);
    if (recentProducts.length > 5) recentProducts.removeLast();
  }

  int _revision = 0;
  String get identity => _identity == null
      ? ''
      : _revision == 0
      ? _identity!
      : '$_identity:$_revision';
  void businessDataReplaced() {
    recentProducts.clear();
    WorkStore.clear(workScope);
    ++_revision;
    _emit();
    unawaited(refresh());
  }

  List<WorkspaceModule> get modules => auth.session == null
      ? []
      : WorkspaceModules.enabled(auth.session!, config)
            .where((m) => !auth.offline || m.id == 'sell' || m.id == 'settings')
            .toList();
  String get defaultPath {
    final available = modules;
    if (available.isEmpty) return '/settings';
    if (!auth.offline) {
      if (preferences.landing == 'overview' && allowed('/reports/overview')) {
        return '/reports/overview';
      }
      final chosen = available
          .where((m) => m.id == preferences.landing)
          .firstOrNull;
      if (chosen != null) return chosen.path;
    }
    return WorkspaceModules.defaultModule(available).path;
  }

  String get logo =>
      ((config['business'] is Map
                  ? config['business']['logo_data_url']
                  : null) ??
              '')
          .toString();
  bool get chatAllowed =>
      modules.any((m) => m.id == 'shop') &&
      (auth.session?.user['role'] == 'owner' ||
          permissions.contains('ecommerce_orders'));
  List get permissions => config['permissions'] is List
      ? config['permissions'] as List
      : auth.session?.data['permissions'] is List
      ? auth.session!.data['permissions'] as List
      : [];
  bool get shopSubscribed =>
      auth.session?.data['subscription']?['is_valid'] != false;

  bool shopAccess(ShopSection section) {
    final owner = auth.session?.user['role'] == 'owner';
    final key = section.permission;
    if (key == 'owner') return owner;
    if (key == 'ecommerce_orders') return owner || permissions.contains(key);
    if (!shopSubscribed) return false;
    if (owner) return true;
    final actions =
        config['action_permissions'] ??
        auth.session?.data['action_permissions'];
    if (actions is List) return actions.contains(key);
    // Older sessions only include module permissions.
    return permissions.contains(key) ||
        permissions.contains(
          const {'publications.view', 'promotions.view'}.contains(key)
              ? 'ecommerce_catalog'
              : 'ecommerce_settings',
        );
  }

  bool allowed(String path) {
    if (path == '/account') return true;
    if (auth.offline &&
        !{
          '/sell',
          '/sell/cart',
          '/sell/checkout',
          '/sell/offline-sales',
          '/settings/printer',
          '/settings',
        }.contains(path)) {
      return false;
    }
    if (path == '/setup' || path == '/shop/setup') {
      return auth.session?.user['role'] == 'owner' &&
          shopSubscribed &&
          (path == '/setup' || modules.any((m) => m.id == 'shop'));
    }
    if (path == '/reports/overview' && auth.session?.user['role'] != 'owner') {
      return false;
    }
    final module = WorkspaceModules.fromPath(path);
    final actions =
        config['action_permissions'] ??
        auth.session?.data['action_permissions'];
    if (module == null) return false;
    return switch (module.id) {
      'barcodes' => modules.any((m) => m.id == 'products'),
      'products' =>
        modules.any((m) => m.id == 'products') &&
            (path != '/products/import' ||
                auth.session?.user['role'] == 'owner' ||
                actions is List && actions.contains('products.import')),
      'offline' => modules.any((m) => m.id == 'sell'),
      'chat' => chatAllowed,
      'shop' =>
        modules.any((m) => m.id == 'shop') &&
            (path == '/shop' || shopAccess(ShopSection.fromPath(path)!)),
      'assistant' =>
        path == '/assistant' || auth.session?.user['role'] == 'owner',
      'access' =>
        auth.session?.user['role'] == 'owner' &&
            modules.any((m) => m.id == 'access'),
      _ => modules.any((m) => m.id == module.id),
    };
  }

  void _emit() {
    if (!_disposed) notifyListeners();
  }

  void _syncIdentity() {
    final session = auth.session;
    final next = auth.status == AuthStatus.signedIn && session != null
        ? '${session.user['id']}:${session.business['id']}'
        : null;
    final policy =
        '${auth.offline}:${session?.user['role']}:${session?.data['permissions']}:${session?.data['subscription']}';
    if (next == _identity) {
      if (next != null && policy != _sessionPolicy) {
        _sessionPolicy = policy;
        if (session != null && !offlineAuthorized(session, config)) {
          auth.forgetOfflineAccess();
        }
        _emit();
      }
      return;
    }
    _sessionPolicy = policy;
    if (workScope.isNotEmpty) WorkStore.clear(workScope);
    recentProducts.clear();
    workScope = next == null ? '' : accountScope(auth.api, session!);
    _identity = next;
    _initialPreferences = preferences.bind(workScope);
    unawaited(assistantShortcut.bind(next));
    ++_generation;
    config = {};
    ready = false;
    error = null;
    _serverLanguage = null;
    _refresh = null;
    _emit();
    if (next != null && auth.offline) {
      config = auth.offlineConfig!;
      ready = true;
      auth.setLanguage(config['language']?.toString() ?? '');
      _emit();
    } else if (next != null) {
      unawaited(_load(_generation, auth.restoringConfig));
    }
  }

  Future<void> _load(int generation, [Future<Object?>? prefetched]) async {
    try {
      final payload = await (prefetched ?? auth.api.request('/app-config'));
      if (generation != _generation || _disposed || _identity == null) return;
      if (payload is! Map<String, dynamic>) {
        throw const ApiException(
          'The server returned invalid workspace settings.',
        );
      }
      config = Map.unmodifiable(payload);
      if (!offlineAuthorized(auth.session!, config)) {
        auth.forgetOfflineAccess();
      }
      error = null;
      final language = config['language'];
      if ((language == 'en' || language == 'my') &&
          language != _serverLanguage) {
        _serverLanguage = language as String;
        auth.setLanguage(_serverLanguage!);
      }
    } catch (failure) {
      if (generation != _generation || _disposed || _identity == null) return;
      error = failure is ApiException
          ? failure.message
          : 'Unable to refresh workspace settings.';
    }
    if (generation != _generation || _disposed || _identity == null) return;
    if (!ready) await _initialPreferences;
    if (generation != _generation || _disposed || _identity == null) return;
    ready = true;
    _emit();
  }

  Future<void> refresh() {
    final generation = _generation;
    return _refresh ??=
        Future.wait<void>([auth.refreshSession(), _load(generation)])
            .then<void>((_) {})
            .whenComplete(() {
              if (generation == _generation) _refresh = null;
            });
  }

  @override
  void dispose() {
    _disposed = true;
    ++_generation;
    assistantShortcut.dispose();
    preferences.dispose();
    auth.removeListener(_syncIdentity);
    super.dispose();
  }
}
