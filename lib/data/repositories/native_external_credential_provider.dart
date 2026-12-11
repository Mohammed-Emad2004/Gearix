import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_facebook_auth/flutter_facebook_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

import 'auth_repository.dart';

class NativeExternalCredentialProvider implements ExternalCredentialProvider {
  Future<void>? _googleInitialization;
  static const _googleServerClientId = String.fromEnvironment(
    'GOOGLE_SERVER_CLIENT_ID',
  );
  static const _googleClientId = String.fromEnvironment('GOOGLE_CLIENT_ID');

  @override
  Future<String?> getCredential(ExternalAuthProvider provider) async {
    return switch (provider) {
      ExternalAuthProvider.google => _googleCredential(),
      ExternalAuthProvider.facebook => _facebookCredential(),
    };
  }

  Future<String?> _googleCredential() async {
    if (kIsWeb) {
      throw AuthProviderUnavailableException();
    }
    if (_googleServerClientId.trim().isEmpty ||
        (defaultTargetPlatform == TargetPlatform.iOS &&
            _googleClientId.trim().isEmpty)) {
      throw AuthProviderUnavailableException();
    }
    final signIn = GoogleSignIn.instance;
    final initialization = _googleInitialization ??= signIn.initialize(
      clientId: _googleClientId.isEmpty ? null : _googleClientId,
      serverClientId: _googleServerClientId,
    );
    try {
      await initialization;
    } catch (_) {
      _googleInitialization = null;
      rethrow;
    }
    if (!signIn.supportsAuthenticate()) {
      throw AuthProviderUnavailableException();
    }
    try {
      final account = await signIn.authenticate();
      final token = account.authentication.idToken;
      if (token == null || token.isEmpty) {
        throw StateError('Google did not return an ID token.');
      }
      return token;
    } on GoogleSignInException catch (error) {
      if (error.code.name.toLowerCase().contains('cancel')) return null;
      rethrow;
    }
  }

  Future<String?> _facebookCredential() async {
    if (kIsWeb ||
        defaultTargetPlatform != TargetPlatform.android &&
            defaultTargetPlatform != TargetPlatform.iOS) {
      throw AuthProviderUnavailableException();
    }
    late final LoginResult result;
    try {
      result = await FacebookAuth.instance.login(
        permissions: const ['email'],
        loginTracking: LoginTracking.enabled,
      );
    } on MissingPluginException {
      throw AuthProviderUnavailableException();
    } on PlatformException {
      throw AuthProviderUnavailableException();
    }
    if (result.status == LoginStatus.cancelled) return null;
    if (result.status != LoginStatus.success || result.accessToken == null) {
      throw StateError('Facebook sign-in did not return an access token.');
    }
    if (result.accessToken is LimitedToken) {
      throw AuthProviderUnavailableException();
    }
    return result.accessToken!.tokenString;
  }
}
