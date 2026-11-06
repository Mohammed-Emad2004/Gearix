import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../../data/dto/recommendation_dto.dart';
import '../../models/product_recommendation.dart';
import 'product_repository.dart';

abstract interface class RecommendationRepository {
  Future<List<ProductRecommendation>> getRecommendations({
    required int productId,
    required RecommendationTrack track,
  });
}

class ApiRecommendationRepository implements RecommendationRepository {
  ApiRecommendationRepository(this._apiClient, this._products);

  final ApiClient _apiClient;
  final ProductRepository _products;

  @override
  Future<List<ProductRecommendation>> getRecommendations({
    required int productId,
    required RecommendationTrack track,
  }) async {
    if (productId <= 0) {
      throw const ApiContractException(
        'A recommendation product ID must be positive.',
      );
    }
    final response = await _apiClient.getJson(
      '/api/Recommendations/${track.endpointSegment}/$productId',
    );
    final dto = RecommendationResponseDto.fromJson(response);
    if (dto.productId != productId || dto.track != track.responseTrack) {
      throw const ApiContractException(
        'The recommendation response does not match the requested product and track.',
      );
    }
    final seen = <int>{productId};
    final unique = <RecommendationDto>[];
    for (final item in dto.recommendations) {
      if (seen.add(item.productId)) unique.add(item);
    }
    final results = <ProductRecommendation>[];
    for (final item in unique) {
      final product = await _products.getProductById(item.productId);
      if (product.id != item.productId.toString()) {
        throw const ApiContractException(
          'A hydrated recommendation product ID did not match its recommendation ID.',
        );
      }
      results.add(ProductRecommendation(data: item, product: product));
    }
    return List<ProductRecommendation>.unmodifiable(results);
  }
}
