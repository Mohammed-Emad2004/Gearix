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

  Future<Object?> getJson(String path) async {
    final uri = _uriFor(path);
    late final http.Response response;
    try {
      response = await _client
          .get(
            uri,
            headers: const {
              'Accept': 'application/json',
              'Content-Type': 'application/json',
            },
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

    final body = response.body.trim();
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiHttpException(
        statusCode: response.statusCode,
        message: _errorMessage(response.headers['content-type'], body),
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
        }
      } on FormatException {
        return 'The Gearix API returned an invalid error response.';
      }
      return 'The Gearix API returned an error.';
    }
    return _limitMessage(body);
  }

  String _limitMessage(String value) =>
      value.length <= 300 ? value : '${value.substring(0, 300)}…';

  void close() => _client.close();
}
