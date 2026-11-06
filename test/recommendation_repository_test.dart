import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hardware_app/core/network/api_client.dart';
import 'package:hardware_app/core/network/api_exception.dart';
import 'package:hardware_app/data/repositories/product_repository.dart';
import 'package:hardware_app/data/repositories/recommendation_repository.dart';
import 'package:hardware_app/models/product.dart';
import 'package:hardware_app/models/product_recommendation.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test(
    'calls the ASP.NET replacement route and hydrates unique product IDs',
    () async {
      final requests = <Uri>[];
      final client = ApiClient(
        baseUri: Uri.parse('http://localhost:5221'),
        client: MockClient((request) async {
          requests.add(request.url);
          if (request.url.path == '/api/Recommendations/replacements/1') {
            return http.Response(
              jsonEncode({
                'productId': 1,
                'track': 'direct_replacement',
                'recommendations': [_item(1), _item(2), _item(2)],
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          final id = int.parse(request.url.path.split('/').last);
          return http.Response(
            jsonEncode({
              'id': id,
              'name': 'Product $id',
              'price': 20,
              'description': null,
              'stockQuantity': 3,
              'categoryId': 1,
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      final products = _Products();
      final repository = ApiRecommendationRepository(client, products);

      final result = await repository.getRecommendations(
        productId: 1,
        track: RecommendationTrack.directReplacements,
      );

      expect(requests.first.path, '/api/Recommendations/replacements/1');
      expect(result, hasLength(1));
      expect(result.single.data.productId, 2);
      expect(result.single.product.id, '2');
      expect(products.calls, [2]);
      expect(requests, hasLength(1));
      expect(requests.single.host, 'localhost');
      client.close();
    },
  );

  test('calls the independent ASP.NET purchase alternatives route', () async {
    Uri? requested;
    final client = ApiClient(
      baseUri: Uri.parse('http://localhost:5221'),
      client: MockClient((request) async {
        requested = request.url;
        return http.Response(
          jsonEncode({
            'productId': 1,
            'track': 'purchase_alternative',
            'recommendations': <Object?>[],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    final result = await ApiRecommendationRepository(client, _Products())
        .getRecommendations(
          productId: 1,
          track: RecommendationTrack.purchaseAlternatives,
        );
    expect(requested?.path, '/api/Recommendations/alternatives/1');
    expect(result, isEmpty);
    client.close();
  });

  test(
    'preserves typed HTTP and network errors from the ASP.NET API',
    () async {
      final httpClient = MockClient(
        (_) async => http.Response('service unavailable', 503),
      );
      final httpRepository = ApiRecommendationRepository(
        ApiClient(
          baseUri: Uri.parse('http://localhost:5221'),
          client: httpClient,
        ),
        _Products(),
      );
      await expectLater(
        httpRepository.getRecommendations(
          productId: 1,
          track: RecommendationTrack.directReplacements,
        ),
        throwsA(isA<ApiHttpException>()),
      );
      httpClient.close();

      final networkClient = MockClient(
        (_) async => throw http.ClientException('offline'),
      );
      final networkRepository = ApiRecommendationRepository(
        ApiClient(
          baseUri: Uri.parse('http://localhost:5221'),
          client: networkClient,
        ),
        _Products(),
      );
      await expectLater(
        networkRepository.getRecommendations(
          productId: 1,
          track: RecommendationTrack.purchaseAlternatives,
        ),
        throwsA(isA<ApiNetworkException>()),
      );
      networkClient.close();
    },
  );
}

Map<String, Object?> _item(int id) => {
  'productId': id,
  'name': 'Product $id',
  'price': 20,
  'stockQuantity': 3,
  'similarityScore': 0.5,
  'reason': 'A real response reason.',
};

class _Products implements ProductRepository {
  final calls = <int>[];

  @override
  Future<List<Product>> getProducts() async => const [];

  @override
  Future<Product> getProductById(int id) async {
    calls.add(id);
    return Product(
      id: '$id',
      name: 'Product $id',
      brand: '',
      category: ProductCategory.components,
      price: 20,
      description: '',
      visual: ProductVisual.processor,
      stockCount: 3,
      backendCategoryId: 1,
    );
  }
}
