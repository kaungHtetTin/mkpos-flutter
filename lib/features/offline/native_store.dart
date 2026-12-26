import 'package:flutter/services.dart' show EventChannel;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';

import 'offline_store.dart';

OfflineStore? createOfflineStore() => kIsWeb ? null : DeviceOfflineStore();

class DeviceOfflineStore extends OfflineStore {
  DeviceOfflineStore({this.directory});
  final Directory? directory;
  @override
  Stream<bool> get networkChanges => Platform.isAndroid
      ? const EventChannel('mkpos/connectivity')
            .receiveBroadcastStream()
            .cast<bool>()
      : super.networkChanges;
  static const storage = FlutterSecureStorage(
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.unlocked_this_device,
    ),
  );
  static const key = 'mkpos.offline.grant.v1';
  @override
  Future<String?> readGrant() => storage.read(key: key);
  @override
  Future<void> saveGrant(String? value) => value == null
      ? storage.delete(key: key)
      : storage.write(key: key, value: value);
  Future<Directory> _folder(String scope) async {
    final root = directory ?? await getApplicationSupportDirectory();
    return Directory('${root.path}/offline-v1/$scope').create(recursive: true);
  }

  @override
  Future<void> eraseAccount(String scope) async {
    if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(scope)) {
      throw ArgumentError('Invalid account scope');
    }
    final folder = await _folder(scope);
    await folder.delete(recursive: true);
  }

  @override
  Future<Row?> read(String scope, String name) async {
    final file = File('${(await _folder(scope)).path}/$name.json');
    if (!await file.exists()) return null;
    final text = await file.readAsString();
    return name == 'catalog' ? await compute(_decode, text) : _decode(text);
  }

  static Row _decode(String text) => jsonDecode(text) as Row;
  static String _encode(Row value) => jsonEncode(value);
  @override
  Future<void> write(String scope, String name, Row value) async {
    final path = '${(await _folder(scope)).path}/$name.json';
    final text = name == 'catalog'
        ? await compute(_encode, value)
        : _encode(value);
    final temp = File('$path.tmp');
    await temp.writeAsString(text, flush: true);
    await temp.rename(path);
  }

  @override
  Future<List<Row>> invoices(String scope) async {
    final rows = <Row>[];
    await for (final file in (await _folder(scope)).list()) {
      if (file is File && RegExp(r'/sale-\d+\.json$').hasMatch(file.uri.path)) {
        rows.add(_decode(await file.readAsString()));
      }
    }
    return rows..sort((a, b) => (a['id'] as int).compareTo(b['id']));
  }
}
