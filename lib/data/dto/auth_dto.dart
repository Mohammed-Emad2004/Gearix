import 'dart:convert';

import '../../core/network/api_exception.dart';

class AuthSession {
  const AuthSession({required this.token, required this.expiresAt, this.email});

  final String token;
  final DateTime expiresAt;
  final String? email;

  bool get isExpired => !expiresAt.isAfter(DateTime.now().toUtc());

  factory AuthSession.fromJson(Object? value) {
    if (value is! Map<String, dynamic>) {
      throw const ApiContractException(
        'Authentication response must be an object.',
      );
    }
    final token = value['token'] ?? value['Token'];
    final rawExpiry = value['expiration'] ?? value['Expiration'];
    if (token is! String || token.trim().isEmpty || rawExpiry is! String) {
      throw const ApiContractException(
        'Authentication response is missing its token or expiration.',
      );
    }
    final expiry = DateTime.tryParse(rawExpiry);
    if (expiry == null || !expiry.isAfter(DateTime.now().toUtc())) {
      throw const ApiContractException(
        'Authentication response contains an invalid or expired session.',
      );
    }
    final payload = _decodeJwtPayload(token);
    final rawJwtExpiry = payload['exp'];
    if (rawJwtExpiry is! num) {
      throw const ApiContractException(
        'Authentication token is missing its expiration claim.',
      );
    }
    final jwtExpiry = DateTime.fromMillisecondsSinceEpoch(
      (rawJwtExpiry * 1000).round(),
      isUtc: true,
    );
    if (!jwtExpiry.isAfter(DateTime.now().toUtc())) {
      throw const ApiContractException('Authentication token is expired.');
    }
    final effectiveExpiry = expiry.isBefore(jwtExpiry) ? expiry : jwtExpiry;
    return AuthSession(
      token: token,
      expiresAt: effectiveExpiry.toUtc(),
      email: _emailFromPayload(payload),
    );
  }

  Map<String, Object?> toJson() => {
    'token': token,
    'expiration': expiresAt.toIso8601String(),
    if (email != null) 'email': email,
  };

  static Map<String, dynamic> _decodeJwtPayload(String token) {
    try {
      final parts = token.split('.');
      if (parts.length != 3 || parts.any((part) => part.isEmpty)) {
        throw const ApiContractException('Authentication token is malformed.');
      }
      final payload = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
      if (payload is! Map<String, dynamic>) {
        throw const ApiContractException(
          'Authentication token payload is malformed.',
        );
      }
      return payload;
    } on ApiContractException {
      rethrow;
    } catch (_) {
      throw const ApiContractException(
        'Authentication token payload is malformed.',
      );
    }
  }

  static String? _emailFromPayload(Map<String, dynamic> payload) {
    final candidate =
        payload['email'] ??
        payload['http://schemas.xmlsoap.org/ws/2005/05/identity/claims/emailaddress'];
    return candidate is String && candidate.isNotEmpty ? candidate : null;
  }
}

class RegisterRequest {
  const RegisterRequest({
    required this.firstName,
    required this.lastName,
    required this.email,
    required this.password,
    required this.confirmPassword,
    this.phoneNumber = '',
  });

  final String firstName;
  final String lastName;
  final String email;
  final String password;
  final String confirmPassword;
  final String phoneNumber;

  Map<String, Object?> toJson() => {
    'firstName': firstName,
    'lastName': lastName,
    'email': email,
    'password': password,
    'confirmPassword': confirmPassword,
    'phoneNumber': phoneNumber,
  };
}

class AuthIdentity {
  const AuthIdentity({
    required this.userId,
    required this.email,
    required this.displayName,
    required this.roles,
    required this.canAccessAdminDashboard,
    required this.canWriteRefunds,
    required this.canManageCatalog,
  });

  final String userId;
  final String email;
  final String displayName;
  final List<String> roles;
  final bool canAccessAdminDashboard;
  final bool canWriteRefunds;
  final bool canManageCatalog;

  factory AuthIdentity.fromJson(Object? value) {
    if (value is! Map<String, dynamic>) {
      throw const ApiContractException('Identity response must be an object.');
    }
    final userId = value['userId'];
    final email = value['email'];
    final displayName = value['displayName'];
    final rawRoles = value['roles'];
    final canDashboard = value['canAccessAdminDashboard'];
    final canWrite = value['canWriteRefunds'];
    final canCatalog = value['canManageCatalog'];
    if (userId is! String ||
        email is! String ||
        displayName is! String ||
        rawRoles is! List ||
        canDashboard is! bool ||
        canWrite is! bool ||
        canCatalog is! bool) {
      throw const ApiContractException('Identity response is malformed.');
    }
    return AuthIdentity(
      userId: userId,
      email: email,
      displayName: displayName,
      roles: List<String>.unmodifiable(rawRoles.whereType<String>()),
      canAccessAdminDashboard: canDashboard,
      canWriteRefunds: canWrite,
      canManageCatalog: canCatalog,
    );
  }
}
