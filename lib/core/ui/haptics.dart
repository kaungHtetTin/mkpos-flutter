import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// A device preference, independent of shop and account.
abstract final class MkHaptics {
  static const _key = 'mkpos.haptics';
  static const _storage = FlutterSecureStorage();
  static final enabled = ValueNotifier(true);
  static int _revision = 0;
  static Future<void> _pending = Future.value();

  static Future<void> restore() async {
    final revision = _revision;
    try {
      final value = await _storage.read(key: _key);
      if (revision == _revision) enabled.value = value != 'off';
    } catch (_) {
      // Storage availability must not block startup.
    }
  }

  static Future<bool> change(bool value) async {
    ++_revision;
    enabled.value = value;
    if (value) selection();
    final save = _pending.then(
      (_) => _storage.write(key: _key, value: value ? 'on' : 'off'),
    );
    _pending = save.catchError((Object _) {});
    try {
      await save;
      return true;
    } catch (_) {
      return false;
    }
  }

  static void selection() => _fire(HapticFeedback.selectionClick);
  static void added() => _fire(HapticFeedback.lightImpact);
  static void completed() => _fire(HapticFeedback.mediumImpact);
  static void warning() => _fire(HapticFeedback.heavyImpact);
  static void _fire(Future<void> Function() pulse) {
    if (enabled.value) unawaited(pulse().catchError((Object _) {}));
  }
}
