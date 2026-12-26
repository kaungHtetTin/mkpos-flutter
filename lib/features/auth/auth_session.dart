import '../../core/network/api_client.dart';

class AuthSession {
  final Map<String, dynamic> data;
  AuthSession._(this.data);
  factory AuthSession.fromPayload(Object? payload) {
    if (payload is! Map<String, dynamic> ||
        payload['user'] is! Map ||
        payload['business'] is! Map ||
        payload['user']['id'] == null ||
        payload['business']['id'] == null) {
      throw const ApiException(
        'The server returned an invalid account response.',
      );
    }
    final safe = Map<String, dynamic>.from(payload)
      ..remove('access_token')
      ..remove('token_type');
    return AuthSession._(Map.unmodifiable(safe));
  }
  Map get user => data['user'] as Map;
  Map get business => data['business'] as Map;
  String get name => user['name']?.toString() ?? '';
  String get email => user['email']?.toString() ?? '';
  String get businessName => business['name']?.toString() ?? '';
  String get role => (data['role_name'] ?? user['role'] ?? '').toString();
}
