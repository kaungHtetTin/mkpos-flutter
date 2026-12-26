import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:web/web.dart' as web;

import 'core/storage/token_store.dart';
import 'main.dart' as app;

// Dedicated entry point for app.mkposmyanmar.com. Tablet previews stay in memory.
void main() {
  usePathUrlStrategy();
  app.startApp(tokens: OwnerWebTokens());
}

class OwnerWebTokens implements TokenStore {
  // Use the existing owner origin's key so logout also survives a rollback.
  static const _key = 'mkpos.accessToken';
  String? _active;
  bool _sessionOnly = false;

  @override
  Future<String?> read() async {
    if (_active != null) return _active;
    final session = web.window.sessionStorage.getItem(_key);
    _sessionOnly = session != null;
    return _active = session ?? web.window.localStorage.getItem(_key);
  }

  @override
  Future<void> write(String token, {bool persist = true}) async {
    // A token rotation after refresh must preserve a session-only login.
    _sessionOnly = !persist || (_active != null && _sessionOnly);
    final local = web.window.localStorage;
    final session = web.window.sessionStorage;
    (_sessionOnly ? local : session).removeItem(_key);
    (_sessionOnly ? session : local).setItem(_key, token);
    _active = token;
  }

  @override
  Future<void> clear() async {
    final token = _active;
    _active = null;
    _sessionOnly = false;
    for (final storage in [
      web.window.sessionStorage,
      web.window.localStorage,
    ]) {
      if (storage.getItem(_key) == token) storage.removeItem(_key);
    }
  }
}
