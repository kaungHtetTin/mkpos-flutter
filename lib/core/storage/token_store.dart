import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

abstract interface class TokenStore {
  Future<String?> read();
  Future<void> write(String token, {bool persist = true});
  Future<void> clear();
}

class SecureTokenStore implements TokenStore {
  static const _key = 'mkpos.flutter.access-token';
  final FlutterSecureStorage _storage;
  String? _sessionToken;
  SecureTokenStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();
  int _revision = 0;
  @override
  Future<String?> read() async {
    if (_sessionToken != null) return _sessionToken;
    final revision = _revision;
    final token = await _storage.read(key: _key);
    if (revision == _revision) _sessionToken = token;
    return _sessionToken;
  }

  @override
  Future<void> write(String token, {bool persist = true}) async {
    if (persist) {
      await _storage.write(key: _key, value: token);
    } else {
      await _storage.delete(key: _key);
    }
    ++_revision;
    _sessionToken = token;
  }

  @override
  Future<void> clear() async {
    ++_revision;
    _sessionToken = null;
    await _storage.delete(key: _key);
  }
}

// Browser builds are layout previews; avoid persistent browser token storage.
class MemoryTokenStore implements TokenStore {
  String? _token;
  @override
  Future<String?> read() async => _token;
  @override
  Future<void> write(String token, {bool persist = true}) async {
    _token = token;
  }

  @override
  Future<void> clear() async {
    _token = null;
  }
}

TokenStore createTokenStore() =>
    kIsWeb ? MemoryTokenStore() : SecureTokenStore();
