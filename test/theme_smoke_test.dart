import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hardware_app/app.dart';
import 'package:hardware_app/data/mock_products.dart';
import 'package:hardware_app/navigation/app_routes.dart';
import 'package:hardware_app/screens/catalog/product_details_screen.dart';
import 'package:hardware_app/state/app_store.dart';
import 'package:hardware_app/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  setUpAll(() async {
    final loader = FontLoader('GearixSans')
      ..addFont(rootBundle.load('assets/fonts/Roboto-Regular.ttf'));
    await loader.load();
  });

  final routes = <String>[
    AppRoutes.splash,
    AppRoutes.onboarding,
    AppRoutes.signIn,
    AppRoutes.signUp,
    AppRoutes.forgotPassword,
    AppRoutes.resetPassword,
    AppRoutes.home,
    AppRoutes.products,
    AppRoutes.favorites,
    AppRoutes.cart,
    AppRoutes.checkout,
    AppRoutes.deals,
    AppRoutes.account,
    AppRoutes.profile,
    AppRoutes.orders,
    AppRoutes.addresses,
    AppRoutes.settings,
    AppRoutes.about,
    AppRoutes.contact,
  ];

  for (final mode in const [ThemeMode.light, ThemeMode.dark]) {
    for (final route in routes) {
      testWidgets('$route renders in ${mode.name} mode without errors', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final store = AppStore(products: mockProducts)..setThemeMode(mode);
        await tester.pumpWidget(GearixApp(store: store, initialRoute: route));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('product details renders in ${mode.name} mode', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final store = AppStore(products: mockProducts)
        ..setThemeMode(mode)
        ..addToCart(mockProducts.first);
      await tester.pumpWidget(
        MaterialApp(
          theme: mode == ThemeMode.dark ? AppTheme.dark : AppTheme.light,
          home: ProductDetailsScreen(product: mockProducts.first, store: store),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });
  }
}
