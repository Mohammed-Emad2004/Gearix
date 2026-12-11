import 'package:flutter_test/flutter_test.dart';
import 'package:hardware_app/data/dto/auth_dto.dart';
import 'package:hardware_app/data/repositories/auth_repository.dart';
import 'package:hardware_app/core/network/api_exception.dart';
import 'package:hardware_app/state/app_store.dart';

void main() {
  group('AppStore authentication', () {
    late FakeAuthRepository repository;
    late FakeExternalProvider provider;
    late AppStore store;

    setUp(() {
      repository = FakeAuthRepository();
      provider = FakeExternalProvider();
      store = AppStore(
        enablePersistence: false,
        authRepository: repository,
        externalCredentialProvider: provider,
      );
    });

    tearDown(() => store.dispose());

    test(
      'login sets authenticated state and registration remains unauthenticated',
      () async {
        expect(await store.login('user@gmail.com', 'password'), isTrue);
        expect(store.isAuthenticated, isTrue);
        await store.logout();
        expect(
          await store.register(
            const RegisterRequest(
              firstName: 'Ada',
              lastName: 'Lovelace',
              email: 'ada@gmail.com',
              password: 'Pass123!',
              confirmPassword: 'Pass123!',
            ),
          ),
          isTrue,
        );
        expect(store.isAuthenticated, isFalse);
      },
    );

    test('failure clears loading and exposes a stable error code', () async {
      repository.fail = true;
      expect(await store.login('bad@gmail.com', 'wrong'), isFalse);
      expect(store.isAuthenticating, isFalse);
      expect(store.isAuthenticated, isFalse);
      expect(store.authenticationError, 'invalidCredentials');
    });

    test('restores session and logout clears it', () async {
      repository.session = _session();
      await store.restoreAuthenticationSession();
      expect(store.isAuthenticated, isTrue);
      await store.logout();
      expect(store.isAuthenticated, isFalse);
      expect(repository.session, isNull);
    });

    test('social provider cancellation does not create a session', () async {
      provider.credential = null;
      expect(
        await store.signInWithProvider(ExternalAuthProvider.google),
        isFalse,
      );
      expect(store.authenticationError, isNull);
      expect(store.isAuthenticated, isFalse);
    });

    test('social credential is exchanged for a Gearix session', () async {
      expect(
        await store.signInWithProvider(ExternalAuthProvider.facebook),
        isTrue,
      );
      expect(repository.lastProvider, ExternalAuthProvider.facebook);
      expect(repository.lastCredential, 'provider-credential');
      expect(store.isAuthenticated, isTrue);
    });
  });
}

AuthSession _session() => AuthSession(
  token: 'gearix.token.value',
  expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
  email: 'user@gmail.com',
);

class FakeExternalProvider implements ExternalCredentialProvider {
  String? credential = 'provider-credential';
  @override
  Future<String?> getCredential(ExternalAuthProvider provider) async =>
      credential;
}

class FakeAuthRepository implements AuthRepository {
  AuthSession? session;
  bool fail = false;
  ExternalAuthProvider? lastProvider;
  String? lastCredential;

  @override
  Future<AuthSession> login(String email, String password) async {
    if (fail) throw const ApiHttpException(statusCode: 401, message: 'invalid');
    return session = _session();
  }

  @override
  Future<void> register(RegisterRequest request) async {}

  @override
  Future<AuthSession> externalLogin(
    ExternalAuthProvider provider,
    String credential,
  ) async {
    lastProvider = provider;
    lastCredential = credential;
    return session = _session();
  }

  @override
  Future<AuthSession?> restoreSession() async => session;

  @override
  Future<void> logout() async => session = null;
}
