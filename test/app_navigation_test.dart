import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hardware_app/app.dart';
import 'package:hardware_app/data/mock_products.dart';
import 'package:hardware_app/navigation/app_routes.dart';
import 'package:hardware_app/state/app_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('AppStore manages cart and favorites properly', () {
    final store = AppStore(products: mockProducts);
    final product = mockProducts.first;

    expect(store.cartItemCount, 0);
    expect(store.cartSubtotal, 0);

    store.addToCart(product);
    expect(store.cartItemCount, 1);
    expect(store.quantityFor(product), 1);
    expect(store.cartSubtotal, product.price);

    store.incrementCartItem(product);
    expect(store.cartItemCount, 2);
    expect(store.quantityFor(product), 2);

    store.decrementCartItem(product);
    expect(store.cartItemCount, 1);

    expect(store.isFavorite(product), isFalse);
    store.toggleFavorite(product);
    expect(store.isFavorite(product), isTrue);
    expect(store.favoriteProducts.length, 1);

    store.toggleFavorite(product);
    expect(store.isFavorite(product), isFalse);

    store.clearCart();
    expect(store.cartItemCount, 0);
  });

  testWidgets('GearixApp opens home screen and renders bottom navigation', (
    tester,
  ) async {
    final store = AppStore(products: mockProducts);
    await tester.pumpWidget(
      GearixApp(store: store, initialRoute: AppRoutes.home),
    );
    await tester.pumpAndSettle();

    expect(find.text('GEARIX'), findsOneWidget);
    expect(find.text('Categories'), findsOneWidget);
    expect(find.byIcon(Icons.home_rounded), findsOneWidget);
    expect(find.byIcon(Icons.grid_view_rounded), findsOneWidget);
    expect(find.byIcon(Icons.shopping_cart_outlined), findsWidgets);
    expect(find.byIcon(Icons.person_outline_rounded), findsOneWidget);
    expect(find.byIcon(Icons.local_offer_outlined), findsOneWidget);

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(find.text('Featured Hardware'), findsOneWidget);
  });

  testWidgets('Deals screen displays discounted products', (tester) async {
    final store = AppStore(products: mockProducts);
    await tester.pumpWidget(
      GearixApp(store: store, initialRoute: AppRoutes.deals),
    );
    await tester.pumpAndSettle();

    expect(find.text('Special Deals'), findsOneWidget);
    expect(find.text('All Deals'), findsOneWidget);
  });

  testWidgets('Account screen displays profile and menu items', (tester) async {
    final store = AppStore(products: mockProducts);
    await tester.pumpWidget(
      GearixApp(store: store, initialRoute: AppRoutes.account),
    );
    await tester.pumpAndSettle();

    expect(find.text('My Account'), findsOneWidget);
    expect(find.text('Gearix Customer'), findsOneWidget);
    expect(find.text('customer@gearix.app'), findsOneWidget);
    expect(find.text('My Orders'), findsOneWidget);
    expect(find.text('Shipping Addresses'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Sign Out'), findsOneWidget);
  });

  testWidgets(
    'Signed-out orders require sign-in and never display demo history',
    (tester) async {
      await tester.pumpWidget(const GearixApp(initialRoute: AppRoutes.orders));
      await tester.pumpAndSettle();

      expect(find.text('My Orders'), findsOneWidget);
      expect(find.text('Sign in'), findsOneWidget);
      expect(find.text('#GRX-2026-1048'), findsNothing);
    },
  );
}
