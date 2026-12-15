import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'api_exception.dart';

class ApiClient {
  ApiClient({
    required this.baseUri,
    http.Client? client,
    this.timeout = const Duration(seconds: 10),
  }) : _client = client ?? http.Client() {
    if (baseUri.scheme != 'https' && baseUri.scheme != 'http') {
      throw ArgumentError.value(baseUri, 'baseUri', 'Expected an HTTP origin.');
    }
    if (baseUri.userInfo.isNotEmpty || baseUri.host.isEmpty) {
      throw ArgumentError.value(
        baseUri,
        'baseUri',
        'API origin cannot contain credentials and must have a host.',
      );
    }
  }

  final Uri baseUri;
  final Duration timeout;
  final http.Client _client;
  String? _bearerToken;
  void Function()? onUnauthorized;

  void setBearerToken(String? token) {
    _bearerToken = (token?.trim().isEmpty ?? true) ? null : token!.trim();
  }

  Future<Object?> getJson(String path, {bool authenticated = false}) async {
    final uri = _uriFor(path);
    late final http.Response response;
    try {
      response = await _client
          .get(uri, headers: _headers(authenticated: authenticated))
          .timeout(timeout);
    } on TimeoutException {
      throw const ApiTimeoutException('The request timed out. Please retry.');
    } on http.ClientException {
      throw const ApiNetworkException(
        'Could not reach the Gearix API. Check the network and API address.',
      );
    } on Exception {
      throw const ApiNetworkException(
        'Could not reach the Gearix API. Check the network and API address.',
      );
    }

    final body = response.body.trim();
    if (authenticated && response.statusCode == 401) onUnauthorized?.call();
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiHttpException(
        statusCode: response.statusCode,
        message: _errorMessage(response.headers['content-type'], body),
        code: _errorCode(response.headers['content-type'], body),
      );
    }

    if (body.isEmpty) return null;
    try {
      return jsonDecode(body);
    } on FormatException {
      throw const ApiContractException(
        'The Gearix API returned malformed JSON.',
      );
    }
  }

  Future<Object?> postJson(
    String path,
    Map<String, Object?> payload, {
    String? idempotencyKey,
    bool authenticated = false,
  }) async {
    final uri = _uriFor(path);
    late final http.Response response;
    try {
      response = await _client
          .post(
            uri,
            headers: {
              ..._headers(authenticated: authenticated),
              'Idempotency-Key': ?idempotencyKey,
            },
            body: jsonEncode(payload),
          )
          .timeout(timeout);
    } on TimeoutException {
      throw const ApiTimeoutException('The request timed out. Please retry.');
    } on http.ClientException {
      throw const ApiNetworkException(
        'Could not reach the Gearix API. Check the network and API address.',
      );
    } on Exception {
      throw const ApiNetworkException(
        'Could not reach the Gearix API. Check the network and API address.',
      );
    }
    if (authenticated && response.statusCode == 401) onUnauthorized?.call();
    final body = response.body.trim();
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiHttpException(
        statusCode: response.statusCode,
        message: _errorMessage(response.headers['content-type'], body),
        code: _errorCode(response.headers['content-type'], body),
      );
    }
    if (body.isEmpty) return null;
    try {
      return jsonDecode(body);
    } on FormatException {
      throw const ApiContractException(
        'The Gearix API returned malformed JSON.',
      );
    }
  }

  Map<String, String> _headers({required bool authenticated}) => {
    'Accept': 'application/json',
    'Content-Type': 'application/json',
    if (authenticated && _bearerToken != null)
      'Authorization': 'Bearer $_bearerToken',
  };

  Uri _uriFor(String path) {
    final normalized = path.startsWith('/') ? path.substring(1) : path;
    if (normalized.isEmpty ||
        normalized.split('/').any((segment) => segment == '..')) {
      throw ArgumentError.value(path, 'path', 'Expected a safe API path.');
    }
    return baseUri.resolve('/$normalized');
  }

  String _errorMessage(String? contentType, String body) {
    if (body.isEmpty) return 'The Gearix API returned an error.';
    final isJson = contentType?.toLowerCase().contains('json') ?? false;
    if (isJson) {
      try {
        final decoded = jsonDecode(body);
        if (decoded is Map<String, dynamic>) {
          for (final key in const ['message', 'title', 'detail']) {
            final value = decoded[key];
            if (value is String && value.trim().isNotEmpty) {
              return _limitMessage(value.trim());
            }
          }
          final errors = decoded['errors'];
          if (errors is Map<String, dynamic>) {
            final messages = <String>[];
            for (final value in errors.values) {
              if (value is String && value.trim().isNotEmpty) {
                messages.add(value.trim());
              }
              if (value is List) {
                messages.addAll(
                  value.whereType<String>().where(
                    (item) => item.trim().isNotEmpty,
                  ),
                );
              }
            }
            if (messages.isNotEmpty) return _limitMessage(messages.join(' '));
          }
        }
      } on FormatException {
        return 'The Gearix API returned an invalid error response.';
      }
      return 'The Gearix API returned an error.';
    }
    return _limitMessage(body);
  }

  String? _errorCode(String? contentType, String body) {
    if (!(contentType?.toLowerCase().contains('json') ?? false)) return null;
    try {
      final decoded = jsonDecode(body);
      if (decoded is! Map<String, dynamic>) return null;
      final value = decoded['code'];
      return value is String && RegExp(r'^[a-z0-9_.-]{1,80}$').hasMatch(value)
          ? value
          : null;
    } on FormatException {
      return null;
    }
  }

  String _limitMessage(String value) =>
      value.length <= 300 ? value : '${value.substring(0, 300)}…';

  void close() => _client.close();
}
