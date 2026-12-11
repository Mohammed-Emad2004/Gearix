import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hardware_app/app.dart';
import 'package:hardware_app/data/mock_products.dart';
import 'package:hardware_app/navigation/app_routes.dart';
import 'package:hardware_app/state/app_store.dart';

void main() {
  testWidgets(
    'desktop remove offers undo and retains later accepted additions',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = AppStore(enablePersistence: false);
      addTearDown(store.dispose);
      final product = mockProducts.first;
      store.addToCart(product, quantity: 2);
      store.addToCart(mockProducts[1]);
      await tester.pumpWidget(
        GearixApp(store: store, initialRoute: AppRoutes.cart),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Remove').first);
      await tester.pumpAndSettle();
      expect(store.quantityFor(product), 0);
      store.addToCart(product);
      await tester.pumpAndSettle();
      await tester.tap(find.text('UNDO'));
      await tester.pumpAndSettle();
      expect(store.quantityFor(product), 3);
      expect(store.cartItemCount, 4);
      expect(store.cartSubtotal, product.price * 3 + mockProducts[1].price);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'quantity controls remain tappable on a narrow phone and last decrement can be undone',
    (tester) async {
      tester.view.physicalSize = const Size(320, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = AppStore(enablePersistence: false);
      addTearDown(store.dispose);
      store.addToCart(mockProducts.first);
      await tester.pumpWidget(
        GearixApp(store: store, initialRoute: AppRoutes.cart),
      );
      await tester.pumpAndSettle();
      final semantics = tester.ensureSemantics();
      try {
        final increase = find.bySemanticsLabel('Increase quantity');
        expect(tester.getSize(increase).shortestSide, greaterThanOrEqualTo(44));
        await tester.tap(find.bySemanticsLabel('Decrease quantity'));
        await tester.pumpAndSettle();
        expect(store.cartItemCount, 0);
        await tester.tap(find.text('UNDO'));
        await tester.pumpAndSettle();
        expect(store.cartItemCount, 1);
        expect(tester.takeException(), isNull);
      } finally {
        semantics.dispose();
      }
    },
  );
}
