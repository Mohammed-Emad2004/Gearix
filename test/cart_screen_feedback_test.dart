import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hardware_app/app.dart';
import 'package:hardware_app/data/mock_products.dart';
import 'package:hardware_app/navigation/app_routes.dart';
import 'package:hardware_app/screens/catalog/product_details_screen.dart';
import 'package:hardware_app/state/app_store.dart';
import 'package:hardware_app/widgets/cart_motion.dart';
import 'package:hardware_app/widgets/catalog/product_card.dart';

void main() {
  for (final route in [
    AppRoutes.products,
    AppRoutes.deals,
    AppRoutes.favorites,
    AppRoutes.home,
  ]) {
    testWidgets(
      '$route confirms additions and rejects stock-limit taps truthfully',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 1000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final store = AppStore(enablePersistence: false);
        addTearDown(store.dispose);
        if (route == AppRoutes.favorites) {
          store.toggleFavorite(mockProducts.first);
        }
        await tester.pumpWidget(GearixApp(store: store, initialRoute: route));
        await tester.pumpAndSettle();
        final card = find
            .byWidgetPredicate(
              (widget) => widget is ProductCard && widget.product.isInStock,
            )
            .first;
        await tester.ensureVisible(card);
        await tester.pumpAndSettle();
        final product = tester.widget<ProductCard>(card).product;
        final button = find
            .descendant(of: card, matching: find.byType(InkWell))
            .last;
        await tester.tap(button);
        await tester.pump();
        expect(store.quantityFor(product), 1);
        expect(find.byKey(const ValueKey('cart-flight')), findsOneWidget);
        for (final target in tester.widgetList<CartMotionTarget>(
          find.byType(CartMotionTarget),
        )) {
          expect(target.count, 1);
        }
        await tester.pumpAndSettle();
        store.updateQuantity(product, product.stockCount);
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(of: card, matching: find.byType(InkWell)).last,
        );
        await tester.pump();
        expect(store.quantityFor(product), product.stockCount);
        expect(find.byKey(const ValueKey('cart-flight')), findsNothing);
        expect(
          find.descendant(of: card, matching: find.byIcon(Icons.check_rounded)),
          findsNothing,
        );
        await tester.pumpAndSettle();
        expect(find.text('Cart updated with available stock'), findsOneWidget);
      },
    );
  }

  testWidgets(
    'details reports the actual partial addition and uses the visible sticky button when scrolled',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final product = mockProducts.first;
      final store = AppStore(enablePersistence: false);
      addTearDown(store.dispose);
      store.updateQuantity(product, product.stockCount - 1);
      await tester.pumpWidget(
        GearixApp(store: store, initialRoute: AppRoutes.products),
      );
      await tester.pumpAndSettle();
      Navigator.of(tester.element(find.byType(ProductCard).first))
          .pushNamed(AppRoutes.productDetails, arguments: product);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byIcon(Icons.add));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.add));
      await tester.pumpAndSettle();
      await tester.drag(
        find.byType(CustomScrollView).first,
        const Offset(0, -700),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ProductDetailsScreen), findsOneWidget);
      final purchase = find.byIcon(Icons.add_shopping_cart_rounded);
      final purchaseCenter = tester.getCenter(purchase);
      await tester.tap(purchase);
      await tester.pump();
      expect(store.quantityFor(product), product.stockCount);
      expect(find.byKey(const ValueKey('cart-flight')), findsOneWidget);
      expect(
        tester.getCenter(find.byKey(const ValueKey('cart-flight'))).dy,
        greaterThan(purchaseCenter.dy - 40),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'empty-cart recommendation completes after its source tile is removed',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = AppStore(enablePersistence: false);
      addTearDown(store.dispose);
      await tester.pumpWidget(
        GearixApp(store: store, initialRoute: AppRoutes.cart),
      );
      await tester.pumpAndSettle();
      final add = find.byTooltip('Add to Cart').first;
      await tester.ensureVisible(add);
      await tester.tap(add);
      await tester.pump();
      expect(store.cartItemCount, 1);
      expect(find.byKey(const ValueKey('cart-flight')), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byKey(const ValueKey('cart-flight')), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('cart-flight')), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
