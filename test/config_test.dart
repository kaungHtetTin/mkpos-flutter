import 'package:flutter_test/flutter_test.dart';
import 'package:mkpos_mobile/core/config/app_config.dart';

void main() {
  test(
    'defaults to the existing live Laravel API and preserves /public/api',
    () {
      final config = AppConfig();
      expect(
        config.endpoint('/health').toString(),
        '${AppConfig.liveApiUrl}/health',
      );
      expect(
        config.endpoint('/products?limit=25&offset=0').queryParameters['limit'],
        '25',
      );
    },
  );
  test('normalizes a trailing slash', () {
    expect(
      AppConfig(apiBaseUrl: '${AppConfig.liveApiUrl}/').apiUrl.toString(),
      AppConfig.liveApiUrl,
    );
  });
  test('rejects insecure or malformed configuration', () {
    for (final url in [
      'http://example.com/api',
      '/api',
      'https://example.com',
      'https://example.com/api?key=x',
      'https://user:pass@example.com/api',
    ]) {
      expect(() => AppConfig(apiBaseUrl: url), throwsArgumentError);
    }
  });
  test('rejects absolute or escaping endpoint paths', () {
    for (final path in [
      'https://example.com',
      '//example.com',
      '/../secret',
      '/%2e%2e/secret',
    ]) {
      expect(() => AppConfig().endpoint(path), throwsArgumentError);
    }
  });
}
