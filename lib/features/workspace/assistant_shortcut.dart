import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

enum AssistantPlacement {
  floating('Floating assistant'),
  appBar('App bar button'),
  hidden('Hidden');

  const AssistantPlacement(this.label);
  final String label;
}

/// Local to one signed-in user and business. Coordinates are relative to the
/// available area so rotation, keyboard changes and tablets stay in bounds.
class AssistantShortcut extends ChangeNotifier {
  static const _storage = FlutterSecureStorage();
  String? _key;
  int _revision = 0;
  Future<void> _pending = Future.value();
  AssistantPlacement placement = AssistantPlacement.floating;
  bool right = true;
  double heightFraction = .77;

  Future<void> bind(String? identity) async {
    final revision = ++_revision;
    placement = AssistantPlacement.floating;
    right = true;
    heightFraction = .77;
    _key = identity == null ? null : 'mkpos.assistant.shortcut.$identity';
    if (_key == null) return;
    try {
      final key = _key!;
      await _pending;
      final raw = await _storage.read(key: key);
      if (revision != _revision || raw == null) return;
      final data = jsonDecode(raw) as Map;
      final y = data['y'];
      if (y is num && y.isFinite) heightFraction = y.toDouble().clamp(0, 1);
      right = data['right'] != false;
      placement =
          AssistantPlacement.values
              .where((m) => m.name == data['mode'])
              .firstOrNull ??
          AssistantPlacement.floating;
      notifyListeners();
    } catch (_) {
      // Keep the default shortcut if local preferences cannot be read.
    }
  }

  Future<bool> select(AssistantPlacement mode) {
    placement = mode;
    return _save();
  }

  Future<bool> move(bool toRight, double y) {
    right = toRight;
    heightFraction = y.clamp(0, 1);
    return _save();
  }

  Future<bool> _save() {
    ++_revision;
    final key = _key;
    if (key == null) return Future.value(false);
    final value = jsonEncode({
      'mode': placement.name,
      'right': right,
      'y': heightFraction,
    });
    final write = _pending.then((_) => _storage.write(key: key, value: value));
    _pending = write.catchError((Object _) {});
    notifyListeners();
    return write.then((_) => true, onError: (Object _) => false);
  }

  @override
  void dispose() {
    ++_revision;
    super.dispose();
  }
}
