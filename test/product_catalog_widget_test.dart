import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hardware_app/app.dart';
import 'package:hardware_app/data/dto/product_dto.dart';
import 'package:hardware_app/data/repositories/product_repository.dart';
import 'package:hardware_app/models/product.dart';
import 'package:hardware_app/navigation/app_routes.dart';
import 'package:hardware_app/state/app_store.dart';
import 'package:hardware_app/widgets/catalog/catalog_product_grid.dart';

class _Repository implements ProductRepository {
  _Repository(this.responses);
  final List<Future<List<Product>> Function()> responses;
  int index = 0;

  @override
  Future<List<Product>> getProducts() => responses[index++]();

  @override
  Future<Product> getProductById(int id) => responses[index++]().then(
    (products) => products.firstWhere((product) => product.id == '$id'),
  );
}

Product _product() => const Product(
  id: '101',
  name: 'Live API CPU',
  brand: '',
  category: ProductCategory.components,
  price: 2300,
  description: '',
  visual: ProductVisual.genericHardware,
  stockCount: 2,
);

Product _mappedApiProduct(int id, int categoryId, String name) =>
    ProductDto.fromJson({
      'id': id,
      'name': name,
      'price': 1000,
      'description': null,
      'stockQuantity': 5,
      'categoryId': categoryId,
    }).toProduct();

void main() {
  testWidgets('Home shows loading, then actual catalog products', (
    tester,
  ) async {
    final result = Completer<List<Product>>();
    final store = AppStore(
      products: const [],
      productRepository: _Repository([() => result.future]),
      enablePersistence: false,
    );
    addTearDown(store.dispose);
    await tester.pumpWidget(_app(store, AppRoutes.home));
    await tester.pumpAndSettle();
    final request = store.loadProducts();
    await tester.pump();
    expect(store.isLoadingProducts, isTrue);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -1400));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(ProductCardSkeleton), findsWidgets);
    result.complete([_product()]);
    await request;
    await tester.pumpAndSettle();
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -1400));
    await tester.pumpAndSettle();
    expect(find.text('Live API CPU'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Catalog presents error and retry action', (tester) async {
    final failure = Completer<List<Product>>();
    final repository = _Repository([
      () => failure.future,
      () async => [_product()],
    ]);
    final store = AppStore(
      products: const [],
      productRepository: repository,
      enablePersistence: false,
    );
    addTearDown(store.dispose);
    await tester.pumpWidget(_app(store, AppRoutes.products));
    final request = store.loadProducts();
    await tester.pump();
    expect(store.isLoadingProducts, isTrue);
    expect(find.byKey(const ValueKey('loading')), findsOneWidget);
    failure.completeError(StateError('unavailable'));
    await request;
    await tester.pumpAndSettle();
    expect(find.text('Products could not be loaded'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Live API CPU'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'search and category selection combine without clearing each other',
    (tester) async {
      final store = AppStore(
        products: [
          _mappedApiProduct(1, 1, 'AMD Ryzen 5 5600'),
          _mappedApiProduct(2, 8, 'ASUS TUF Gaming F15'),
        ],
        enablePersistence: false,
      );
      addTearDown(store.dispose);
      await tester.pumpWidget(_app(store, AppRoutes.products));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Components').first);
      await tester.enterText(find.byType(TextField).first, 'Ryzen');
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();
      expect(store.selectedCategory, ProductCategory.components);
      expect(store.searchQuery, 'Ryzen');
      expect(find.text('AMD Ryzen 5 5600'), findsWidgets);
      expect(find.text('ASUS TUF Gaming F15'), findsNothing);

      await tester.tap(find.text('Laptops').first);
      await tester.pumpAndSettle();
      expect(store.searchQuery, 'Ryzen');
      expect(store.selectedCategory, ProductCategory.laptops);
      expect(find.text('No products found'), findsOneWidget);

      await tester.tap(find.text('Clear search'));
      await tester.pumpAndSettle();
      expect(store.searchQuery, isEmpty);
      expect(store.selectedCategory, ProductCategory.laptops);
      expect(find.text('ASUS TUF Gaming F15'), findsWidgets);
      expect(find.text('AMD Ryzen 5 5600'), findsNothing);

      await tester.tap(find.text('All gear').first);
      await tester.pumpAndSettle();
      expect(store.selectedCategory, isNull);
      expect(find.text('AMD Ryzen 5 5600'), findsWidgets);
      expect(find.text('ASUS TUF Gaming F15'), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('empty categories show a distinct localized category state', (
    tester,
  ) async {
    final store = AppStore(
      products: [_mappedApiProduct(1, 1, 'AMD Ryzen 5 5600')],
      enablePersistence: false,
    );
    addTearDown(store.dispose);
    await tester.pumpWidget(_app(store, AppRoutes.products));
    await tester.pumpAndSettle();

    expect(find.text('Unclassified'), findsNothing);
    await tester.tap(find.text('Desktop PCs').first);
    await tester.pumpAndSettle();

    expect(find.text('No products in this category yet'), findsOneWidget);
    expect(
      find.text('Try another category or browse All Gear.'),
      findsOneWidget,
    );
    expect(find.text('No products found'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

Widget _app(AppStore store, String route) =>
    GearixApp(store: store, initialRoute: route);
