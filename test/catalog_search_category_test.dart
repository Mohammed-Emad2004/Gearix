import 'package:flutter_test/flutter_test.dart';
import 'package:hardware_app/data/dto/product_dto.dart';
import 'package:hardware_app/data/repositories/product_repository.dart';
import 'package:hardware_app/models/product.dart';
import 'package:hardware_app/state/app_store.dart';

Product _apiProduct({
  required int id,
  required int categoryId,
  required String name,
  String? description,
}) => ProductDto.fromJson({
  'id': id,
  'name': name,
  'price': 100 + id,
  'description': description,
  'stockQuantity': 4,
  'categoryId': categoryId,
}).toProduct();

class _CatalogRepository implements ProductRepository {
  _CatalogRepository(this.products);

  final List<Product> products;
  int calls = 0;

  @override
  Future<List<Product>> getProducts() async {
    calls++;
    return products;
  }

  @override
  Future<Product> getProductById(int id) =>
      throw UnsupportedError('Details are outside this catalog test.');
}

void main() {
  final liveCatalogShape = [
    _apiProduct(
      id: 1,
      categoryId: 1,
      name: 'AMD Ryzen 5 5600',
      description: 'Six core desktop processor',
    ),
    _apiProduct(
      id: 2,
      categoryId: 2,
      name: 'AMD Radeon RX 7600',
      description: 'Graphics card for gaming',
    ),
    _apiProduct(
      id: 3,
      categoryId: 8,
      name: 'ASUS TUF Gaming F15',
      description: 'Laptop with dedicated graphics',
    ),
    _apiProduct(
      id: 4,
      categoryId: 99,
      name: 'Unmapped product',
      description: null,
    ),
  ];

  test('normalizes case and repeated whitespace for name and description', () {
    final store = AppStore(
      products: liveCatalogShape,
      enablePersistence: false,
    );
    addTearDown(store.dispose);

    store.setSearchQuery('  aMd   rYzEn  5 ');
    expect(store.filteredProducts.map((product) => product.id), ['1']);

    store.setSearchQuery('  SIX    CORE   DESKTOP ');
    expect(store.filteredProducts.map((product) => product.id), ['1']);
  });

  test('empty and whitespace-only queries return the complete catalog', () {
    final store = AppStore(
      products: liveCatalogShape,
      enablePersistence: false,
    );
    addTearDown(store.dispose);

    expect(store.filteredProducts, hasLength(4));
    store.setSearchQuery('   \t  ');
    expect(store.filteredProducts, hasLength(4));
  });

  test(
    'Arabic query matches Arabic product text and localized category label',
    () {
      final store = AppStore(
        products: [
          _apiProduct(
            id: 5,
            categoryId: 8,
            name: 'حاسوب ألعاب محمول',
            description: null,
          ),
          _apiProduct(
            id: 6,
            categoryId: 1,
            name: 'Processor',
            description: null,
          ),
        ],
        enablePersistence: false,
      );
      addTearDown(store.dispose);

      store.setSearchQuery('حاسوب   ألعاب');
      expect(store.filteredProducts.map((product) => product.id), ['5']);

      store.setSearchQuery('مكونات');
      expect(store.filteredProducts.map((product) => product.id), ['6']);
    },
  );

  test('verified backend category mapping is centralized in ProductDto', () {
    for (var id = 1; id <= 7; id++) {
      expect(
        _apiProduct(id: id, categoryId: id, name: 'Component $id').category,
        ProductCategory.components,
      );
    }
    expect(
      _apiProduct(id: 8, categoryId: 8, name: 'Laptop').category,
      ProductCategory.laptops,
    );
    expect(
      _apiProduct(id: 99, categoryId: 99, name: 'Other').category,
      ProductCategory.unclassified,
    );
  });

  test('All Gear and category filtering preserve the loaded catalog', () {
    final store = AppStore(
      products: liveCatalogShape,
      enablePersistence: false,
    );
    addTearDown(store.dispose);

    expect(store.filteredProducts, hasLength(4));
    store.selectCategory(ProductCategory.components);
    expect(store.filteredProducts.map((product) => product.id).toSet(), {
      '1',
      '2',
    });
    store.selectCategory(ProductCategory.laptops);
    expect(store.filteredProducts.map((product) => product.id), ['3']);
    store.selectCategory(ProductCategory.desktops);
    expect(store.filteredProducts, isEmpty);
    store.selectCategory(ProductCategory.accessories);
    expect(store.filteredProducts, isEmpty);
    store.selectCategory(ProductCategory.unclassified);
    expect(store.filteredProducts.map((product) => product.id), ['4']);
    store.selectCategory(null);
    expect(store.filteredProducts, hasLength(4));
  });

  test('search and category combine and preserve each other when changed', () {
    final store = AppStore(
      products: liveCatalogShape,
      enablePersistence: false,
    );
    addTearDown(store.dispose);

    store.selectCategory(ProductCategory.components);
    store.setSearchQuery('AMD');
    expect(store.filteredProducts.map((product) => product.id).toSet(), {
      '1',
      '2',
    });

    store.setSearchQuery('Ryzen');
    expect(store.filteredProducts.map((product) => product.id), ['1']);
    store.selectCategory(ProductCategory.laptops);
    expect(store.searchQuery, 'Ryzen');
    expect(store.filteredProducts, isEmpty);

    store.setSearchQuery('');
    expect(store.selectedCategory, ProductCategory.laptops);
    expect(store.filteredProducts.map((product) => product.id), ['3']);

    store.selectCategory(null);
    expect(store.filteredProducts, hasLength(4));
  });

  test('unknown category IDs are never coerced into supported categories', () {
    final unknown = _apiProduct(
      id: 88,
      categoryId: 99,
      name: 'AMD unknown category',
    );
    final store = AppStore(products: [unknown], enablePersistence: false);
    addTearDown(store.dispose);

    expect(store.filteredProducts, contains(unknown));
    store.selectCategory(ProductCategory.components);
    expect(store.filteredProducts, isEmpty);
    store.selectCategory(ProductCategory.laptops);
    expect(store.filteredProducts, isEmpty);
  });

  test('search and category changes do not refetch the API catalog', () async {
    final repository = _CatalogRepository(liveCatalogShape);
    final store = AppStore(
      products: const [],
      productRepository: repository,
      enablePersistence: false,
    );
    addTearDown(store.dispose);
    await store.loadProducts();

    store.selectCategory(ProductCategory.components);
    store.setSearchQuery('Ryzen');
    store.selectCategory(ProductCategory.laptops);
    store.setSearchQuery('');

    expect(repository.calls, 1);
    expect(store.filteredProducts.map((product) => product.id), ['3']);
  });
}
