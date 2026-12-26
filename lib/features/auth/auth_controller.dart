import '../offline/offline_store.dart';

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/network/api_client.dart';
import '../../core/l10n/language_store.dart';
import 'auth_session.dart';

enum AuthStatus { restoring, signedOut, signedIn, restoreFailed }

class AuthController extends ChangeNotifier {
  final ApiClient api;
  AuthStatus status = AuthStatus.restoring;
  AuthSession? session;
  String? error;
  String? notice;
  Map<String, String> fieldErrors = {};
  bool busy = false;
  final LanguageStore? languageStore;
  final language = ValueNotifier(false);
  bool get myanmar => language.value;
  bool _languageReady = false;
  // Only available during the successful restore notification. Never reuse
  // a speculative response on a later login, offline grant or account switch.
  Future<Object?>? restoringConfig;
  final bool preloadConfig;
  Future<void> _languageWrites = Future.value();
  bool _remember = true;
  bool _disposed = false;
  bool _clearingIdentity = false;
  int _generation = 0;
  Future<void> _storageWork = Future.value();
  Future<void> _withStorage(Future<void> Function() action) {
    final next = _storageWork.then((_) => action());
    _storageWork = next.catchError((_) {});
    return next;
  }

  final OfflineStore? offlineStore;
  Row? offlineConfig;
  Row? restoringCatalog;
  bool get offline => offlineConfig != null && session != null;
  void disconnected(Row config) {
    if (offline || session == null) return;
    offlineConfig = config;
    _emit();
  }

  AuthController(
    this.api, {
    this.offlineStore,
    this.languageStore,
    this.preloadConfig = false,
  }) {
    api.onUnauthorized = _expired;
  }

  void _emit() {
    if (!_disposed) notifyListeners();
  }

  void toggleLanguage() => setLanguage(myanmar ? 'en' : 'my');

  void setLanguage(String code) {
    if (_disposed || !const {'en', 'my'}.contains(code)) return;
    _languageReady = true;
    if (myanmar == (code == 'my')) return;
    language.value = code == 'my';
    final store = languageStore;
    if (store != null) {
      _languageWrites = _languageWrites
          .then((_) => store.write(code))
          .catchError((Object _) {});
    }
    _emit();
  }

  void clearErrors() {
    error = null;
    fieldErrors = {};
    notice = null;
    _emit();
  }

  void clearFieldError(String name) {
    if (fieldErrors.containsKey(name)) {
      fieldErrors = Map.of(fieldErrors)..remove(name);
      _emit();
    }
  }

  void forgetOfflineAccess() {
    final store = offlineStore;
    if (store != null) {
      unawaited(store.saveGrant(null).catchError((Object _) {}));
    }
  }

  void _expired() {
    forgetOfflineAccess();
    ++_generation;
    offlineConfig = null;
    session = null;
    busy = false;
    status = AuthStatus.signedOut;
    error = null;
    fieldErrors = {};
    notice = 'Your session has expired. Please sign in again.';
    _emit();
  }

  Future<void> restore() async {
    final generation = ++_generation;
    status = AuthStatus.restoring;
    error = null;
    _emit();
    try {
      final tokenRead = api.tokens.read()..ignore();
      if (!_languageReady && languageStore != null) {
        try {
          final code = await languageStore!.read();
          if (_disposed || generation != _generation) return;
          if (!_languageReady && code == 'my') {
            language.value = true;
            _emit();
          }
        } catch (_) {
          /* The locale preference must never block sign-in. */
        }
        _languageReady = true;
      }
      final token = await tokenRead;
      if (generation != _generation || _disposed) return;
      if (token == null || token.isEmpty) {
        status = AuthStatus.signedOut;
        _emit();
        return;
      }
      Object? payload;
      final me = api.request('/auth/me', accessToken: token);
      final config = preloadConfig
          ? api.request('/app-config', accessToken: token)
          : null;
      // If authentication fails, the parallel response is discarded.
      config?.ignore();
      try {
        payload = await me;
        offlineConfig = null;
      } catch (e) {
        if (!connectionFailure(e) || offlineStore == null) rethrow;
        final cached = await offlineStore!.restore(api, token);
        if (cached == null) {
          throw const ApiException(
            'This device has no authorized offline catalog. Reconnect to download products.',
          );
        }
        if (generation != _generation || _disposed) return;
        offlineConfig = cached['config'] as Row;
        payload = cached['session'];
        restoringCatalog = cached['catalog'] as Row?;
      }
      if (generation != _generation || _disposed) return;
      session = AuthSession.fromPayload(payload);
      status = AuthStatus.signedIn;
      restoringConfig = offline ? null : config;
    } catch (failure) {
      if (generation != _generation || _disposed) return;
      if (failure is ApiException && failure.status == 401) {
        status = AuthStatus.signedOut;
      } else {
        status = AuthStatus.restoreFailed;
        error = failure is ApiException
            ? failure.message
            : 'Unable to open your secure session. Please try again.';
      }
    }
    _emit();
    restoringConfig = null;
    restoringCatalog = null;
  }

  Future<bool> login(String email, String password, {required bool remember}) =>
      _authenticate('/auth/login', {
        'email': email.trim().toLowerCase(),
        'password': password,
        'remember': remember,
      }, persist: remember);
  Future<bool> signup({
    required String businessName,
    required String ownerName,
    required String email,
    required String password,
    required String confirmation,
  }) => _authenticate('/auth/register', {
    'business_name': businessName.trim(),
    'owner_name': ownerName.trim(),
    'email': email.trim().toLowerCase(),
    'password': password,
    'password_confirmation': confirmation,
  }, persist: true);

  Future<bool> _authenticate(
    String path,
    Map<String, dynamic> body, {
    required bool persist,
  }) async {
    if (busy ||
        status == AuthStatus.signedIn ||
        status == AuthStatus.restoring) {
      return false;
    }
    final generation = ++_generation;
    busy = true;
    error = null;
    fieldErrors = {};
    notice = null;
    _emit();
    String? issuedToken;
    try {
      final payload = await api.request(
        path,
        method: 'POST',
        body: body,
        authenticated: false,
      );
      if (payload is Map && payload['access_token'] is String) {
        issuedToken = payload['access_token'] as String;
      }
      if (generation != _generation || _disposed) {
        _revoke(issuedToken);
        return false;
      }
      final next = AuthSession.fromPayload(payload);
      if (issuedToken == null || issuedToken.isEmpty) {
        throw const ApiException(
          'The server did not provide a secure access token.',
        );
      }
      try {
        await _withStorage(() async {
          if (generation != _generation || _disposed) return;
          await api.tokens.write(issuedToken!, persist: persist);
          _remember = persist;
          if ((generation != _generation || _disposed) &&
              await api.tokens.read() == issuedToken) {
            await api.tokens.clear();
          }
        });
      } catch (_) {
        try {
          await _withStorage(api.tokens.clear);
        } catch (_) {
          /* Keep account data gated. */
        }
        throw const ApiException(
          'Unable to save your secure session. Please try again.',
        );
      }
      if (generation != _generation || _disposed) {
        _revoke(issuedToken);
        return false;
      }
      session = next;
      status = AuthStatus.signedIn;
      busy = false;
      _emit();
      return true;
    } catch (failure) {
      _revoke(issuedToken);
      if (generation == _generation && !_disposed) {
        if (failure is ApiException) {
          final errors = failure.payload?['errors'];
          if (errors is Map) {
            fieldErrors = errors.map(
              (key, value) => MapEntry(
                key.toString(),
                value is List && value.isNotEmpty
                    ? value.first.toString()
                    : value.toString(),
              ),
            );
          }
          error = failure.message;
        } else {
          error = 'Unable to sign in. Please try again.';
        }
        busy = false;
        _emit();
      }
      return false;
    }
  }

  Future<void> updateProfile(Map<String, dynamic> body) async {
    final generation = _generation;
    final payload = await api.request(
      '/auth/profile',
      method: 'PUT',
      body: body,
    );
    if (_disposed || generation != _generation) return;
    final next = AuthSession.fromPayload(payload);
    if (next.user['id'] != session?.user['id'] ||
        next.business['id'] != session?.business['id']) {
      throw const ApiException('Invalid account response.');
    }
    final token = (payload as Map)['access_token'];
    if (token is String && token.isNotEmpty) {
      await _withStorage(() async {
        if (!_disposed && generation == _generation) {
          await api.tokens.write(token, persist: _remember);
        }
      });
    }
    if (!_disposed && generation == _generation) {
      session = next;
      _emit();
    }
  }

  Future<void> refreshSession() async {
    if (status != AuthStatus.signedIn) return;
    final generation = _generation;
    try {
      final payload = await api.request('/auth/me');
      if (generation != _generation || _disposed) return;
      session = AuthSession.fromPayload(payload);
      offlineConfig = null;
      error = null;
    } catch (failure) {
      if (generation != _generation || _disposed) return;
      error = failure is ApiException
          ? failure.message
          : 'Unable to refresh your account.';
    }
    _emit();
  }

  Future<void> signOut({bool accountDeleted = false}) async {
    final previous = session;
    var cleanupFailed = false;
    if (_clearingIdentity) return;
    _clearingIdentity = true;
    final generation = ++_generation;
    String? token;
    try {
      await _withStorage(() async {
        if (!accountDeleted) token = await api.tokens.read();
        await api.tokens.clear();
        if (!accountDeleted) forgetOfflineAccess();
      });
    } catch (_) {
      if (!accountDeleted) {
        _clearingIdentity = false;
        error = 'Unable to clear secure storage. Please try again.';
        _emit();
        return;
      }
      cleanupFailed = true;
    }
    offlineConfig = null;
    session = null;
    status = AuthStatus.signedOut;
    busy = false;
    error = null;
    fieldErrors = {};
    if (accountDeleted && previous != null) {
      try {
        await offlineStore?.saveGrant(null);
      } catch (_) {
        cleanupFailed = true;
      }
      try {
        await offlineStore?.eraseAccount(accountScope(api, previous));
      } catch (_) {
        cleanupFailed = true;
      }
    }
    notice = !accountDeleted
        ? null
        : cleanupFailed
        ? 'Account deleted. Clear app storage on this device to remove remaining local data.'
        : 'Your account has been deleted.';
    _clearingIdentity = false;
    _emit();
    if (token != null) {
      try {
        await api.request('/auth/logout', method: 'POST', accessToken: token);
      } catch (_) {
        if (generation == _generation && !_disposed) {
          notice = 'Signed out on this device. Server sign-out could not be confirmed.';
          _emit();
        }
      }
    }
  }

  void _revoke(String? token) {
    if (token != null) {
      unawaited(
        api
            .request('/auth/logout', method: 'POST', accessToken: token)
            .catchError((_) => null),
      );
    }
  }

  @override
  void dispose() {
    _disposed = true;
    ++_generation;
    api.onUnauthorized = null;
    language.dispose();
    super.dispose();
  }
}
