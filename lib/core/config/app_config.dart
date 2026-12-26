class AppConfig {
  static const liveApiUrl = 'https://www.mkposmyanmar.com/public/api';
  final Uri apiUrl;
  final Duration timeout;

  AppConfig({
    String apiBaseUrl = liveApiUrl,
    this.timeout = const Duration(seconds: 15),
  }) : apiUrl = _validate(apiBaseUrl);

  factory AppConfig.fromEnvironment() => AppConfig(
    apiBaseUrl: const String.fromEnvironment(
      'API_BASE_URL',
      defaultValue: liveApiUrl,
    ),
  );

  static Uri _validate(String value) {
    final uri = Uri.parse(value.trim().replaceFirst(RegExp(r'/+$'), ''));
    if (uri.scheme != 'https' ||
        uri.host.isEmpty ||
        !uri.path.endsWith('/api') ||
        uri.hasQuery ||
        uri.hasFragment ||
        uri.userInfo.isNotEmpty) {
      throw ArgumentError(
        'API_BASE_URL must be an HTTPS URL ending in /api without credentials, query or fragment.',
      );
    }
    return uri;
  }

  Uri endpoint(String path) {
    final decodedPath = Uri.decodeComponent(path.split('?').first);
    if (!path.startsWith('/') ||
        path.startsWith('//') ||
        path.contains(r'\') ||
        decodedPath.split('/').contains('..') ||
        path.contains('#')) {
      throw ArgumentError('Use an API path starting with a single /.');
    }
    return Uri.parse('$apiUrl$path');
  }
}
