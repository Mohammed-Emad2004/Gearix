import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../dto/auth_dto.dart';

abstract interface class SessionStorage {
  Future<String?> read();
  Future<void> write(String value);
  Future<void> delete();
}

class SecureSessionStorage implements SessionStorage {
  SecureSessionStorage([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();
  static const _key = 'gearix_auth_session_v1';
  final FlutterSecureStorage _storage;

  @override
  Future<String?> read() => _storage.read(key: _key);
  @override
  Future<void> write(String value) => _storage.write(key: _key, value: value);
  @override
  Future<void> delete() => _storage.delete(key: _key);
}

enum ExternalAuthProvider { google, facebook }

class AuthProviderUnavailableException implements Exception {}

abstract interface class ExternalCredentialProvider {
  Future<String?> getCredential(ExternalAuthProvider provider);
}

abstract interface class AuthRepository {
  Future<AuthSession> login(String email, String password);
  Future<void> register(RegisterRequest request);
  Future<AuthSession> externalLogin(
    ExternalAuthProvider provider,
    String credential,
  );
  Future<AuthSession?> restoreSession();
  Future<void> logout();
}

abstract interface class AuthIdentityRepository {
  Future<AuthIdentity> getIdentity();
}

class ApiAuthRepository
    implements AuthRepository, AuthIdentityRepository {
  ApiAuthRepository(this._apiClient, this._storage);
  final ApiClient _apiClient;
  final SessionStorage _storage;

  @override
  Future<AuthSession> login(String email, String password) async {
    final session = AuthSession.fromJson(
      await _apiClient.postJson('/api/Auth/Login', {
        'email': email.trim(),
        'password': password,
      }),
    );
    await _save(session);
    return session;
  }

  @override
  Future<void> register(RegisterRequest request) async {
    final result = await _apiClient.postJson(
      '/api/Auth/Register',
      request.toJson(),
    );
    if (result != null) {
      throw const ApiContractException(
        'Registration endpoint returned an unexpected response.',
      );
    }
  }

  @override
  Future<AuthSession> externalLogin(
    ExternalAuthProvider provider,
    String credential,
  ) async {
    final session = AuthSession.fromJson(
      await _apiClient.postJson('/api/Auth/ExternalLogin', {
        'provider': provider.name,
        'credential': credential,
      }),
    );
    await _save(session);
    return session;
  }

  @override
  Future<AuthSession?> restoreSession() async {
    final raw = await _storage.read();
    if (raw == null) return null;
    try {
      final session = AuthSession.fromJson(_decode(raw));
      if (session.isExpired) {
        await logout();
        return null;
      }
      _apiClient.setBearerToken(session.token);
      return session;
    } on ApiException {
      await logout();
      return null;
    }
  }

  @override
  Future<AuthIdentity> getIdentity() async => AuthIdentity.fromJson(
    await _apiClient.getJson('/api/Auth/Me', authenticated: true),
  );

  @override
  Future<void> logout() async {
    _apiClient.setBearerToken(null);
    await _storage.delete();
  }

  Future<void> _save(AuthSession session) async {
    await _storage.write(_encode(session.toJson()));
    _apiClient.setBearerToken(session.token);
  }

  // Kept isolated so the repository's wire format remains a simple JSON value.
  String _encode(Map<String, Object?> value) => jsonEncode(value);
  Map<String, dynamic> _decode(String value) {
    final decoded = jsonDecode(value);
    if (decoded is! Map<String, dynamic>) {
      throw const ApiContractException(
        'Saved authentication session is invalid.',
      );
    }
    return decoded;
  }
}
