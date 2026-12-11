import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hardware_app/core/network/api_exception.dart';
import 'package:hardware_app/data/repositories/product_repository.dart';
import 'package:hardware_app/l10n/generated/app_localizations.dart';
import 'package:hardware_app/models/product.dart';
import 'package:hardware_app/screens/catalog/product_details_screen.dart';
import 'package:hardware_app/state/app_store.dart';
import 'package:hardware_app/theme/app_theme.dart';
import 'package:hardware_app/widgets/catalog/rating_stars.dart';

class _DetailsRepository implements ProductRepository {
  _DetailsRepository(this.details);

  final List<Future<Product> Function(int id)> details;
  int calls = 0;

  @override
  Future<List<Product>> getProducts() async => const [];

  @override
  Future<Product> getProductById(int id) => details[calls++](id);
}

Product _product({required String id, required String name}) => Product(
  id: id,
  name: name,
  brand: '',
  category: ProductCategory.components,
  price: 2400,
  description: '',
  visual: ProductVisual.genericHardware,
  stockCount: 3,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('details waits for API and then shows current DTO data', (
    tester,
  ) async {
    final response = Completer<Product>();
    final oldCatalogProduct = _product(id: '42', name: 'Old catalog name');
    final currentProduct = _product(id: '42', name: 'Fresh API product');
    final repository = _DetailsRepository([(_) => response.future]);
    final store = AppStore(
      products: [oldCatalogProduct],
      productRepository: repository,
      enablePersistence: false,
    );
    addTearDown(store.dispose);

    await tester.pumpWidget(_app(oldCatalogProduct, store));
    await tester.pump();
    expect(find.text('Product details'), findsOneWidget);
    expect(find.text('Old catalog name'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    response.complete(currentProduct);
    await tester.pumpAndSettle();
    expect(find.text('Fresh API product'), findsWidgets);
    expect(find.byType(RatingStars), findsNothing);
    expect(store.products.single.name, 'Fresh API product');

    await tester.tap(find.byIcon(Icons.favorite_border_rounded).first);
    await tester.pumpAndSettle();
    expect(store.isFavorite(currentProduct), isTrue);

    await tester.tap(find.byIcon(Icons.add_shopping_cart_rounded).first);
    await tester.pumpAndSettle();
    expect(store.quantityFor(currentProduct), 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('detail errors show retry and never show the route product', (
    tester,
  ) async {
    final routeProduct = _product(id: '8', name: 'Route product');
    final currentProduct = _product(id: '8', name: 'Recovered API product');
    final repository = _DetailsRepository([
      (_) => Future.error(
        const ApiHttpException(statusCode: 404, message: 'Product not found.'),
      ),
      (_) async => currentProduct,
    ]);
    final store = AppStore(
      products: [routeProduct],
      productRepository: repository,
      enablePersistence: false,
    );
    addTearDown(store.dispose);

    await tester.pumpWidget(_app(routeProduct, store));
    await tester.pumpAndSettle();
    expect(find.text('Product details unavailable'), findsOneWidget);
    expect(find.text('Route product'), findsNothing);

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(repository.calls, 2);
    expect(find.text('Recovered API product'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('invalid route IDs fail safely without making a request', (
    tester,
  ) async {
    final routeProduct = _product(id: 'mock-slug', name: 'Fixture product');
    final repository = _DetailsRepository([]);
    final store = AppStore(
      productRepository: repository,
      enablePersistence: false,
    );
    addTearDown(store.dispose);

    await tester.pumpWidget(_app(routeProduct, store));
    await tester.pumpAndSettle();
    expect(find.text('Product details unavailable'), findsOneWidget);
    expect(repository.calls, 0);
    expect(find.text('Fixture product'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

Widget _app(Product product, AppStore store) => MaterialApp(
  theme: AppTheme.dark,
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: ProductDetailsScreen(product: product, store: store),
);
