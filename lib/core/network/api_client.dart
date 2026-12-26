import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import '../storage/token_store.dart';

class ApiException implements Exception {
  final String message;
  final int? status;
  final Map<String, dynamic>? payload;
  const ApiException(this.message, {this.status, this.payload});
  @override
  String toString() => message;
}

Object? _decodeResponse(List<int> bytes) => jsonDecode(utf8.decode(bytes));

class ApiClient {
  final AppConfig config;
  final TokenStore tokens;
  final http.Client _http;
  final String platform;
  void Function()? onUnauthorized;
  ApiClient({
    required this.config,
    required this.tokens,
    http.Client? client,
    String? platform,
  }) : _http = client ?? http.Client(),
       platform = platform ?? (kIsWeb ? 'web' : defaultTargetPlatform.name);

  Future<Object?> request(
    String path, {
    String method = 'GET',
    Object? body,
    bool authenticated = true,
    bool csv = false,
    bool backup = false,
    bool image = false,
    Duration? requestTimeout,
    String? accessToken,
  }) async {
    final uri = config.endpoint(path);
    final token = authenticated ? accessToken ?? await tokens.read() : null;
    final request = http.Request(method, uri)
      ..followRedirects = false
      ..headers.addAll({
        'Accept': image
            ? 'image/jpeg, image/png, image/webp, application/json'
            : backup
            ? 'application/gzip, application/json'
            : csv
            ? 'text/csv, application/json'
            : 'application/json',
        'X-MKPOS-Auth': 'token',
        'X-MKPOS-Client': platform,
        if (token != null) 'Authorization': 'Bearer $token',
        if (body != null) 'Content-Type': 'application/json',
      });
    if (body != null) request.body = jsonEncode(body);
    try {
      final response = await _http
          .send(request)
          .then(http.Response.fromStream)
          .timeout(requestTimeout ?? config.timeout);
      if (response.statusCode == 401 &&
          token != null &&
          await tokens.read() == token) {
        await tokens.clear();
        onUnauthorized?.call();
      }
      if (response.statusCode == 204) return null;
      if (image && response.statusCode == 200) {
        if (!const {'image/jpeg', 'image/png', 'image/webp'}.contains(
          response.headers['content-type']?.split(';').first.toLowerCase(),
        )) {
          throw const ApiException('Invalid image preview.');
        }
        return response.bodyBytes;
      }
      if (backup && response.statusCode == 200) {
        final bytes = response.bodyBytes;
        if (bytes.length < 2 || bytes[0] != 31 || bytes[1] != 139) {
          throw const ApiException('Invalid backup file.');
        }
        return bytes;
      }
      if (csv && response.statusCode == 200) {
        if (!(response.headers['content-type'] ?? '').toLowerCase().contains(
          'text/csv',
        )) {
          throw const ApiException('The server did not return a CSV file.');
        }
        return response.bodyBytes;
      }
      Object? payload;
      try {
        payload = response.bodyBytes.length >= 128 * 1024
            ? await compute(_decodeResponse, response.bodyBytes)
            : _decodeResponse(response.bodyBytes);
      } on FormatException {
        throw ApiException(
          'The server returned an invalid JSON response.',
          status: response.statusCode,
        );
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final details = payload is Map<String, dynamic> ? payload : null;
        throw ApiException(
          (details?['message'] ??
                  details?['detail'] ??
                  'Request failed (${response.statusCode}).')
              .toString(),
          status: response.statusCode,
          payload: details,
        );
      }
      return payload;
    } on TimeoutException {
      throw const ApiException(
        'Request timed out. Check your connection and try again.',
      );
    } on http.ClientException {
      throw const ApiException(
        'Unable to reach the server. Check your connection and try again.',
      );
    }
  }

  Future<void> checkHealth() async {
    final result = await request('/health', authenticated: false);
    if (result is! Map || result['ok'] != true) {
      throw const ApiException(
        'The server responded, but its health check did not pass.',
      );
    }
  }

  Future<Object?> uploadShopCover(String name, List<int> bytes) => _upload(
    '/shop-admin/cover',
    'cover',
    name,
    bytes,
    timeout: const Duration(seconds: 30),
  );
  Future<Object?> uploadShopLogo(String name, List<int> bytes) =>
      _upload('/settings/logo', 'logo', name, bytes);
  Future<Object?> restoreBackup(String name, List<int> bytes, String pin) =>
      _upload(
        '/data/restore-file',
        'backup',
        name,
        bytes,
        fields: {
          'confirmation': 'RESTORE',
          if (pin.isNotEmpty) 'admin_pin': pin,
        },
        timeout: const Duration(minutes: 2),
      );

  Future<Object?> uploadProducts(String name, List<int> bytes) => _upload(
    '/product-imports',
    'file',
    name,
    bytes,
    timeout: const Duration(minutes: 2),
  );

  Future<Object?> uploadProductPhoto(int id, List<int> bytes) =>
      _upload('/products/$id/photo', 'photo', 'product.jpg', bytes);

  Future<Object?> submitPlanRequest(
    Map<String, String> fields,
    String filename,
    List<int> bytes,
  ) => _upload(
    '/subscription/requests',
    'payment_screenshot',
    filename,
    bytes,
    fields: fields,
    timeout: const Duration(minutes: 2),
  );

  Future<Object?> sendChatImage(
    String uuid,
    String name,
    List<int> bytes,
    Map<String, String> fields,
  ) => _upload(
    '/shop-admin/chat/$uuid/messages',
    'image',
    name,
    bytes,
    fields: fields,
    timeout: const Duration(minutes: 1),
  );

  Future<Object?> sendAssistantFile(
    String path,
    String field,
    String name,
    List<int> bytes,
    Map<String, String> fields,
  ) => _upload(
    path,
    field,
    name,
    bytes,
    fields: fields,
    timeout: const Duration(seconds: 30),
  );

  Future<Object?> _upload(
    String path,
    String field,
    String filename,
    List<int> bytes, {
    Map<String, String> fields = const {},
    Duration? timeout,
  }) async {
    final token = await tokens.read();
    final request = http.MultipartRequest('POST', config.endpoint(path))
      ..fields.addAll(fields)
      ..followRedirects = false
      ..headers.addAll({
        'Accept': 'application/json',
        'X-MKPOS-Auth': 'token',
        'X-MKPOS-Client': platform,
        if (token != null) 'Authorization': 'Bearer $token',
      })
      ..files.add(
        http.MultipartFile.fromBytes(field, bytes, filename: filename),
      );
    try {
      final response = await _http
          .send(request)
          .then(http.Response.fromStream)
          .timeout(timeout ?? config.timeout);
      if (response.statusCode == 401 &&
          token != null &&
          await tokens.read() == token) {
        await tokens.clear();
        onUnauthorized?.call();
      }
      final payload = response.bodyBytes.length >= 128 * 1024
          ? await compute(_decodeResponse, response.bodyBytes)
          : _decodeResponse(response.bodyBytes);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ApiException(
          payload is Map
              ? (payload['message'] ?? 'File upload failed.').toString()
              : 'File upload failed.',
          status: response.statusCode,
          payload: payload is Map ? Map<String, dynamic>.from(payload) : null,
        );
      }
      return payload;
    } on TimeoutException {
      throw const ApiException(
        'File upload timed out. Check the status before retrying.',
      );
    } on http.ClientException {
      throw const ApiException(
        'Unable to upload the file. Check the status before retrying.',
      );
    } on FormatException {
      throw const ApiException(
        'The server returned an invalid upload response.',
      );
    }
  }

  void close() => _http.close();
}
