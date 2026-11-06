import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hardware_app/core/network/api_exception.dart';
import 'package:hardware_app/data/mock_products.dart';
import 'package:hardware_app/data/repositories/product_repository.dart';
import 'package:hardware_app/models/product.dart';
import 'package:hardware_app/state/app_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeProducts implements ProductRepository {
  _FakeProducts(this.responses);
  final List<Future<List<Product>> Function()> responses;
  int calls = 0;

  @override
  Future<List<Product>> getProducts() => responses[calls++]();

  @override
  Future<Product> getProductById(int id) => Future.error(
    UnsupportedError('Details are not configured in this fake.'),
  );
}

Product _apiProduct(String id) => Product(
  id: id,
  name: 'API product $id',
  brand: '',
  category: ProductCategory.components,
  price: 10,
  description: '',
  visual: ProductVisual.genericHardware,
  stockCount: 3,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('loads asynchronously and replaces mock fixtures on success', () async {
    final pending = Completer<List<Product>>();
    final repository = _FakeProducts([() => pending.future]);
    final store = AppStore(
      products: const [],
      productRepository: repository,
      enablePersistence: false,
    );
    expect(store.products, isEmpty);
    final request = store.loadProducts();
    expect(store.isLoadingProducts, isTrue);
    expect(store.productsLoaded, isFalse);
    pending.complete([_apiProduct('42')]);
    await request;
    expect(store.products.single.id, '42');
    expect(store.productsLoaded, isTrue);
    expect(store.productsError, isNull);
    store.dispose();
  });

  test(
    'empty response is loaded and failure does not fall back to mocks',
    () async {
      final emptyStore = AppStore(
        products: const [],
        productRepository: _FakeProducts([() async => <Product>[]]),
        enablePersistence: false,
      );
      await emptyStore.loadProducts();
      expect(emptyStore.products, isEmpty);
      expect(emptyStore.productsLoaded, isTrue);
      emptyStore.dispose();

      final failed = _FakeProducts([
        () async => throw const ApiNetworkException('offline'),
      ]);
      final store = AppStore(
        products: const [],
        productRepository: failed,
        enablePersistence: false,
      );
      await store.loadProducts();
      expect(store.products, isEmpty);
      expect(store.products, isNot(mockProducts));
      expect(store.productsError, 'offline');
      expect(store.productsLoaded, isFalse);
      store.dispose();
    },
  );

  test(
    'retries after failure and retains unmatched persisted cart entries',
    () async {
      SharedPreferences.setMockInitialValues({
        'gearix_cart_v1': '{"legacy-cpu":2}',
      });
      final repository = _FakeProducts([
        () async => throw const ApiNetworkException('offline'),
        () async => [_apiProduct('42')],
      ]);
      final store = AppStore(products: const [], productRepository: repository);
      await store.hydrated;
      await store.loadProducts();
      expect(store.productsError, 'offline');
      await store.retryLoadProducts();
      expect(store.products.single.id, '42');
      expect(store.cartItems, isEmpty);
      final prefs = await SharedPreferences.getInstance();
      store.addToCart(_apiProduct('42'));
      await Future<void>.delayed(Duration.zero);
      expect(prefs.getString('gearix_cart_v1'), contains('legacy-cpu'));
      expect(prefs.getString('gearix_cart_v1'), contains('"42":1'));
      store.dispose();
    },
  );
}
