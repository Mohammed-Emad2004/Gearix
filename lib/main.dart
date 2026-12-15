import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'data/repositories/checkout_repository.dart';
import 'data/repositories/orders_repository.dart';
import 'data/repositories/refunds_repository.dart';
import 'data/repositories/admin_dashboard_repository.dart';
import 'core/config/api_environment.dart';
import 'core/network/api_client.dart';
import 'core/network/api_exception.dart';
import 'models/product.dart';
import 'models/product_recommendation.dart';
import 'data/repositories/product_repository.dart';
import 'data/repositories/recommendation_repository.dart';
import 'data/repositories/auth_repository.dart';
import 'data/repositories/native_external_credential_provider.dart';
import 'data/dto/auth_dto.dart';
import 'state/app_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final dependencies = _createRepositories();
  final store = AppStore(
    products: const [],
    orders: dependencies.apiClient == null
        ? null
        : OrdersRepository(dependencies.apiClient!),
    refunds: dependencies.apiClient == null
        ? null
        : RefundsRepository(dependencies.apiClient!),
    adminDashboard: dependencies.apiClient == null
        ? null
        : AdminDashboardRepository(dependencies.apiClient!),
    checkout: dependencies.apiClient == null
        ? null
        : CheckoutRepository(dependencies.apiClient!),
    productRepository: dependencies.products,
    recommendationRepository: dependencies.recommendations,
    authRepository: dependencies.auth,
    externalCredentialProvider: NativeExternalCredentialProvider(),
  );
  dependencies.apiClient?.onUnauthorized = () =>
      unawaited(store.handleUnauthorizedSession());
  await store.hydrated;
  await store.restoreAuthenticationSession();
  runApp(GearixApp(store: store, showSplash: true));
  unawaited(store.loadProducts());
}

({
  ProductRepository products,
  RecommendationRepository recommendations,
  AuthRepository auth,
  ApiClient? apiClient,
})
_createRepositories() {
  try {
    final apiClient = ApiClient(baseUri: ApiEnvironment.baseUri);
    final products = ApiProductRepository(apiClient);
    return (
      products: products,
      recommendations: ApiRecommendationRepository(apiClient, products),
      auth: ApiAuthRepository(apiClient, SecureSessionStorage()),
      apiClient: apiClient,
    );
  } on ArgumentError {
    return (
      products: _MissingApiConfigurationRepository(),
      recommendations: _MissingRecommendationConfigurationRepository(),
      auth: _MissingAuthConfigurationRepository(),
      apiClient: null,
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

class _MissingAuthConfigurationRepository implements AuthRepository {
  const _MissingAuthConfigurationRepository();

  @override
  Future<AuthSession> login(String email, String password) => Future.error(
    const ApiContractException('Configure API_BASE_URL before authentication.'),
  );

  @override
  Future<void> register(RegisterRequest request) => Future.error(
    const ApiContractException('Configure API_BASE_URL before authentication.'),
  );

  @override
  Future<AuthSession> externalLogin(
    ExternalAuthProvider provider,
    String credential,
  ) => Future.error(
    const ApiContractException('Configure API_BASE_URL before authentication.'),
  );

  @override
  Future<AuthSession?> restoreSession() async => null;

  @override
  Future<void> logout() async {}
}
