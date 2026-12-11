import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hardware_app/core/config/api_environment.dart';

void main() {
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  test('Android debug default reaches the host through the emulator', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(ApiEnvironment.defaultBaseUrl, 'http://10.0.2.2:5221');
  }, skip: kIsWeb);

  test('Windows debug default reaches the local backend', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    expect(ApiEnvironment.defaultBaseUrl, 'http://127.0.0.1:5221');
  });

  test('iOS retains its HTTPS default', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(ApiEnvironment.defaultBaseUrl, 'https://localhost:7079');
  }, skip: kIsWeb);

  test(
    'Web debug default reaches the local backend',
    () => expect(ApiEnvironment.defaultBaseUrl, 'http://127.0.0.1:5221'),
    skip: !kIsWeb,
  );

  test('physical Android can use adb reverse only with debug HTTP allowed', () {
    expect(
      ApiEnvironment.parseBaseUrl(
        'http://127.0.0.1:5221',
        allowInsecureLocalDevelopment: true,
      ).toString(),
      'http://127.0.0.1:5221',
    );
    expect(
      () => ApiEnvironment.parseBaseUrl('http://127.0.0.1:5221'),
      throwsArgumentError,
    );
    expect(
      () => ApiEnvironment.parseBaseUrl(
        'http://192.168.1.50:5221',
        allowInsecureLocalDevelopment: true,
      ),
      throwsArgumentError,
    );
  });
}
