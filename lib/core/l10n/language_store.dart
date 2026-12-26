import 'package:flutter_secure_storage/flutter_secure_storage.dart';

abstract interface class LanguageStore {
  Future<String?> read();
  Future<void> write(String code);
}

class DeviceLanguageStore implements LanguageStore {
  const DeviceLanguageStore();
  static const _storage = FlutterSecureStorage();
  static const _key = 'mkpos.language';
  @override
  Future<String?> read() => _storage.read(key: _key);
  @override
  Future<void> write(String code) => _storage.write(key: _key, value: code);
}
