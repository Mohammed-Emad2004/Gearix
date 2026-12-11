import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hardware_app/core/network/api_client.dart';
import 'package:hardware_app/core/network/api_exception.dart';
import 'package:hardware_app/data/dto/auth_dto.dart';
import 'package:hardware_app/data/repositories/auth_repository.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  group('AuthSession', () {
    test(
      'parses token and expiry returned in the existing PascalCase contract',
      () {
        final token = _testJwt();
        final session = AuthSession.fromJson({
          'Token': token,
          'Expiration': DateTime.now()
              .toUtc()
              .add(const Duration(hours: 1))
              .toIso8601String(),
        });
        expect(session.token, token);
        expect(session.isExpired, isFalse);
      },
    );

    test('rejects a malformed or expired token response', () {
      expect(
        () => AuthSession.fromJson({'Token': 'x'}),
        throwsA(isA<ApiContractException>()),
      );
      expect(
        () => AuthSession.fromJson({
          'Token': 'bad.token.value',
          'Expiration': DateTime.now()
              .toUtc()
              .add(const Duration(hours: 1))
              .toIso8601String(),
        }),
        throwsA(isA<ApiContractException>()),
      );
      expect(
        () => AuthSession.fromJson({
          'Token': 'x',
          'Expiration': DateTime.utc(2000).toIso8601String(),
        }),
        throwsA(isA<ApiContractException>()),
      );
    });
  });

  group('ApiAuthRepository', () {
    late FakeSessionStorage storage;
    late ApiClient client;

    setUp(() {
      storage = FakeSessionStorage();
    });

    test('posts login credentials, persists Gearix token securely and parses expiry', () async {
      final token = _testJwt();
      client = ApiClient(
        baseUri: Uri.parse('https://api.example.test'),
        client: MockClient((request) async {
          if (request.url.path == '/api/Auth/Login') {
            expect(jsonDecode(request.body), {
              'email': 'user@gmail.com',
              'password': 'Pass123!',
            });
            expect(request.headers.containsKey('authorization'), isFalse);
          } else {
            expect(request.headers['authorization'], 'Bearer $token');
          }
          return _sessionResponse(token);
        }),
      );
      final repository = ApiAuthRepository(client, storage);
      final session = await repository.login('user@gmail.com', 'Pass123!');
      expect(session.token, token);
      expect(storage.value, isNotNull);
      await client.getJson('/api/only-for-auth-test', authenticated: true);
    });

    test(
      'posts registration DTO and accepts the backend 201 with empty response',
      () async {
        client = ApiClient(
          baseUri: Uri.parse('https://api.example.test'),
          client: MockClient((request) async {
            expect(request.url.path, '/api/Auth/Register');
            expect(jsonDecode(request.body), {
              'firstName': 'Ada',
              'lastName': 'Lovelace',
              'email': 'ada@gmail.com',
              'password': 'Pass123!',
              'confirmPassword': 'Pass123!',
              'phoneNumber': '',
            });
            return http.Response('', 201);
          }),
        );
        await ApiAuthRepository(client, storage).register(
          const RegisterRequest(
            firstName: 'Ada',
            lastName: 'Lovelace',
            email: 'ada@gmail.com',
            password: 'Pass123!',
            confirmPassword: 'Pass123!',
          ),
        );
        expect(storage.value, isNull);
      },
    );

    test('restores a non-expired session and removes an expired one', () async {
      client = ApiClient(
        baseUri: Uri.parse('https://api.example.test'),
        client: MockClient((_) async => http.Response('[]', 200)),
      );
      final repository = ApiAuthRepository(client, storage);
      storage.value = jsonEncode({
        'token': _testJwt(),
        'expiration': DateTime.now()
            .toUtc()
            .add(const Duration(hours: 1))
            .toIso8601String(),
      });
      expect((await repository.restoreSession())?.token, isNotNull);
      storage.value = jsonEncode({
        'token': 'old',
        'expiration': DateTime.utc(2000).toIso8601String(),
      });
      expect(await repository.restoreSession(), isNull);
      expect(storage.value, isNull);
    });

    test(
      'maps malformed response, server error, timeout and network error safely',
      () async {
        client = ApiClient(
          baseUri: Uri.parse('https://api.example.test'),
          client: MockClient((_) async => http.Response('not-json', 200)),
        );
        await expectLater(
          ApiAuthRepository(client, storage).login('a@gmail.com', 'Pass123!'),
          throwsA(isA<ApiContractException>()),
        );
        client = ApiClient(
          baseUri: Uri.parse('https://api.example.test'),
          client: MockClient(
            (_) async => http.Response(
              '{"title":"Invalid"}',
              401,
              headers: {'content-type': 'application/problem+json'},
            ),
          ),
        );
        await expectLater(
          ApiAuthRepository(client, storage).login('a@gmail.com', 'Pass123!'),
          throwsA(isA<ApiHttpException>()),
        );
        client = ApiClient(
          baseUri: Uri.parse('https://api.example.test'),
          client: MockClient(
            (_) async => throw http.ClientException('offline'),
          ),
        );
        await expectLater(
          ApiAuthRepository(client, storage).login('a@gmail.com', 'Pass123!'),
          throwsA(isA<ApiNetworkException>()),
        );
        client = ApiClient(
          baseUri: Uri.parse('https://api.example.test'),
          timeout: const Duration(milliseconds: 1),
          client: MockClient((_) => Completer<http.Response>().future),
        );
        await expectLater(
          ApiAuthRepository(client, storage).login('a@gmail.com', 'Pass123!'),
          throwsA(isA<ApiTimeoutException>()),
        );
      },
    );

    test('external login sends provider token only to ASP.NET Core', () async {
      client = ApiClient(
        baseUri: Uri.parse('https://api.example.test'),
        client: MockClient((request) async {
          expect(request.url.host, 'api.example.test');
          expect(request.url.path, '/api/Auth/ExternalLogin');
          expect(jsonDecode(request.body), {
            'provider': 'google',
            'credential': 'provider-id-token',
          });
          return _sessionResponse();
        }),
      );
      final repository = ApiAuthRepository(client, storage);
      await repository.externalLogin(
        ExternalAuthProvider.google,
        'provider-id-token',
      );
      expect(storage.value, isNotNull);
    });
  });
}

http.Response _sessionResponse([String? token]) => http.Response(
  jsonEncode({
    'Token': token ?? _testJwt(),
    'Expiration': DateTime.now()
        .toUtc()
        .add(const Duration(hours: 1))
        .toIso8601String(),
  }),
  200,
  headers: {'content-type': 'application/json'},
);

String _testJwt() {
  final expiration =
      DateTime.now()
          .toUtc()
          .add(const Duration(hours: 1))
          .millisecondsSinceEpoch ~/
      1000;
  String encode(Object value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
  return '${encode({'alg': 'HS256', 'typ': 'JWT'})}.${encode({'exp': expiration, 'email': 'user@gmail.com'})}.test-signature';
}

class FakeSessionStorage implements SessionStorage {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String value) async => this.value = value;
  @override
  Future<void> delete() async => value = null;
}
