import 'package:flutter_test/flutter_test.dart';
import 'package:hardware_app/navigation/app_routes.dart';

void main() {
  test('Flutter Web hash return URLs normalize to application routes', () {
    expect(
      AppRoutes.normalizeBrowserRoute(
        'http://localhost/#/checkout/success?session_id=cs_test_WebRoute123',
      ),
      '/checkout/success?session_id=cs_test_WebRoute123',
    );
    expect(
      AppRoutes.normalizeBrowserRoute(
        '/#/checkout/success?session_id=cs_test_WebRoute123',
      ),
      '/checkout/success?session_id=cs_test_WebRoute123',
    );
    expect(
      AppRoutes.normalizeBrowserRoute('http://localhost/#/checkout/cancel'),
      '/checkout/cancel',
    );
    expect(
      AppRoutes.normalizeBrowserRoute(
        'http://localhost/#/checkout/success?session_id=bad',
      ),
      '/checkout/success?session_id=bad',
    );
  });
}
