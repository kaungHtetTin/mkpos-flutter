import 'api_client.dart';

import 'dart:math';

String newRequestId() {
  final rng = Random.secure();
  return 'xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx'.replaceAllMapped(
    RegExp('[xy]'),
    (m) =>
        (m[0] == 'x' ? rng.nextInt(16) : 8 + rng.nextInt(4)).toRadixString(16),
  );
}

Future<int?> confirmedRecord(ApiClient api, String id) async {
  final result = await api.request('/operation-status/$id');
  return result is Map && result['confirmed'] == true && result['id'] is int
      ? result['id'] as int
      : null;
}
