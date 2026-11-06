import 'dart:async';

import 'package:flutter/material.dart';

import 'app.dart';
import 'core/config/api_environment.dart';
import 'core/network/api_client.dart';
import 'core/network/api_exception.dart';
import 'models/product.dart';
import 'models/product_recommendation.dart';
import 'data/repositories/product_repository.dart';
import 'data/repositories/recommendation_repository.dart';
import 'state/app_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final dependencies = _createRepositories();
  final store = AppStore(
    products: const [],
    productRepository: dependencies.$1,
    recommendationRepository: dependencies.$2,
  );
  await store.hydrated;
  runApp(GearixApp(store: store, showSplash: true));
  unawaited(store.loadProducts());
}

(ProductRepository, RecommendationRepository) _createRepositories() {
  try {
    final apiClient = ApiClient(baseUri: ApiEnvironment.baseUri);
    final products = ApiProductRepository(apiClient);
    return (products, ApiRecommendationRepository(apiClient, products));
  } on ArgumentError {
    return (
      _MissingApiConfigurationRepository(),
      _MissingRecommendationConfigurationRepository(),
    );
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

class _MissingRecommendationConfigurationRepository
    implements RecommendationRepository {
  @override
  Future<List<ProductRecommendation>> getRecommendations({
    required int productId,
    required RecommendationTrack track,
  }) => Future.error(
    const ApiContractException(
      'Configure API_BASE_URL before loading recommendations.',
    ),
  );
}
