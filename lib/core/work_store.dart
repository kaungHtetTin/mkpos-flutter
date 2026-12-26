import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Serialize writes so a delayed autosave cannot undo discard or logout.
abstract final class WorkStore {
  static const _storage = FlutterSecureStorage();
  static Future<void>? _pending;
  static String key(String scope, String kind) => 'mkpos.work.v1.$scope.$kind';
  static Future<dynamic> read(String key) async {
    await _pending;
    final text = await _storage.read(key: key);
    return text == null ? null : jsonDecode(text);
  }

  static Future<void> write(String key, Object? value) {
    final text = value == null ? null : jsonEncode(value);
    final op = (_pending ?? Future<void>.value()).then(
      (_) => text == null
          ? _storage.delete(key: key)
          : _storage.write(key: key, value: text),
    );
    final queued = op.catchError((Object _) {});
    _pending = queued;
    queued.whenComplete(() {
      if (identical(_pending, queued)) _pending = null;
    });
    return op;
  }

  static void clear(String scope) {
    for (final kind in [
      'held',
      'activeCart',
      'shortcuts',
      'chatReplies',
      'product',
      'purchase',
    ]) {
      write(key(scope, kind), null).catchError((Object _) {});
    }
  }
}
