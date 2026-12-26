import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';

import '../../core/network/api_client.dart';

Future<bool> downloadBusinessBackup(
  ApiClient api,
  bool Function() current,
) async {
  final bytes = await api.request(
    '/data/export',
    backup: true,
    requestTimeout: const Duration(minutes: 2),
  );
  if (!current()) return false;
  if (bytes is! Uint8List) throw const ApiException('Invalid backup file.');
  final file = await FilePicker.saveFile(
    fileName: 'mkpos-${DateTime.now().millisecondsSinceEpoch}.mkpos-backup',
    mimeType: 'application/gzip',
    bytes: bytes,
  );
  return file != null;
}
