import 'dart:async';

import 'package:flutter/material.dart';

import 'app.dart';
import 'core/config/api_environment.dart';
import 'core/network/api_client.dart';
import 'core/network/api_exception.dart';
import 'models/product.dart';
import 'data/repositories/product_repository.dart';
import 'state/app_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final repository = _createProductRepository();
  final store = AppStore(products: const [], productRepository: repository);
  await store.hydrated;
  runApp(GearixApp(store: store, showSplash: true));
  unawaited(store.loadProducts());
}

ProductRepository _createProductRepository() {
  try {
    final apiClient = ApiClient(baseUri: ApiEnvironment.baseUri);
    return ApiProductRepository(apiClient);
  } on ArgumentError {
    return _MissingApiConfigurationRepository();
  }
}

class _MissingApiConfigurationRepository implements ProductRepository {
  @override
  Future<List<Product>> getProducts() => Future.error(
    const ApiContractException(
      'Configure API_BASE_URL for this build before loading the catalog.',
    ),
  );

  @override
  Future<Product> getProductById(int id) => Future.error(
    const ApiContractException(
      'Configure API_BASE_URL for this build before loading product details.',
    ),
  );
}
