import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../core/network/api_client.dart';
import '../auth/auth_session.dart';

typedef Row = Map<String, dynamic>;

String _digest(String input) => sha256.convert(utf8.encode(input)).toString();
String accountScope(ApiClient api, AuthSession session) => _digest(
  '${api.config.apiUrl}|${session.business['id']}|${session.user['id']}',
);
bool connectionFailure(Object e) =>
    e is ApiException && (e.status == null || e.status! >= 500);

bool offlineAuthorized(AuthSession session, Map config) {
  final subscription = session.data['subscription'];
  if (subscription is! Map || subscription['is_valid'] != true) return false;
  final expiry =
      subscription['ends_at'] ?? subscription['subscription']?['ends_at'];
  if (expiry != null &&
      DateTime.tryParse(expiry.toString())?.isAfter(DateTime.now()) != true) {
    return false;
  }
  final permissions = config['permissions'] ?? session.data['permissions'];
  final enabled = config['enabled_modules'];
  return (enabled is! List || enabled.isEmpty || enabled.contains('sell')) &&
      (permissions is List && permissions.isNotEmpty
          ? permissions.contains('sell')
          : session.user['role'] == 'owner');
}

/// Catalog replacement and each queued invoice are independent atomic writes.
/// Credentials are kept out of the catalog and the invoice journal.
abstract class OfflineStore {
  Stream<bool> get networkChanges => const Stream.empty();
  Future<Row?> read(String scope, String name);
  Future<void> write(String scope, String name, Row value);
  Future<List<Row>> invoices(String scope);
  Future<void> eraseAccount(String scope) async {}
  Future<String?> readGrant();
  Future<void> saveGrant(String? value);
  Future<void> authorize(
    ApiClient api,
    AuthSession session,
    Row config,
    String token,
  ) async {
    final safeConfig = {
      for (final k in [
        'permissions',
        'action_permissions',
        'enabled_modules',
        'language',
      ])
        if (config.containsKey(k)) k: config[k],
    };
    await saveGrant(
      jsonEncode({
        'scope': accountScope(api, session),
        'binding': _digest(token),
        'session': {
          for (final key in [
            'user',
            'business',
            'permissions',
            'action_permissions',
            'subscription',
            'role_name',
          ])
            key: session.data[key],
        },
        'config': safeConfig,
      }),
    );
  }

  Future<Row?> restore(ApiClient api, String token) async {
    final raw = await readGrant();
    if (raw == null) return null;
    final grant = jsonDecode(raw) as Row;
    if (grant['binding'] != _digest(token)) return null;
    final session = AuthSession.fromPayload(grant['session']);
    if (accountScope(api, session) != grant['scope'] ||
        !offlineAuthorized(session, grant['config'])) {
      return null;
    }
    final data = await read(grant['scope'], 'catalog');
    if (data == null || (data['products'] as List).isEmpty) return null;
    // The caller passes this verified snapshot directly to the offline POS.
    return {...grant, 'catalog': data};
  }
}
