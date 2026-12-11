import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hardware_app/app.dart';
import 'package:hardware_app/data/mock_products.dart';
import 'package:hardware_app/navigation/app_routes.dart';
import 'package:hardware_app/screens/cart/cart_screens.dart';
import 'package:hardware_app/screens/catalog/product_details_screen.dart';
import 'package:hardware_app/state/app_store.dart';
import 'package:hardware_app/theme/app_theme.dart';
import 'package:hardware_app/widgets/catalog/product_artwork.dart';

void main() {
  setUpAll(() async {
    final loader = FontLoader('GearixSans')
      ..addFont(rootBundle.load('assets/fonts/Roboto-Regular.ttf'));
    await loader.load();
  });

  for (final brightness in Brightness.values) {
    for (final size in const [
      Size(320, 568),
      Size(390, 844),
      Size(844, 390),
      Size(1024, 768),
      Size(1440, 900),
    ]) {
      testWidgets('product content and purchase bar at $size in $brightness', (
        tester,
      ) async {
        _setSize(tester, size);
        tester.view.padding = const FakeViewPadding(top: 44, bottom: 24);
        addTearDown(tester.view.resetPadding);
        final store = AppStore(enablePersistence: false);
        addTearDown(store.dispose);
        await tester.pumpWidget(
          MaterialApp(
            theme: brightness == Brightness.dark
                ? AppTheme.dark
                : AppTheme.light,
            home: ProductDetailsScreen(
              product: mockProducts.first,
              store: store,
              onCartRequested: () {},
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final viewport = find.byType(CustomScrollView);
        final purchase = find.byIcon(Icons.add_shopping_cart_rounded);
        expect(tester.getSize(viewport).height, greaterThan(size.height - 130));
        expect(tester.getCenter(purchase).dy, greaterThan(size.height - 110));
        expect(
          tester.getBottomRight(purchase).dy,
          lessThanOrEqualTo(size.height - 24),
        );
        expect(find.byType(ProductArtwork), findsWidgets);
        expect(find.text(mockProducts.first.name), findsOneWidget);
        expect(find.text('Hardware Overview'), findsOneWidget);
        expect(find.text('Technical Specifications'), findsOneWidget);
        expect(find.text('Customer Reviews'), findsOneWidget);

        await tester.tap(purchase);
        await tester.pumpAndSettle();
        expect(store.quantityFor(mockProducts.first), 1);
        expect(tester.takeException(), isNull);

        await tester.ensureVisible(find.text('Hardware Overview'));
        await tester.pumpAndSettle();
        expect(find.text('Hardware Overview').hitTestable(), findsOneWidget);
        await tester.ensureVisible(find.text('Technical Specifications'));
        await tester.pumpAndSettle();
        expect(
          find.text('Technical Specifications').hitTestable(),
          findsOneWidget,
        );
        await tester.ensureVisible(find.text('Customer Reviews'));
        await tester.pumpAndSettle();
        expect(find.text('Customer Reviews').hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('catalog opens product and its cart action opens the cart', (
    tester,
  ) async {
    _setSize(tester, const Size(390, 844));
    final store = AppStore(enablePersistence: false);
    addTearDown(store.dispose);
    await tester.pumpWidget(
      GearixApp(store: store, initialRoute: AppRoutes.products),
    );
    await tester.pumpAndSettle();
    final product = store.filteredProducts.first;
    await tester.ensureVisible(find.text(product.name).first);
    await tester.tap(find.text(product.name).first);
    await tester.pumpAndSettle();
    expect(find.byType(ProductDetailsScreen), findsOneWidget);
    expect(find.text('Front View'), findsNothing);
    expect(find.text('Isometric'), findsNothing);
    expect(find.text('Ports & I/O'), findsNothing);
    final artwork = tester.widget<ProductArtwork>(
      find.descendant(
        of: find.byType(Hero).first,
        matching: find.byType(ProductArtwork),
      ),
    );
    expect(artwork.angleIndex, 0);
    await tester.ensureVisible(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.add_shopping_cart_rounded));
    await tester.pumpAndSettle();
    expect(store.quantityFor(product), 2);
    await tester.tap(find.byTooltip('Cart, 2 items'));
    await tester.pumpAndSettle();
    expect(find.byType(CartScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('review form remains usable on a narrow phone with keyboard', (
    tester,
  ) async {
    _setSize(tester, const Size(320, 568));
    final store = AppStore(enablePersistence: false);
    addTearDown(store.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: ProductDetailsScreen(product: mockProducts.first, store: store),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Write Review'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Write Review'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    tester.view.viewInsets = const FakeViewPadding(bottom: 240);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Your Name'),
      'Sam',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Review Headline'),
      'Works well',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Detailed Experience'),
      'Fast and reliable hardware.',
    );
    await tester.ensureVisible(find.text('Publish Review'));
    await tester.pumpAndSettle();
    final submit = tester.getCenter(find.text('Publish Review'));
    expect(submit.dy, lessThan(568 - 240));
    await tester.tap(find.text('Publish Review'));
    await tester.pumpAndSettle();
    expect(find.text('Write a Review'), findsNothing);
    expect(
      store
          .getReviewsForProduct(mockProducts.first.id)
          .any((review) => review.title == 'Works well'),
      isTrue,
    );
    expect(tester.takeException(), isNull);
  });
}

void _setSize(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}
