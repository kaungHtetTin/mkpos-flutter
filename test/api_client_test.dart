import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mkpos_mobile/core/config/app_config.dart';
import 'package:mkpos_mobile/core/network/api_client.dart';
import 'package:mkpos_mobile/core/storage/token_store.dart';

void main() {
  test(
    'uses platform token headers and preserves the Laravel validation payload',
    () async {
      final tokens = MemoryTokenStore();
      await tokens.write('test-token');
      final api = ApiClient(
        config: AppConfig(),
        tokens: tokens,
        platform: 'ios',
        client: MockClient((request) async {
          expect(request.headers['Authorization'], 'Bearer test-token');
          expect(request.headers['X-MKPOS-Auth'], 'token');
          expect(request.headers['X-MKPOS-Client'], 'ios');
          expect(request.body, '{"name":""}');
          return http.Response(
            '{"message":"Name is required.","errors":{"name":["Name is required."]}}',
            422,
          );
        }),
      );
      addTearDown(api.close);
      await expectLater(
        api.request('/products', method: 'POST', body: {'name': ''}),
        throwsA(
          isA<ApiException>()
              .having((error) => error.status, 'status', 422)
              .having(
                (error) => error.payload?['errors'],
                'field validation',
                isNotNull,
              ),
        ),
      );
    },
  );
  test('health check is unauthenticated and read only', () async {
    final tokens = MemoryTokenStore();
    await tokens.write('must-not-send');
    final api = ApiClient(
      config: AppConfig(),
      tokens: tokens,
      client: MockClient((request) async {
        expect(request.url.path, '/public/api/health');
        expect(request.method, 'GET');
        expect(request.headers.containsKey('Authorization'), isFalse);
        return http.Response('{"ok":true}', 200);
      }),
    );
    addTearDown(api.close);
    await api.checkHealth();
  });
  test('clears expired credentials on 401', () async {
    final tokens = MemoryTokenStore();
    await tokens.write('expired');
    final api = ApiClient(
      config: AppConfig(),
      tokens: tokens,
      client: MockClient(
        (_) async => http.Response('{"message":"Unauthenticated."}', 401),
      ),
    );
    addTearDown(api.close);
    await expectLater(api.request('/auth/me'), throwsA(isA<ApiException>()));
    expect(await tokens.read(), isNull);
  });
  test('handles empty successful responses', () async {
    final api = ApiClient(
      config: AppConfig(),
      tokens: MemoryTokenStore(),
      client: MockClient((_) async => http.Response('', 204)),
    );
    addTearDown(api.close);
    expect(await api.request('/auth/logout', method: 'POST'), isNull);
  });
  test('rejects server HTML and unhealthy responses', () async {
    for (final body in ['<html>Unavailable</html>', '{"ok":false}']) {
      final api = ApiClient(
        config: AppConfig(),
        tokens: MemoryTokenStore(),
        client: MockClient((_) async => http.Response(body, 200)),
      );
      addTearDown(api.close);
      await expectLater(api.checkHealth(), throwsA(isA<ApiException>()));
    }
  });
  test('timeouts surface a retryable message', () async {
    final pending = Completer<http.Response>();
    final api = ApiClient(
      config: AppConfig(timeout: const Duration(milliseconds: 1)),
      tokens: MemoryTokenStore(),
      client: MockClient((_) => pending.future),
    );
    addTearDown(api.close);
    await expectLater(
      api.checkHealth(),
      throwsA(
        isA<ApiException>().having(
          (error) => error.message,
          'message',
          contains('timed out'),
        ),
      ),
    );
    pending.complete(http.Response('{"ok":true}', 200));
  });
}
