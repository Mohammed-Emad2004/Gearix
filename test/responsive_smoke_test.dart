import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hardware_app/app.dart';
import 'package:hardware_app/data/mock_products.dart';
import 'package:hardware_app/navigation/app_routes.dart';
import 'package:hardware_app/state/app_store.dart';

void main() {
  const routes = <String>[
    AppRoutes.home,
    AppRoutes.products,
    AppRoutes.cart,
    AppRoutes.checkout,
    AppRoutes.account,
    AppRoutes.orders,
    AppRoutes.deals,
    AppRoutes.favorites,
  ];

  for (final size in const [
    Size(320, 568),
    Size(844, 390),
    Size(1024, 768),
    Size(1440, 900),
  ]) {
    testWidgets('major flows adapt at ${size.width}x${size.height}', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      for (final route in routes) {
        final store = AppStore(products: mockProducts, enablePersistence: false)
          ..addToCart(mockProducts.first);
        await tester.pumpWidget(
          GearixApp(
            key: ValueKey('${size.width}-$route'),
            store: store,
            initialRoute: route,
          ),
        );
        await tester.pumpAndSettle();
        expect(
          tester.takeException(),
          isNull,
          reason: '$route overflowed or threw at $size',
        );
      }
    });
  }
}
