import 'package:flutter/foundation.dart';

abstract final class ApiEnvironment {
  static const _configuredBaseUrl = String.fromEnvironment('API_BASE_URL');

  static String get defaultBaseUrl {
    if (kReleaseMode) return '';
    if (!kDebugMode) return 'https://localhost:7079';
    if (kIsWeb) return 'http://127.0.0.1:5221';
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => 'http://10.0.2.2:5221',
      TargetPlatform.windows || TargetPlatform.linux => 'http://127.0.0.1:5221',
      _ => 'https://localhost:7079',
    };
  }

  static Uri get baseUri => parseBaseUrl(
    _configuredBaseUrl.isEmpty ? defaultBaseUrl : _configuredBaseUrl,
    allowInsecureLocalDevelopment: kDebugMode && !kReleaseMode,
  );

  static Uri parseBaseUrl(
    String value, {
    bool allowInsecureLocalDevelopment = false,
  }) {
    final uri = Uri.tryParse(value.trim());
    if (uri == null ||
        !uri.hasScheme ||
        !uri.hasAuthority ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.query.isNotEmpty ||
        uri.fragment.isNotEmpty ||
        (uri.path.isNotEmpty && uri.path != '/')) {
      throw ArgumentError.value(
        value,
        'API_BASE_URL',
        'Must be an origin URL without credentials, path, query, or fragment.',
      );
    }

    if (uri.scheme != 'https' && uri.scheme != 'http') {
      throw ArgumentError.value(
        value,
        'API_BASE_URL',
        'Only HTTP and HTTPS URLs are supported.',
      );
    }

    final isLocalDevelopmentHost = const {
      'localhost',
      '127.0.0.1',
      '::1',
      '10.0.2.2',
    }.contains(uri.host.toLowerCase());
    final allowsHttp =
        kDebugMode && !kReleaseMode && allowInsecureLocalDevelopment;
    if (uri.scheme != 'https' && !(allowsHttp && isLocalDevelopmentHost)) {
      throw ArgumentError.value(
        value,
        'API_BASE_URL',
        'HTTPS is required except for local development hosts.',
      );
    }

    return uri.replace(path: '', query: null, fragment: null);
  }
}
